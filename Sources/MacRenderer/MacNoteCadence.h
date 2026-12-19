#pragma once
#include "chart120/note_clock.h"
#include <stdatomic.h>

// Only the display link owns the predictor. Passes on the producer thread
// read a single published interval, never a reference to the display clock.
typedef struct {
    double priorTarget;
    uint64_t epoch;
    uint32_t lastUS;
} PJMacNotePredictor;
static _Atomic uint32_t pjNoteStepUS;

static inline bool macValidNoteInterval(double dt) {
    // 80, 90, 100 and 120 Hz are useful. A missing tick at 120 Hz or a
    // 60 Hz display must never generate a late copy of the source.
    return isfinite(dt) && dt >= 1./135 && dt <= 1./78;
}
static inline void macObserveNoteTick(PJMacNotePredictor *state, uint64_t epoch, double target) {
    const double dt = target - state->priorTarget;
    uint32_t us = state->epoch == epoch && state->priorTarget > 0 && macValidNoteInterval(dt)
        ? (uint32_t)lround(dt * 1e6) : 0;
    // Require two consistent periods before leaving the nominal half-step.
    // A single jittery callback must not make notes jump.
    uint32_t last = state->lastUS;
    uint32_t step = us && last && us + 650 >= last && last + 650 >= us ? (last + us) / 2 : 0;
    *state = (PJMacNotePredictor){target,epoch,us};
    atomic_store_explicit(&pjNoteStepUS,step,memory_order_relaxed);
}
static inline double macNoteStep(void) {
    uint32_t us = atomic_load_explicit(&pjNoteStepUS,memory_order_relaxed);
    return us >= 8500 && us <= 12820 ? us * 1e-6 : 1./120;
}
static inline bool macTakeNoteTick(PJDVNoteClock *clock, uint64_t epoch, double target, bool waiting) {
    if (!clock->available) return false;
    clock->available = false;
    return !waiting && clock->epoch == epoch && macValidNoteInterval(target - clock->sourceTarget);
}
