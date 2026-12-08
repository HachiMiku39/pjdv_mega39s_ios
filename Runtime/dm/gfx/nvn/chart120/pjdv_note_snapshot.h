#ifndef PJDV_NOTE_SNAPSHOT_H
#define PJDV_NOTE_SNAPSHOT_H
#include <math.h>
#include <stdint.h>
// Read-only visual data. All coordinates are in original chart space.
typedef struct {
    uint32_t slot, sequence, kind, targetAET, buttonAET;
    float remaining, duration, amplitude, frequency, phase;
    float anchor[2], center[2], velocity[2], waveAxis[2], previousWave[2];
    int64_t appearTime;
    uint32_t flags, grade;
} PJDVNote;
typedef struct {
    uint64_t sourceFrame;
    double songSeconds;
    float chartToUI[2];
    uint32_t count, paused;
    PJDVNote notes[64];
} PJDVNoteSnapshot;
// Returns 0 for late/unknown/paused or unpopulated frames; leave native UI intact.
int pjdv_note_snapshot_copy_for_frame(uint64_t sourceFrame, PJDVNoteSnapshot *out);
void pjdv_note_snapshot_reset(void);
// Input snapshot has already been evaluated by the original game. Evaluate
// the same flight function at time +dt without advancing guest state.
static inline int pjdv_note_position_at(const PJDVNote *n, double dt, float xy[2]) {
    if (!n || !xy || !isfinite(dt) || dt < 0 || dt > 1.0/30.0 ||
        !(n->duration > 0) || !isfinite(n->duration) || !isfinite(n->remaining) || n->remaining < dt) return 0;
    if (dt == 0) { xy[0] = n->center[0]; xy[1] = n->center[1]; return isfinite(xy[0]) && isfinite(xy[1]); }
    const float t = (float)dt / n->duration;
    const float phase = n->phase + t * n->frequency;
    const float wave = sinf(phase * 0.01745329238474369f) * n->amplitude;
    for (unsigned i = 0; i < 2; ++i)
        xy[i] = (n->center[i] - n->previousWave[i]) + (t * n->velocity[i] + wave * n->waveAxis[i]);
    return isfinite(xy[0]) && isfinite(xy[1]);
}
#endif
