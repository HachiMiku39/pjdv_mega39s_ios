#!/usr/bin/env python3
"""Catalyst and physical iOS devices. Apply a bounded fill to the two known non-NPR skin shaders.

Run after copying into the app bundle, never on the shared renderer cache.
The .metallib files in this chain are Metal source, compiled on the device.
"""
from pathlib import Path
import hashlib
import os
import sys
import tempfile

# (source SHA-256, final IBL diffuse assignment, RGB registers)
SKIN = {
    "90852c50e9f95f0f": (
        "5fd025cd63368cfcdcb4399a11374dd81b43fc0db6d5ec90a8e34b8c80b421cb",
        "        _370 = fma(spvFAdd(_196, -_402), _404, _402);",
        ("_366", "_368", "_370")),
    "0d90f1c8c28b24fc": (
        "beeb27b81c0747eab70028a93bb862fb4a580e0446424478a7964051aea58910",
        "        _355 = fma(spvFAdd(_184, -_387), _389, _387);",
        ("_351", "_353", "_355")),
}


def corrected(data, profile):
    digest, anchor, channels = profile
    if hashlib.sha256(data).hexdigest() != digest:
        raise ValueError("unknown skin shader revision")
    src = data.decode("utf-8")
    if src.count(anchor + "\n    }") != 1:
        raise ValueError("unexpected end of skin IBL branch")
    # Both shaders apply albedo, specular, fog and tone mapping downstream.
    # The separate screen-space scatter path must not receive a second fill.
    # Keep the directional fill tied to scene light and let it fade in
    # direct light. Cap key energy so flash transitions do not spike.
    # Lift low/mid diffuse with a continuous shoulder after the fill.
    # x*(1-x/t)^2 peaks at 4*t/27. Its slope is never below -1/3,
    # so this stage preserves ordering and contrast even at the strongest gain.
    red, green, blue = channels
    fill = f"""
        const float3 pjdvDiffuse = float3({red}, {green}, {blue});
        const float3 pjdvKey = clamp((*spvDescriptorSet0.fp_c4)._m0[14].xyz, float3(0.0f), float3(1.0f));
        const float3 pjdvLuma = float3(0.2126f, 0.7152f, 0.0722f);
        const float pjdvKeyY = dot(pjdvKey, pjdvLuma);
        const float pjdvY = dot(max(pjdvDiffuse, float3(0.0f)), pjdvLuma);
        const float pjdvWrap = smoothstep(0.0f, 0.085f, pjdvY) *
            (1.0f - smoothstep(0.12f, 1.04f, pjdvY / max(pjdvKeyY, 0.001f)));
        const float3 pjdvSky = mix(pjdvKey, float3(pjdvKeyY), 0.20f);
        const float3 pjdvFill = pjdvSky * float3(0.48f, 0.36f, 0.245f) * pjdvWrap;
        // Roll off each channel independently. A saturated red key must not
        // prevent the weaker green and blue components from retaining detail.
        const float3 pjdvLit = max(pjdvDiffuse + pjdvFill, float3(0.0f));
        const float3 pjdvHeadroom = saturate(1.0f - pjdvLit * (1.0f / 1.50f));
        const float3 pjdvLift = pjdvLit * pjdvHeadroom * pjdvHeadroom;
        // Return a little more indirect skylight under the fringe. Keep the
        // existing shoulder so a bright red key does not wash out the face.
        // The largest additional term is 0.57 * 4 * 1.5 / 27 in linear RGB.
        const float3 pjdvSkinBounce = pjdvFill + pjdvLift * float3(1.48f, 1.48f, 1.31f) *
            smoothstep(0.0f, 0.18f, pjdvY);
        {red} += pjdvSkinBounce.x;
        {green} += pjdvSkinBounce.y;
        {blue} += pjdvSkinBounce.z;"""
    return src.replace(anchor, anchor + fill).encode("utf-8")


def patch_bundle(cache):
    if cache.parent.name != "MetalCache" or cache.parent.parent.name != "RendererAssets":
        raise ValueError("expected a staged renderer bundle")
    pending = []
    for key, profile in SKIN.items():
        target = cache / (key + "_b.metallib")
        if target.is_symlink():
            raise ValueError("unexpected linked shader")
        pending.append((target, corrected(target.read_bytes(), profile)))
    for target, data in pending:
        with tempfile.NamedTemporaryFile(dir=cache, delete=False) as out:
            out.write(data)
        os.chmod(out.name, 0o644)
        os.replace(out.name, target)
    print("Mac skin diffuse fill applied to both verified Metal sources")


if __name__ == "__main__":
    try:
        patch_bundle(Path(sys.argv[1]).resolve(strict=True))
    except ValueError as error:
        print("warning: keeping original Mac skin shader pair -", error)
