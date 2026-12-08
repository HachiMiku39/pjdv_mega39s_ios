#include "chart_config.h"
#if PJDV_NOTE_GEOMETRY_QA
// Short bounded capture. The ordinary presenter never opens diagnostic files.
static void pjdv_note_trace_time(uint64_t frame, double actual, bool half) {
    static dispatch_once_t once;
    static bool enabled;
    dispatch_once(&once, ^{const char *v=getenv("PJDV_QA_UI_TIMING"); enabled=v && !strcmp(v,"1");});
    if (!enabled) return;
    enum { capacity=960 };
    typedef struct { uint64_t frame; double time; bool half; } Event;
    static Event events[capacity];
    static unsigned used;
    static os_unfair_lock lock=OS_UNFAIR_LOCK_INIT;
    bool save=false;
    os_unfair_lock_lock(&lock);
    // Start on a genuine second image so loading screens do not use the budget.
    if ((used || half) && used<capacity) {
        events[used++]=(Event){frame,actual,half};
        save=used==capacity;
    }
    os_unfair_lock_unlock(&lock);
    if (!save) return;
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY,0), ^{
        const char *dir=getenv("DM_TEMP");
        if (!dir) return;
        NSString *path=[@(dir) stringByAppendingPathComponent:@"note-presented-times.tsv"];
        NSMutableString *table=[NSMutableString stringWithString:@"sourceFrame\tpresentedTime\tlayerSample\n"];
        for(unsigned i=0;i<capacity;i++)
            [table appendFormat:@"%llu\t%.9f\t%s\n",(unsigned long long)events[i].frame,events[i].time,
             events[i].half?"half":"source"];
        [table writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    });
}

#else
static inline void pjdv_note_trace_time(uint64_t frame,double actual,bool half) {}
#endif
