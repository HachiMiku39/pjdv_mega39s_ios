#include "MacFXPolicy.h"
#include "MacGPUTiming.h"
#include "MacFXAA.h"
#include "pjdv_note_exchange.h"
#include <stdio.h>
#include <assert.h>
#include <pthread.h>
static _Atomic uint32_t config;
static _Atomic uint64_t newest;
static PJDVNoteExchange notes=PJDV_NOTE_EXCHANGE_INIT;
static void *producer(void *ctx) {
    (void)ctx;
    for(uint64_t i=1;i<=50000;i++){
        uint64_t ticket=macTimeBegin(i);
        macTimeEnd(i,ticket,1,1.001);
        const PJDVNoteSnapshot s={.sourceFrame=i,.count=i%64+1};
        uint64_t epoch=atomic_load(&notes.epoch);
        if(pjdv_note_exchange_put(&notes,&s,epoch))atomic_store(&newest,i);
        atomic_store(&config,i%2 ? macPackMode(900,PJAdaptive) : macPackMode(1080,PJTemporal));
    }
    return NULL;
}
static void *reader(void *ctx) {
    (void)ctx;
    for(int j=0;j<100000;j++){
        uint32_t v=atomic_load(&config);
        assert((macConfiguredHeight(v)==900 && macConfiguredMode(v)==PJAdaptive) ||
               (macConfiguredHeight(v)==1080 && macConfiguredMode(v)==PJSpatial));
        uint64_t f=atomic_load(&newest);
        PJMacGPUTime sample;
        if(macTimeRead(f,&sample))assert(sample.frame==f && sample.ns>=999999 && sample.ns<=1000001 && sample.t0<sample.t1);
        PJDVNoteSnapshot s;
        if(pjdv_note_exchange_get(&notes,f,&s))assert(s.sourceFrame==f && s.count==f%64+1);
    }
    return NULL;
}
int main(void) {
    PJMacGPUTime time;
    uint64_t stale=macTimeBegin(9);
    macResetTiming();
    uint64_t live=macTimeBegin(9);
    macTimeEnd(9,stale,1,4);
    assert(!macTimeRead(9,&time));
    macTimeEnd(9,live,1,1.125);
    assert(macTimeRead(9,&time) && time.ns==125000000);
    uint64_t second=macTimeBegin(9+1024);
    macTimeEnd(9,live,1,2);
    assert(!macTimeRead(9+1024,&time));
    macTimeEnd(9+1024,second,1,1.25);
    assert(macTimeRead(9+1024,&time) && time.ns==250000000);
    PJMacBudget budget={0};
    for(int i=1;i<=131;i++)assert(macBudgetSample(&budget,i,17)==900);
    assert(macBudgetSample(&budget,131,22)==900);
    assert(macBudgetSample(&budget,132,17)==810);
    for(int i=133;i<=611;i++)assert(macBudgetSample(&budget,i,9)==810);
    assert(macBudgetSample(&budget,612,9)==900);
    for(int i=613;i<1100;i++)assert(macBudgetSample(&budget,i,i%2?NAN:80)==900);
    assert(macBudgetSample(&budget,1,24)==900);
    assert(!macRetainHistory(24,26,true,false) && !macRetainHistory(24,25,true,true));
    assert(macRetainHistory(24,25,true,false) && !macRetainHistory(24,25,false,false));
    float guest[5]={1.f/1280,1.f/720,2,3,4}, out[5];
    assert(pjdv_fxaa_constants(guest,sizeof guest,1600,900,out)&&out[0]==1.f/1600&&out[1]==1.f/900);
    assert(pjdv_fxaa_constants(guest,sizeof guest,1440,810,out)&&out[1]==1.f/810);
    assert(!pjdv_fxaa_constants(guest,4,1600,900,out));
    pthread_t t[3];
    atomic_store(&config,macPackMode(900,PJAdaptive));
    assert(!pthread_create(&t[0],NULL,producer,NULL));
    for(int i=1;i<3;i++)assert(!pthread_create(&t[i],NULL,reader,NULL));
    for(int i=0;i<5000;i++){pjdv_note_exchange_reset(&notes);macResetTiming();}
    for(int i=0;i<3;i++)assert(!pthread_join(t[i],NULL));
    puts("PASS: mode publication, adaptive thresholds, history, FXAA, concurrent notes/reset");
}
