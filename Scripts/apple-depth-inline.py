"""Inline scalar multiply/add wrappers only in the identified depth-of-field reduction."""
from pathlib import Path
import hashlib
import os
import sys
import tempfile

NAME = "3018065550fbd346_b.metallib"
ORIGINAL = "15bff1ac412492c6858499b5775bbd054201c9412484e1b81a6bc99c82b79df1"


def optimize(data):
    # The device compiles the translated MSL in this specific asset revision.
    # Keep every explicit fma, coordinate, sample and loop in its original order.
    if hashlib.sha256(data).hexdigest() != ORIGINAL:
        return None
    for function in (b"spvFMul", b"spvFAdd"):
        declaration = b"T " + function + b"(T l, T r)"
        marker = b"[[clang::optnone]] " + declaration
        if data.count(marker) != 1:
            return None
        data = data.replace(marker, b"static inline __attribute__((always_inline)) " + declaration)
    return data


def patch_bundle(cache):
    if cache.parent.name != "MetalCache" or cache.parent.parent.name != "RendererAssets":
        raise ValueError("expected a staged renderer bundle")
    target = cache / NAME
    if target.is_symlink() or not target.is_file():
        return False
    data = optimize(target.read_bytes())
    if data is None:
        return False
    with tempfile.TemporaryDirectory(dir=cache) as tmp:
        file = Path(tmp) / NAME
        file.write_bytes(data)
        file.chmod(0o644)
        os.replace(file, target)
    return True


if __name__ == "__main__":
    if patch_bundle(Path(sys.argv[1]).resolve(strict=True)):
        print("Applied depth reduction scalar inlining")
    else:
        print("Unrecognized depth shader, keeping original")
