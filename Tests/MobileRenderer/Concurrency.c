#include <assert.h>
#include <stdio.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <sched.h>
#include "MacGPUTiming.h"

static pthread_mutex_t g_mu = PTHREAD_MUTEX_INITIALIZER, g_pq_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_cv = PTHREAD_COND_INITIALIZER, g_pq_cv = PTHREAD_COND_INITIALIZER;
static _Atomic uint64_t observed, g_note_display_epoch, sleeps;
static uint64_t now_ns(void) { return 123; }
static void (*pjdv_note_snapshot_reset)(void);
static void pjdv_note_replay_reset(void) {}
static void pjdv_game_fg_reset(void) {}
static int g_link_owns_layer;
static void record_present_time(uint64_t ticket, double time) {
    assert(ticket == 2 && time == -1);
}
#define MLOG(...) ((void)0)
static int counted_wait(pthread_cond_t *cv, pthread_mutex_t *mu) {
    ++sleeps;
    return pthread_cond_wait(cv, mu);
}
#define pthread_cond_wait counted_wait
#include "Concurrency.inc"
#undef pthread_cond_wait

static void *produce(void *unused) {
    (void)unused;
    for (uint64_t f = 1; f <= 50000; ++f) {
        publish(f);
        uint64_t token = macTimeBegin(f);
        macTimeEnd(f, token, 1, 1.125);
    }
    return NULL;
}
static void *drain(void *unused) {
    (void)unused;
    for (uint64_t f = 1; f <= 50000; ++f) {
        consume();
        double ms = mtl_gpu_ms(f);
        assert(ms == -1 || ms == 125);
        uint64_t a, b;
        if (mtl_gpu_span(f, &a, &b)) assert(b-a == 125000000);
    }
    return NULL;
}
static void *full_queue(void *unused) {
    (void)unused;
    pthread_mutex_lock(&g_pq_mu);
    assert(!mobileAwaitSpace(mobileSuspendEpoch));
    pthread_mutex_unlock(&g_pq_mu);
    return NULL;
}

static void *suspend_link(void *unused) {
    (void)unused;
    mtl_present_discard(1);
    return NULL;
}

// Pause after dequeue and before the GPU completion takes ownership. During
// the drain, simulate a foreground producer adding a newer ticket.
static void check_handoff(void) {
    uint64_t n = sleeps;
    pthread_t worker;
    g_link_owns_layer = 1;
    g_pq_done = 0;
    g_pq_in = 2;
    g_pq_read = 1;
    mobileLinkEncoding = 1;
    assert(!pthread_create(&worker, NULL, suspend_link, NULL));
    while (sleeps == n) sched_yield();
    pthread_mutex_lock(&g_pq_mu);
    assert(!g_pq_done && g_pq_read == 2);
    n = sleeps;
    mobileLinkEncoding = 0;
    g_pq_inflight = 1;
    pthread_cond_broadcast(&g_pq_cv);
    pthread_mutex_unlock(&g_pq_mu);
    while (sleeps == n) sched_yield();
    pthread_mutex_lock(&g_pq_mu);
    assert(!g_pq_done);
    g_pq_in = 3;
    g_pq_inflight = 0;
    pthread_cond_broadcast(&g_pq_cv);
    pthread_mutex_unlock(&g_pq_mu);
    pthread_join(worker, NULL);
    assert(g_pq_done == 2 && g_link_dropped == 1);
}

int main(void) {
    pthread_t producer, consumer;
    assert(!pthread_create(&producer, NULL, produce, NULL));
    assert(!pthread_create(&consumer, NULL, drain, NULL));
    for (int i=0; i<1000; ++i) macResetTiming();
    pthread_join(producer, NULL);
    pthread_join(consumer, NULL);
    assert(g_done == 50000 && mtl_present_count() == 50000 && g_link_tick_ns == 123);
    macResetTiming();
    uint64_t stale = macTimeBegin(1);
    macResetTiming();
    uint64_t current = macTimeBegin(1);
    assert(macTimeBegin(1) == current);
    macTimeEnd(1, stale, 1, 2);
    macTimeEnd(1, current, 1, 1.25);
    assert(mtl_gpu_ms(1) == -1);
    macTimeEnd(1, current, 2, 2.125);
    assert(mtl_gpu_ms(1) == 375);
    uint64_t wrapped = macTimeBegin(1025);
    macTimeEnd(1, current, 1, 5);
    assert(mtl_gpu_ms(1025) == -1);
    macTimeEnd(1025, wrapped, 1, 1.5);
    assert(mtl_gpu_ms(1025) == 500);
    for (int i=0; i<100; ++i) {
        g_pq_in = PQ;
        g_pq_done = 0;
        uint64_t old = mobileSuspendEpoch, before = sleeps;
        assert(!pthread_create(&producer, NULL, full_queue, NULL));
        while (sleeps == before) sched_yield();
        mtl_present_discard(1);
        mtl_present_discard(0);
        pthread_join(producer, NULL);
        pthread_mutex_lock(&g_pq_mu);
        g_pq_done = g_pq_in;
        assert(!mobileAwaitSpace(old));
        assert(mobileAwaitSpace(mobileSuspendEpoch));
        pthread_mutex_unlock(&g_pq_mu);
    }
    check_handoff();
    puts("PASS presenter/GPU handoff, 50000 GPU/submit exchanges, 1000 resets, stale completions, 100 saturated suspend/resume cycles");
}
