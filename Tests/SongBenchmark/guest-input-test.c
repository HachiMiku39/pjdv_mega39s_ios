// Exercise the actual host input setters and guest HID reads on both sides of
// an isolated benchmark, including short-tap latches and held stick axes.
#include "hle_hid.c"
#include <assert.h>
#include <limits.h>
#include <sys/stat.h>
#include <unistd.h>

module_t g_mod[MAX_MOD];
int g_nmod;
int pjdv_guest_autoplay_supported(void){return 1;}
int pjdv_guest_result_screen(void){return 0;}
int pjdv_guest_rhythm_playback(void){return 0;}
uint64_t pjdv_autoplay_hits(void){return 0;}
uint64_t dm_nvn_frame_count(void){return 1;}
void pjdv_profile_input_poll(void *caller){(void)caller;}
module_t *module_of(const void *p){(void)p;return NULL;}
uint64_t now_ns(void){static uint64_t t;return ++t;}
uint64_t guest_ns(void){return now_ns();}
void pjdv_host_vibration_send(int32_t side,float a,float b,float c,float d){(void)side;(void)a;(void)b;(void)c;(void)d;}
ssize_t dm_data_pread(int fd,void *p,size_t n,off_t off){return pread(fd,p,n,off);}

static NpadState read_pad(void){
    NpadState state;
    uint32_t player=0;
    h_hid_GetFullKey(&state,&player);
    return state;
}
static int read_touch4(void){
    uint8_t buffer[0xb0];
    h_hid_GetTouch4(buffer);
    int32_t n;memcpy(&n,buffer+8,sizeof n);return n;
}
static void human_input(void){
    const dm_touch point={2,0.3f,0.7f};
    dm_input_set((1ULL<<10)|(1ULL<<0),28000,-23000,-25000,24000);
    dm_touch_set(&point,1);
    dm_touch_set(NULL,0);
}
static void neutral(void){
    NpadState p=read_pad();assert(!p.buttons && !p.lx && !p.ly && !p.rx && !p.ry);
    uint32_t id=NPAD_HANDHELD;NpadState integrated;h_hid_GetHandheld(&integrated,&id);
    assert(!integrated.buttons && !integrated.lx && !integrated.ry);
    assert(!read_touch4());
    TouchState16 touch;assert(h_hid_GetTouch(&touch,1)==1 && touch.count==0);
}
int main(int argc,char **argv){
    assert(argc==2);char root[PATH_MAX],uuid[PATH_MAX],save[PATH_MAX];
    snprintf(root,sizeof root,"%s/AutoPlay",argv[1]);assert(!mkdir(root,0700));
    snprintf(uuid,sizeof uuid,"%s/0882F71B-4DF6-44DA-9BE8-9BCAE28CD0ED",root);assert(!mkdir(uuid,0700));
    snprintf(save,sizeof save,"%s/GuestSave",uuid);assert(!mkdir(save,0700));
    human_input();assert(read_pad().lx==28000 && read_touch4()==1);
    // A queued second event and a held button precede ownership of the throwaway save.
    human_input();assert(pjdv_bench_begin(save,root));
    pjdv_bench_bind_save(save);assert(pjdv_bench_owns_session());neutral();
    for(int i=0;i<32;i++){human_input();neutral();}
    pjdv_bench_cancel();assert(pjdv_bench_phase()==PJ_BENCH_CANCELLED);
    human_input();neutral(); // waiting for normal shutdown must not leak user input
    pjdv_bench_reset();neutral();
    human_input();NpadState after=read_pad();assert((after.buttons&(1ULL<<10)) && after.rx==-25000 && read_touch4()==1);
    assert(read_touch4()==1 && read_touch4()==0);
    puts("PASS full-key/handheld input source, held axes, latched button/taps, 4/16-contact Touch Play, cancel, and next ordinary session.");
}
