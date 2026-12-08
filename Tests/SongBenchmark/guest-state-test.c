// Test the scheduler transitions and file-read hooks using synthetic catalogue bytes.
#include "pjdv_benchmark.c"
#include "pjdv_bench_fd.h"
#include <assert.h>

module_t g_mod[MAX_MOD];
int g_nmod;
static int rhythm_task;
int pjdv_guest_autoplay_supported(void){return 1;}
static int result_task;
int pjdv_guest_result_screen(void){return result_task;}
int pjdv_guest_rhythm_playback(void){return rhythm_task;}
void pjdv_bench_clear_host_input(void){}
uint64_t pjdv_autoplay_hits(void){return 1;}

static const char database[] =
    "pv_266.difficulty.extreme.length=1\n"
    "pv_266.difficulty.extreme.0.edition=0\n"
    "pv_266.difficulty.extreme.0.script_file_name=rom/script/pv_266_extreme.dsc\n";
static pthread_mutex_t io_lock=PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t io_event=PTHREAD_COND_INITIALIZER;
static bool block_next,waiting,released;
static unsigned read_calls;

ssize_t dm_data_pread(int fd,void *buf,size_t n,off_t offset){
    (void)fd;
    pthread_mutex_lock(&io_lock);
    read_calls++;
    if(block_next){
        waiting=true;pthread_cond_broadcast(&io_event);
        while(!released)pthread_cond_wait(&io_event,&io_lock);
    }
    pthread_mutex_unlock(&io_lock);
    assert(offset>=0 && (size_t)offset+n<=sizeof database-1);
    memcpy(buf,database+offset,n);
    return (ssize_t)n;
}
static void start_catalog(void){
    pjdv_bench_reset();
    pthread_mutex_lock(&lock);
    ++runEpoch;run.checked=true;set_phase(PJ_BENCH_NAVIGATING);
    pthread_mutex_unlock(&lock);
    bench_catalog_opened(17,sizeof database-1);
}
static void *partial_read(void *unused){
    (void)unused;
    pjdv_bench_catalog_read(17,sizeof database-1,database+4,7,4,
                            bench_catalog_generation(17),bench_catalog_consumed);
    return NULL;
}
int main(void){
    assert(pjdv_bench_is_catalog("rom:/rom/pv_db.txt"));
    assert(pjdv_bench_is_catalog("dlc7:/rom/dlc7_pv_db.txt"));
    assert(!pjdv_bench_is_catalog("rom:/rom/pv_db.txt.bak"));
    start_catalog();
    pjdv_bench_catalog_read(17,sizeof database-1,database,sizeof database-1,0,
                            bench_catalog_generation(17),bench_catalog_consumed);
    const char *chart=NULL;
    assert(read_calls==0 && bench_pick_chart(&run.catalog,&chart)==3);
    assert(!strcmp(chart,"rom/script/pv_266_extreme.dsc"));
    assert(bench_catalog_generation(17)==0);

    start_catalog();
    partial_read(NULL);
    assert(read_calls==1 && bench_pick_chart(&run.catalog,&chart)==3);

    start_catalog();
    block_next=true;
    pthread_t worker;assert(!pthread_create(&worker,NULL,partial_read,NULL));
    pthread_mutex_lock(&io_lock);
    while(!waiting)pthread_cond_wait(&io_event,&io_lock);
    pthread_mutex_unlock(&io_lock);
    // UI polling/cancellation must finish while the guest's storage is unresponsive.
    assert(pjdv_bench_phase()==PJ_BENCH_NAVIGATING);
    pjdv_bench_cancel();assert(pjdv_bench_phase()==PJ_BENCH_CANCELLED);
    bench_file_closing(17);start_catalog();
    pthread_mutex_lock(&io_lock);released=true;pthread_cond_broadcast(&io_event);pthread_mutex_unlock(&io_lock);
    pthread_join(worker,NULL);
    assert(bench_pick_chart(&run.catalog,&chart)==-1 && bench_catalog_generation(17)!=0);

    set_phase(PJ_BENCH_PLAYING);rhythm_task=1;
    pjdv_bench_open("rom:/2d/spr_nswgam_result.farc",0,1);
    pjdv_bench_open("rom:/bgm/result_verB_clear.ogg",0,1);
    assert(pjdv_bench_phase()==PJ_BENCH_PLAYING);
    rhythm_task=-1;result_task=-1;assert(pjdv_bench_phase()==PJ_BENCH_PLAYING);
    rhythm_task=0;assert(pjdv_bench_phase()==PJ_BENCH_PLAYING);
    rhythm_task=1;result_task=1;assert(pjdv_bench_phase()==PJ_BENCH_RESULT);
    pjdv_bench_reset();
    run.checked=true;run.chartOpened=true;set_phase(PJ_BENCH_CHART_LOADING);
    assert(pjdv_bench_phase()==PJ_BENCH_PLAYING);
    assert(pjdv_bench_phase()==PJ_BENCH_PLAYING); // active residue from an earlier screen
    result_task=0;assert(pjdv_bench_phase()==PJ_BENCH_PLAYING);
    result_task=1;assert(pjdv_bench_phase()==PJ_BENCH_RESULT); // no asset re-open required
    puts("PASS catalogue read reuse, segmented fallback, slow-storage cancellation, reused FD, early resource preload and verified result-task activation");
    return 0;
}
