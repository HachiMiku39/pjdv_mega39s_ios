#include "chart_config.h"
#include "pjdv_note_exchange.h"
#include <stdio.h>

// The display consumer never follows guest pointers or invokes guest code.
extern int pjdv_note_display_active(void) __attribute__((weak_import));
extern uint64_t dm_nvn_frame_count(void);
static PJDVNoteExchange noteExchange = PJDV_NOTE_EXCHANGE_INIT;

int pjdv_note_snapshot_copy_for_frame(uint64_t frame, PJDVNoteSnapshot *out) {
    return pjdv_note_exchange_get(&noteExchange, frame, out);
}
void pjdv_note_snapshot_reset(void) {
    pjdv_note_exchange_reset(&noteExchange);
}

static int pjdv_note_instrumented_guest(const module_t *m) {
    // JP 1.0.9. Match the flight step and chart conversion function as well
    // as the existing audited judgment caller before accessing the BSS.
    static const uint8_t flight[16] = {0x80,0x06,0x54,0x2d,0x25,0x40,0x21,0x1e,0x82,0x0e,0x51,0x2d,0x61,0x38,0x21,0x1e};
    static const uint8_t convert[16] = {0xe0,0x01,0x00,0xb4,0xc1,0x01,0x00,0xb4,0x68,0x88,0x26,0xf0,0x08,0xe1,0x17,0x91};
    return m && m->base && !strcmp(m->name, "main") && m->text_end >= 0x1b0af0
        && m->size >= 0x4d2b63b0ULL + 0x13294
        && !memcmp(m->base + 0x1b0ae0,flight,sizeof flight)
        && !memcmp(m->base + 0x1a4500,convert,sizeof convert);
}
#if PJDV_NOTE_GEOMETRY_QA
static void pjdv_note_trace_frame(const PJDVNoteSnapshot *s) {
    // Test-only file budget. Publication to the player remains independent.
    static FILE *trace;
    static unsigned count;
    if (count >= 900 || !s->count || s->paused) return;
    if (!trace) {
        char path[2048];
        const char *dir = getenv("DM_TEMP");
        if (!dir || snprintf(path,sizeof path,"%s/notes-120-qa.bin",dir) >= (int)sizeof path) return;
        trace = fopen(path,"wb");
        if (!trace) return;
        uint32_t header[4] = {0x4e513132,sizeof *s,sizeof(PJDVNote),1};
        if (fwrite(header,sizeof header,1,trace) != 1) { fclose(trace); trace=NULL; count=900; return; }
    }
    if (fwrite(s,sizeof *s,1,trace) != 1) { fclose(trace); trace=NULL; count=900; return; }
    if (++count % 60 == 0) fflush(trace);
    if (count == 900) { fclose(trace); trace=NULL; }
}
#endif
static void pjdv_sample_rhythm_notes(module_t *module, const uint8_t *game) {
    // Called only by the original logic thread, including manual play.
#if PJDV_NOTE_GEOMETRY_QA
    static int logToFile = -1;
#endif
    static uint64_t lastFrame, lastEpoch;
    static double lastClock;
#if PJDV_NOTE_GEOMETRY_QA
    if (logToFile < 0) {
        const char *value = getenv("PJDV_NOTE_SAMPLE_QA");
        logToFile = value && !strcmp(value, "1");
    }
    if (!logToFile && (!pjdv_note_display_active || !pjdv_note_display_active())) return;
#else
    if (!pjdv_note_display_active || !pjdv_note_display_active()) return;
#endif
    uint64_t frame = dm_nvn_frame_count();
    uint64_t epoch = atomic_load_explicit(&noteExchange.epoch, memory_order_relaxed);
    if (!frame || (frame == lastFrame && epoch == lastEpoch)) return;
    if (!pjdv_note_instrumented_guest(module) || game != module->base + 0x4d2b63b0) return;
    const uint8_t *pv = module->base + 0x4d285788;
    float clock;
    memcpy(&clock,game+0x13290,sizeof clock);
    if (!game[0] || !pv[0] || pv[1] || !isfinite(clock) ||
        (epoch == lastEpoch && lastFrame && (frame < lastFrame || clock < lastClock))) {
        pjdv_note_snapshot_reset();
        lastEpoch = atomic_load_explicit(&noteExchange.epoch, memory_order_relaxed);
        lastFrame = frame; lastClock = clock;
        return;
    }
    lastFrame=frame; lastEpoch=epoch; lastClock=clock;
    PJDVNoteSnapshot s = {.sourceFrame=frame, .songSeconds=clock};
    memcpy(s.chartToUI,module->base+0x4d2b35f8,sizeof s.chartToUI);
    if (!isfinite(s.chartToUI[0]) || !isfinite(s.chartToUI[1]) ||
        !(s.chartToUI[0]>0) || !(s.chartToUI[1]>0)) return;
    const uint8_t *first=game+0x28, *next;
    memcpy(&next,game+0x20,sizeof next);
    uint64_t seen=0;
    while (next) {
        uintptr_t offset=(uintptr_t)next-(uintptr_t)first;
        if (offset>=64*0x4c8 || offset%0x4c8 || s.count>=64) return;
        unsigned slot=(unsigned)(offset/0x4c8);
        if (seen & (UINT64_C(1)<<slot)) return;
        seen |= UINT64_C(1)<<slot;
        const uint8_t *n=next;
        PJDVNote *v=&s.notes[s.count++];
        v->slot=slot;
        memcpy(&v->sequence,n+0x4c0,4); memcpy(&v->kind,n+0x14,4);
        memcpy(&v->targetAET,n+0x70,8); memcpy(&v->remaining,n+0x18,4);
        memcpy(&v->duration,n+0x20,16); memcpy(&v->anchor,n+0x80,40);
        memcpy(&v->appearTime,n+0x4b0,8); memcpy(&v->flags,n+0x490,4); memcpy(&v->grade,n+0x474,4);
        memcpy(&next,n+8,sizeof next);
    }
    pjdv_note_exchange_put(&noteExchange,&s,epoch);
#if PJDV_NOTE_GEOMETRY_QA
    if (logToFile) pjdv_note_trace_frame(&s);
#endif
}
