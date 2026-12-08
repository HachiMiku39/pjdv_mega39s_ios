#include "note_clock.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    PJDVNoteClock clock = {0};
    unsigned real = 0, half = 0;
    const double start = 100;
    for (unsigned tick = 0; tick < 1200; ++tick) {
        double at = start + tick / 120.0;
        if (tick % 2 == 0) {
            assert(!pjdv_note_clock_take(&clock, 7, at, true));
            pjdv_note_clock_arm(&clock, ++real, 7, at);
        } else {
            assert(pjdv_note_clock_take(&clock, 7, at, false)); ++half;
            assert(!pjdv_note_clock_take(&clock, 7, at, false));
        }
    }
    assert(real == 600 && half == 600);
    double invalid[] = {start, start - .01, start + 1./60, start + 1./90, start + 1./144, start + .1, NAN};
    for (unsigned i = 0; i < sizeof(invalid)/sizeof(*invalid); ++i) {
        pjdv_note_clock_arm(&clock, 10, 2, start);
        assert(!pjdv_note_clock_take(&clock, 2, invalid[i], false));
    }
    pjdv_note_clock_arm(&clock, 10, 2, start);
    assert(!pjdv_note_clock_take(&clock, 3, start + 1./120, false));
    pjdv_note_clock_arm(&clock, 10, 3, start);
    assert(!pjdv_note_clock_take(&clock, 3, start + 1./120, true));
    pjdv_note_clock_arm(&clock, 0, 3, start);
    assert(!pjdv_note_clock_take(&clock, 3, start + 1./120, false));
    puts("1200 synthetic display deadlines: 600 source, 600 single half steps; source priority, pause/epoch and late/drop/60 Hz fallback passed.");
}
