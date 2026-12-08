#include "pjdv_bench_fd.h"
#include <assert.h>
#include <pthread.h>
#include <stdio.h>
static pthread_mutex_t lock=PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t cv=PTHREAD_COND_INITIALIZER;
static int checkpoint;
static void *reopen(void *arg){
    pthread_mutex_lock(&lock);while(checkpoint!=1)pthread_cond_wait(&cv,&lock);
    bench_file_closing(9);bench_file_opened(9,true);
    checkpoint=2;pthread_cond_signal(&cv);pthread_mutex_unlock(&lock);return NULL;
}
int main(void){
    bench_file_opened(9,true);uint64_t before=bench_file_generation(9);assert(before);
    pthread_t t;assert(!pthread_create(&t,NULL,reopen,NULL));
    pthread_mutex_lock(&lock);checkpoint=1;pthread_cond_signal(&cv);
    while(checkpoint!=2)pthread_cond_wait(&cv,&lock);pthread_mutex_unlock(&lock);pthread_join(t,NULL);
    assert(bench_file_generation(9)!=0 && bench_file_generation(9)!=before);
    bench_file_closing(9);assert(!bench_file_generation(9));
    bench_file_opened(9,false);assert(!bench_file_generation(9));
    bench_file_opened(UINT64_MAX,true);assert(!bench_file_generation(UINT64_MAX));
    puts("PASS concurrent descriptor close/reuse, profile-to-profile ABA, ordinary and out-of-range handles");
}
