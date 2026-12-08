#pragma once
#import <Metal/Metal.h>
#include <stdint.h>

// Called on the renderer thread using the source frame and original quad coordinates.
// The implementation must resolve one particular game note and map its half-tick
// delta back into this vertex coordinate space. Ambiguous/non-note quads return 0.
typedef struct {
    uint64_t frame, surfaceSerial, atlasSerial, bufferAddress;
    uint32_t drawIndex, quadIndex, vertexIndices[4];
    char vertexShader[19], fragmentShader[19];
    float vertices[4][3], uv[4][2], transform[16];
    bool hasTransform;
} PJDVNoteQuad;
typedef bool (*PJDVQuadShift)(const PJDVNoteQuad *, double seconds, float deltaXY[2]);
void pjdv_note_set_quad_resolver(PJDVQuadShift resolver);
id<MTLTexture> pjdv_note_replay_copy(uint64_t sourceFrame,uint64_t swapchainSerial);

void pjdv_note_replay_reset(void);

int pjdv_note_atlas_sha256(uint64_t serial,char hash[65]);

int pjdv_note_quad_resolver_ready(void);
