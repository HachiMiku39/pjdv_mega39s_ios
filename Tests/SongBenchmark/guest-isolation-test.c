#include "hle.h"
#include "pjdv_benchmark.h"
#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <sys/stat.h>
#include <unistd.h>
module_t g_mod[MAX_MOD];int g_nmod;
void pjdv_bench_clear_host_input(void){} /* Actual input path is covered by guest-input-test. */
int pjdv_guest_autoplay_supported(void){return 1;}
int pjdv_guest_result_screen(void){return 0;}
int pjdv_guest_rhythm_playback(void){return 0;}
uint64_t pjdv_autoplay_hits(void){return 0;}
ssize_t dm_data_pread(int fd,void *buf,size_t n,off_t offset){return pread(fd,buf,n,offset);}
int main(int argc,char **argv){
 assert(argc==2);char root[PATH_MAX],uuid[PATH_MAX],save[PATH_MAX],normal[PATH_MAX],sys[PATH_MAX],linkdir[PATH_MAX];
 snprintf(root,sizeof root,"%s/AutoPlay",argv[1]);assert(!mkdir(root,0700));
 snprintf(uuid,sizeof uuid,"%s/A290AB46-61F1-4674-9A44-BF2475B69645",root);assert(!mkdir(uuid,0700));
 snprintf(save,sizeof save,"%s/GuestSave",uuid);assert(!mkdir(save,0700));
 snprintf(normal,sizeof normal,"%s/GuestSave",argv[1]);assert(!mkdir(normal,0700));
 assert(!pjdv_bench_begin(normal,root));assert(pjdv_bench_error()==PJ_BENCH_SAVE_ISOLATION);assert(!pjdv_bench_owns_session());
 pjdv_bench_reset();assert(pjdv_bench_begin(save,root));pjdv_bench_bind_save(normal);assert(!pjdv_bench_owns_session());
 pjdv_bench_bind_save(save);assert(pjdv_bench_owns_session());pjdv_bench_cancel();assert(pjdv_bench_phase()==PJ_BENCH_CANCELLED);
 assert(!pjdv_bench_begin(save,root));pjdv_bench_reset();assert(!pjdv_bench_owns_session() && pjdv_bench_phase()==0);
 snprintf(sys,sizeof sys,"%s/sys.dat",save);snprintf(linkdir,sizeof linkdir,"%s/source",normal);
 int fd=open(linkdir,O_RDWR|O_CREAT|O_EXCL,0600);assert(fd>=0);assert(!close(fd));assert(!link(linkdir,sys));
 assert(!pjdv_bench_begin(save,root));assert(pjdv_bench_error()==PJ_BENCH_SAVE_ISOLATION);assert(!unlink(sys));pjdv_bench_reset();
 assert(!symlink(linkdir,sys));assert(!pjdv_bench_begin(save,root));assert(pjdv_bench_error()==PJ_BENCH_SAVE_ISOLATION);pjdv_bench_reset();
 assert(pjdv_bench_chart()==-1 && !pjdv_bench_pad(1));puts("PASS ordinary save, wrong owner, cancellation, active run exclusion, reset, hardlink/symlink rejection, disabled HID output");
}
