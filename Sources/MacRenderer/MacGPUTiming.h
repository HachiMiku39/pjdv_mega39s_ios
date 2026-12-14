#pragma once
#include <pthread.h>
#include <stdint.h>
#include <stdbool.h>
#include <string.h>
#include <math.h>

// Completion handlers can run concurrently with the presenter and submitter.
// The slot generation, pending count and span form one observation. Do not
// hold this lock while calling Metal, issuing callbacks or waiting for work.
typedef struct { uint64_t frame, ns, t0, t1, generation; unsigned pending; } PJMacGPUTime;
static PJMacGPUTime macTimes[1024];
static uint64_t macGeneration;
static pthread_mutex_t macTimingMutex=PTHREAD_MUTEX_INITIALIZER;
static void macResetTiming(void) {
    pthread_mutex_lock(&macTimingMutex);
    memset(macTimes,0,sizeof macTimes);
    pthread_mutex_unlock(&macTimingMutex);
}
static uint64_t macTimeBegin(uint64_t f) {
    pthread_mutex_lock(&macTimingMutex);
    PJMacGPUTime *s=macTimes+(f%1024);
    if(!s->generation || s->frame!=f)
        *s=(PJMacGPUTime){.frame=f,.generation=++macGeneration,.t0=UINT64_MAX};
    ++s->pending;
    uint64_t ticket=s->generation;
    pthread_mutex_unlock(&macTimingMutex);
    return ticket;
}
static void macTimeEnd(uint64_t f,uint64_t ticket,double begin,double end) {
    pthread_mutex_lock(&macTimingMutex);
    PJMacGPUTime *s=macTimes+(f%1024);
    if(s->generation==ticket && s->pending) {
        if(begin>0 && end>begin && end<18446744073.0) {
            uint64_t a=(uint64_t)(begin*1e9), b=(uint64_t)(end*1e9);
            s->ns+=b-a;
            if(a<s->t0)s->t0=a;
            if(b>s->t1)s->t1=b;
        }
        --s->pending;
    }
    pthread_mutex_unlock(&macTimingMutex);
}
static bool macTimeRead(uint64_t f,PJMacGPUTime *out) {
    pthread_mutex_lock(&macTimingMutex);
    *out=macTimes[f%1024];
    pthread_mutex_unlock(&macTimingMutex);
    return out->generation && f==out->frame && !out->pending && out->t1>out->t0;
}
