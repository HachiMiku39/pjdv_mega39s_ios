#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <time.h>

static _Atomic int g_session_park;
static uint64_t clock_ns, step_ns, request[4];
static unsigned calls;
static int interrupt_once, park_after_sleep;

static uint64_t now_ns(void) {
    uint64_t value = clock_ns;
    clock_ns += step_ns;
    return value;
}
static int test_sleep(const struct timespec *value, struct timespec *unused) {
    (void)unused;
    if (calls >= 4 || value->tv_sec != 0 || value->tv_nsec < 0) return -1;
    request[calls++] = (uint64_t)value->tv_nsec;
    if (park_after_sleep) atomic_store(&g_session_park, 1);
    if (interrupt_once) { interrupt_once = 0; clock_ns += 7; return -1; }
    clock_ns += (uint64_t)value->tv_nsec;
    return 0;
}
#define nanosleep test_sleep
static void guest_sleep(int64_t ns) {
#include "positive-sleep.inc"
}

static void reset(uint64_t start, uint64_t increment) {
    clock_ns = start;
    step_ns = increment;
    calls = 0;
    interrupt_once = 0;
    park_after_sleep = 0;
    atomic_store(&g_session_park, 0);
}
#define CHECK(test) do { if (!(test)) { fprintf(stderr, "FAILED line %d (%u sleeps, first %llu ns)\n", __LINE__, calls, (unsigned long long)request[0]); return 1; } } while (0)
int main(void) {
    reset(100, 2);
    guest_sleep(3);
    CHECK(calls == 1 && request[0] == 1);
    reset(100, 3);
    guest_sleep(3);
    CHECK(calls == 0);
    reset(100, 10);
    guest_sleep(3);
    CHECK(calls == 0);
    reset(0, 0);
    guest_sleep(41000005);
    CHECK(calls == 3 && request[0] == 20000000 && request[1] == 20000000 && request[2] == 1000005);
    reset(0, 0);
    interrupt_once = 1;
    guest_sleep(17);
    CHECK(calls == 2 && request[0] == 17 && request[1] == 10);
    reset(0, 0);
    park_after_sleep = 1;
    guest_sleep(23000000);
    CHECK(calls == 1 && request[0] == 20000000);
    reset(100, 0);
    atomic_store(&g_session_park, 1);
    guest_sleep(99);
    CHECK(calls == 0);
    reset(UINT64_MAX - 5, 2);
    guest_sleep(12);
    CHECK(calls == 1 && request[0] == 10);
    puts("Passed 8 SleepThread deadline, interrupt, and session-park cases.");
    return 0;
}
