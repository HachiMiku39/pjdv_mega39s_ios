#pragma once
#include <stdbool.h>
#include <string.h>
#include <stdint.h>

static inline bool pjdv_fxaa_span(uint64_t offset, uint64_t length, uint64_t capacity) {
    return offset <= capacity && length <= capacity - offset;
}

// The known FXAA fragment samples both integer texel offsets and normalized
// offsets. Those offsets must address the same pixel on a promoted texture.
static inline bool pjdv_fxaa_constants(const void *guest, size_t bytes, unsigned width,
                                       unsigned height, float adjusted[5]) {
    if (!guest || bytes != 5 * sizeof(float) ||
        !((width == 1440 && height == 810) || (width == 1600 && height == 900) || (width == 1920 && height == 1080) || (width == 2560 && height == 1440))) return false;
    float values[5];
    memcpy(values, guest, sizeof values);
    if (values[0] != 1.0f / 1280 || values[1] != 1.0f / 720) return false;
    memcpy(adjusted, values, sizeof values);
    adjusted[0] = 1.0f / width;
    adjusted[1] = 1.0f / height;
    return true;
}
