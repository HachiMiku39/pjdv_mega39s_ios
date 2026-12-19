#include <assert.h>
#include <stdio.h>
#include "MacNoteCadence.h"
#include <pthread.h>
#include <sched.h>

// Same ownership as production. Only the link thread owns its predictor.
// Submission reads the published step and a session reset may clear it.
static _Atomic unsigned ready;
static void rendezvous(void) {
    atomic_fetch_add(&ready,1);
    while (atomic_load(&ready)<3) sched_yield();
}
static void *publish(void *unused) {
    (void)unused;
    PJMacNotePredictor state={0};
    double t=1;
    rendezvous();
    for(unsigned i=0;i<100000;i++){
        t+=i%8<4 ? 1./120 : 1./80;
        macObserveNoteTick(&state,1+i/400,t);
    }
    return NULL;
}
static void *readSteps(void *unused) {
    (void)unused;
    rendezvous();
    for(unsigned i=0;i<100000;i++){
        double dt=macNoteStep();
        assert(dt==1./120 || fabs(dt-1./80)<1e-9);
    }
    return NULL;
}
static void concurrentSteps(void) {
    pthread_t display,submit;
    atomic_store(&pjNoteStepUS,0);
    assert(!pthread_create(&display,NULL,publish,NULL));
    assert(!pthread_create(&submit,NULL,readSteps,NULL));
    rendezvous();
    for(unsigned i=0;i<10000;i++) atomic_store(&pjNoteStepUS,0);
    assert(!pthread_join(display,NULL));
    assert(!pthread_join(submit,NULL));
    puts("PASS concurrent display prediction, submit reads and session reset");
}

int main(void) {
    concurrentSteps();
    atomic_store(&pjNoteStepUS,0);
    PJMacNotePredictor predictor={0};
    PJDVNoteClock c={0};
    const unsigned rates[]={60,80,90,100,110,120,240};
    for(unsigned i=0;i<sizeof(rates)/sizeof(*rates);i++){
        const unsigned hz=rates[i];
        const uint64_t epoch=i+1;
        const double dt=1./hz;
        for(unsigned j=0;j<240;j++){
            double t=10.+j*dt;
            macObserveNoteTick(&predictor,epoch,t);
            double step=(j<2 || hz<80 || hz>120)?1./120:dt;
            assert(fabs(macNoteStep()-step)<.000001);
            pjdv_note_clock_arm(&c,j+1,epoch,t);
            assert(macTakeNoteTick(&c,epoch,t+dt,false)==(hz>=80 && hz<=120));
            assert(!macTakeNoteTick(&c,epoch,t+dt,false));
        }
    }
    double t=25;
    macObserveNoteTick(&predictor,11,t);
    macObserveNoteTick(&predictor,11,t+.012);
    assert(macNoteStep()==1./120);
    macObserveNoteTick(&predictor,11,t+.024);
    assert(fabs(macNoteStep()-.012)<.000001);
    macObserveNoteTick(&predictor,12,t+.036);
    assert(macNoteStep()==1./120);
    for(int i=0;i<6;i++) {
        const double offsets[]={.008,.008,NAN,-.01,1./60,INFINITY};
        pjdv_note_clock_arm(&c,9,5,t);
        assert(!macTakeNoteTick(&c,i==0?6:5,t+offsets[i],i==1));
        assert(!macTakeNoteTick(&c,5,t+.008,false));
    }
    puts("PASS Mac adaptive ticks, one-shot, epoch, source priority and 60 Hz fallback");
}
