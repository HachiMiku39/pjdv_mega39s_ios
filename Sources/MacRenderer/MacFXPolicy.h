#pragma once
#include <stdint.h>
#include <stdbool.h>
#include <stdatomic.h>
#include <math.h>
// Publish height and mode together. UIKit writes only at session start.
// Submit/completion threads never access UserDefaults or mutable UI state.
enum { PJSpatial=0, PJTemporal=1, PJAdaptive=2, PJProbe=3 };
static inline uint32_t macPackMode(int h,int mode) {
    if (h!=720 && h!=900 && h!=1080) return 0;
    if (h!=900 || mode<0 || mode>PJProbe) mode=PJSpatial;
    return (uint32_t)h | ((uint32_t)mode<<16);
}
static inline int macConfiguredHeight(uint32_t v){return v & 65535;}
static inline int macConfiguredMode(uint32_t v){return v>>16;}
typedef struct {
    uint64_t frame;
    unsigned hot, cool, hold, height;
} PJMacBudget;
// Called once per distinct guest frame on the submission thread. Reject missing
// feedback and outliers (paused/resumed, captures or cold-start PSO builds).
static inline unsigned macBudgetSample(PJMacBudget *s,uint64_t frame,double gpuMs) {
    if(!s->height || frame<s->frame) *s=(PJMacBudget){.height=900,.hold=120};
    if(frame==s->frame)return s->height;
    if(frame-s->frame>4)s->hot=s->cool=0;
    s->frame=frame;
    if(s->hold){s->hold--;return s->height;}
    if(!isfinite(gpuMs)||gpuMs<=0 || gpuMs>45){s->hot=s->cool=0;return s->height;}
    s->hot = gpuMs>15.4 ? s->hot+1 : 0;
    s->cool = gpuMs<10.4 ? s->cool+1 : 0;
    if((s->height==900 && s->hot>=12)||(s->height==810 && s->cool>=240)){
        s->height=s->height==900 ? 810 : 900;
        s->hot=s->cool=0;s->hold=240;
    }
    return s->height;
}
static inline bool macSceneSize(unsigned w,unsigned h) {
    return (h==720 || h==810 || h==900) && w==h*16/9;
}
static inline bool macRetainHistory(uint64_t prev,uint64_t now,bool sameDepth,bool reverseChanged) {
    return prev && now>prev && now-prev==1 && sameDepth && !reverseChanged;
}
