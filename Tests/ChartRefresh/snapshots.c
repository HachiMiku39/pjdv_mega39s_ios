#include "pjdv_note_exchange.h"
#include <assert.h>
#include <stdio.h>

int main(void) {
    PJDVNoteExchange exchange = PJDV_NOTE_EXCHANGE_INIT;
    PJDVNoteSnapshot source = {.count = 1};
    PJDVNoteSnapshot result;
    uint64_t firstSong = atomic_load(&exchange.epoch);
    for (uint64_t frame = 1; frame <= 910; ++frame) {
        source.sourceFrame = frame;
        assert(pjdv_note_exchange_put(&exchange, &source, firstSong));
    }
    assert(pjdv_note_exchange_get(&exchange, 908, &result));
    assert(result.sourceFrame == 908);
    assert(!pjdv_note_exchange_get(&exchange, 907, &result));
    assert(!pjdv_note_exchange_get(&exchange, 911, &result));

    source.sourceFrame = 911;
    source.paused = 1;
    assert(pjdv_note_exchange_put(&exchange, &source, firstSong));
    assert(!pjdv_note_exchange_get(&exchange, 911, &result));
    source.paused = 0;
    source.count = 0;
    assert(pjdv_note_exchange_put(&exchange, &source, firstSong));
    assert(!pjdv_note_exchange_get(&exchange, 911, &result));
    source.count = 65;
    assert(!pjdv_note_exchange_put(&exchange, &source, firstSong));

    pjdv_note_exchange_reset(&exchange);
    assert(!pjdv_note_exchange_get(&exchange, 910, &result));
    source.sourceFrame = 1;
    source.count = 1;
    assert(!pjdv_note_exchange_put(&exchange, &source, firstSong));
    assert(pjdv_note_exchange_put(&exchange, &source, atomic_load(&exchange.epoch)));
    assert(pjdv_note_exchange_get(&exchange, 1, &result));
    puts("PASS exact source frame, pause, empty chart, ring expiry and song restart");
    return 0;
}
