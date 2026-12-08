#ifndef PJDV_NOTE_CLOCK_H
#define PJDV_NOTE_CLOCK_H
#include <stdint.h>
#include <stdbool.h>
#include <math.h>

// Owned by the display thread. A source is eligible for exactly one extra
// presentation on the next physical tick. New source frames always win.
typedef struct {
    uint64_t frame;
    uint64_t epoch;
    double sourceTarget;
    bool available;
} PJDVNoteClock;

static inline void pjdv_note_clock_arm(PJDVNoteClock *clock, uint64_t frame,
                                        uint64_t epoch, double target) {
    *clock = (PJDVNoteClock){frame, epoch, target, frame && isfinite(target) && target > 0};
}

static inline bool pjdv_note_clock_take(PJDVNoteClock *clock, uint64_t epoch,
                                         double target, bool sourceWaiting) {
    if (!clock->available) return false;
    clock->available = false;
    double elapsed = target - clock->sourceTarget;
    // A missed vblank, a 60 Hz display, background, seek or wrong session
    // invalidates this half-step. Never extrapolate across that gap.
    return !sourceWaiting && clock->epoch == epoch && isfinite(elapsed) &&
           elapsed >= 1.0 / 130.0 && elapsed <= 1.0 / 110.0;
}
#endif
