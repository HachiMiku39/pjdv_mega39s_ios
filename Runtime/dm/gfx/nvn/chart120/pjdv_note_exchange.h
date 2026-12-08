#ifndef PJDV_NOTE_EXCHANGE_H
#define PJDV_NOTE_EXCHANGE_H
#include "pjdv_note_snapshot.h"
#include <pthread.h>
#include <stdatomic.h>
#include <string.h>

// One guest logic producer, one or more display consumers. Each reader owns
// its returned bytes. A missed lock or missing frame means draw native only.
typedef struct {
    pthread_mutex_t mutex;
    _Atomic uint64_t epoch;
    PJDVNoteSnapshot frames[3];
} PJDVNoteExchange;
#define PJDV_NOTE_EXCHANGE_INIT { .mutex=PTHREAD_MUTEX_INITIALIZER, .epoch=1 }

static inline void pjdv_note_exchange_reset(PJDVNoteExchange *x) {
    pthread_mutex_lock(&x->mutex);
    atomic_fetch_add_explicit(&x->epoch, 1, memory_order_relaxed);
    for (unsigned i = 0; i < 3; ++i) x->frames[i].sourceFrame = 0;
    pthread_mutex_unlock(&x->mutex);
}
static inline int pjdv_note_exchange_put(PJDVNoteExchange *x, const PJDVNoteSnapshot *s, uint64_t epoch) {
    if (!s->sourceFrame || s->count > 64 || pthread_mutex_trylock(&x->mutex)) return 0;
    int current = atomic_load_explicit(&x->epoch, memory_order_relaxed) == epoch;
    if (current) x->frames[s->sourceFrame % 3] = *s;
    pthread_mutex_unlock(&x->mutex);
    return current;
}
static inline int pjdv_note_exchange_get(PJDVNoteExchange *x, uint64_t frame, PJDVNoteSnapshot *out) {
    if (!out || !frame || pthread_mutex_trylock(&x->mutex)) return 0;
    const PJDVNoteSnapshot *s = &x->frames[frame % 3];
    int valid = s->sourceFrame == frame && !s->paused && s->count && s->count <= 64;
    if (valid) *out = *s;
    pthread_mutex_unlock(&x->mutex);
    return valid;
}
#endif
