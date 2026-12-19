#pragma once
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

// The final pass alternates between a direct scene and a blend with history.
// Only the direct path accepts the Mac scene upscaler. Both paths can replay
// the original scene draw, then adjust note geometry into a private target.
typedef enum {
    PJMacSceneUnknown,
    PJMacSceneDirect,
    PJMacSceneHistory
} PJMacScenePass;

static inline PJMacScenePass macNoteScenePass(const char *vs, const char *fs) {
    if (!vs || !fs) return PJMacSceneUnknown;
    if (!strcmp(vs,"88b04564c96e5987_b") && !strcmp(fs,"a6425740fca44220_b"))
        return PJMacSceneDirect;
    if (!strcmp(vs,"f1ef2d1cfe608b1c_b") && !strcmp(fs,"bea1640c5b0d28ba_b"))
        return PJMacSceneHistory;
    return PJMacSceneUnknown;
}

static inline bool macNoteHistoryInputs(uint64_t output, uint64_t color, uint64_t history) {
    return output && color && history && color != history && output != color && output != history;
}
