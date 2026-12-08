// Exercise the real coordinator and asynchronous worker. Only the platform,
// filesystem and GPU dependencies are replaced with fault-injection stubs.
#include "hle.h"
#include <assert.h>
#include <unistd.h>

static void stage(const char *message) { (void)message; }
#include "pjdv_session.inc"

static _Atomic int owner, pauseFails, commitError, commitCount, resumeCount, releaseCount;
static module_t retailMain;

int pjdv_bench_owns_session(void) { return owner; }
int pjdv_bench_phase(void) { return PJ_BENCH_RESULT; }
int pjdv_threads_quiesce(uint64_t timeout) { (void)timeout; return !pauseFails; }
void pjdv_threads_resume(void) { resumeCount++; }
int pjdv_fs_exit_commit(void) { commitCount++; return commitError; }
void pjdv_fs_session_end(void) { releaseCount++; }
void dm_gfx_suspend(int enable) { (void)enable; }
void mtl_present_discard(int discard) { (void)discard; }
int pjdv_metal_session_end(void) { return 1; }
int pjdv_metal_session_finish(void) { return 1; }
int pjdv_threads_reap(uint64_t timeout) { (void)timeout; return 1; }
int pjdv_guest_reset(char *error,size_t n) { (void)error; (void)n; return 1; }
void pjdv_diag_stop(void) {}
void pjdv_audio_session_end(void) {}
void pjdv_avc_session_end(void) {}
void pjdv_vibration_session_end(void) {}
void pjdv_threads_stop(void) {}
void pjdv_thread_checkpoint(void) {}
void pjdv_nvn_session_end(void) {}
void pjdv_vi_session_end(void) {}
void pjdv_os_session_end(void) {}
void pjdv_oe_session_end(void) {}
void pjdv_svc_session_end(void) {}
void pjdv_hle_session_end(void) {}
void pjdv_loader_session_end(void) {}
void pjdv_end_game_graphics(void) {}
void pjdv_metal_session_report(void) {}
void *objc_autoreleasePoolPush(void) { return NULL; }
void objc_autoreleasePoolPop(void *pool) { (void)pool; }

module_t *module_of(const void *address) { (void)address; return &retailMain; }
static void *shop_exit(void *unused) {
    (void)unused;
    pjdv_exit_from_shop((uint64_t)retailMain.base + 0x6f4eb4);
    return NULL;
}
static void normal_exit(void) {
    pthread_t guest;
    assert(!pthread_create(&guest,NULL,shop_exit,NULL));
    for (int i=0;i<2000 && !pjdv_exit_prompt_pending();i++) usleep(1000);
    assert(pjdv_exit_prompt_pending());
    pjdv_exit_answer(1);
    assert(!pthread_join(guest,NULL));
}
static void wait_phase(int phase) {
    for (int i=0;i<2000 && pjdv_session_phase()!=phase;i++) usleep(1000);
    assert(pjdv_session_phase()==phase);
}
int main(void) {
    strcpy(retailMain.name,"main");
    atomic_store(&session_phase,2);
    commitError=ENOSPC;
    assert(!pjdv_bench_request_exit());
    normal_exit();
    assert(pjdv_session_phase()==2 && pjdv_exit_last_error()==ENOSPC);
    assert(commitCount==1 && resumeCount==1 && releaseCount==0);
    normal_exit();
    assert(pjdv_session_phase()==2 && pjdv_exit_last_error()==ENOSPC && commitCount==2);
    commitError=0;
    normal_exit();
    assert(pjdv_session_phase()==0 && commitCount==3 && releaseCount==1);

    atomic_store(&session_phase,2);
    owner=1; pauseFails=1; commitError=ENOSPC;
    assert(pjdv_bench_request_exit()==1);
    wait_phase(2);
    assert(pjdv_exit_last_error()==ETIMEDOUT && releaseCount==1 && commitCount==3);
    pauseFails=0;
    assert(pjdv_bench_request_exit()==1);
    wait_phase(0);
    assert(!pjdv_exit_last_error() && releaseCount==2 && commitCount==3);

    // Even with benchmark ownership, the ordinary exit entry still commits.
    atomic_store(&session_phase,2);
    normal_exit();
    assert(pjdv_session_phase()==2 && pjdv_exit_last_error()==ENOSPC && commitCount==4 && releaseCount==2);
    puts("PASS ordinary commits under ENOSPC, isolated discard under ENOSPC, pause failure and retry");
}
