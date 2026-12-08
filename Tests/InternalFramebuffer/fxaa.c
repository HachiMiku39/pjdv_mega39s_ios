// cc -I "$PJDV_RUNTIME_SOURCE/gfx/nvn" Tests/InternalFramebuffer/fxaa.c -o /tmp/test-fxaa
#include <assert.h>
#include <math.h>
#include <stdio.h>
#include "pjdv_fxaa.h"

int main(void) {
    const float original[5] = {1.0f/1280, 1.0f/720, 0.75f, 0.166f, 0.0833f};
    float guest[5], hd[5], qhd[5];
    assert(pjdv_fxaa_span(12, sizeof guest, 32) && !pjdv_fxaa_span(13, sizeof guest, 32));
    assert(!pjdv_fxaa_span(UINT64_MAX, sizeof guest, 32));
    assert(!pjdv_fxaa_span(0, sizeof guest, 0));
    memcpy(guest, original, sizeof guest);
    assert(pjdv_fxaa_constants(guest, sizeof guest, 1920, 1080, hd));
    assert(pjdv_fxaa_constants(guest, sizeof guest, 2560, 1440, qhd));
    // The edge search should advance exactly one physical input pixel,
    // including when only a subrectangle of that input contains the scene.
    assert(fabsf(hd[0] * 1920 - 1) < 1e-6f && fabsf(hd[1] * 1080 - 1) < 1e-6f);
    assert(fabsf(qhd[0] * 2560 - 1) < 1e-6f && fabsf(qhd[1] * 1440 - 1) < 1e-6f);
    assert(memcmp(guest, original, sizeof guest) == 0);
    assert(memcmp(hd + 2, guest + 2, 3 * sizeof(float)) == 0);
    assert(memcmp(qhd + 2, guest + 2, 3 * sizeof(float)) == 0);
    assert(!pjdv_fxaa_constants(guest, sizeof guest, 1280, 720, hd));
    assert(!pjdv_fxaa_constants(guest, sizeof guest, 640, 360, hd));
    assert(!pjdv_fxaa_constants(guest, sizeof guest - 1, 1920, 1080, hd));
    assert(!pjdv_fxaa_constants(qhd, sizeof qhd, 2560, 1440, hd));
    guest[1] *= 0.75f;
    assert(!pjdv_fxaa_constants(guest, sizeof guest, 1920, 1080, hd));
    assert(hd[0] == 1.0f / 1920 && hd[1] == 1.0f / 1080);
    puts("FXAA physical-texel, threshold preservation and fallback tests passed.");
}
