#include "hle.h"
#include "pjdv_benchmark.h"
#include "pjdv_bench_catalog.h"
#include "pjdv_profile.h"
#include <ctype.h>
#include <fcntl.h>
#include <errno.h>
#include <limits.h>
#include <mach/mach.h>
#include <stdatomic.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>
#include <uuid/uuid.h>

extern int pjdv_guest_autoplay_supported(void),pjdv_guest_rhythm_playback(void),pjdv_guest_result_screen(void);
extern uint64_t pjdv_autoplay_hits(void);
static pthread_mutex_t lock=PTHREAD_MUTEX_INITIALIZER;
// Only catalogue readers share this lock. UI polling and cancellation never wait for I/O.
static pthread_mutex_t catalog_lock=PTHREAD_MUTEX_INITIALIZER;
static uint64_t runEpoch;
static struct {
    BenchCatalog catalog;
    char block[8192],line[1024];
} scan;
static _Atomic int phase,problem,chart=-1,owned;
static struct {
    BenchCatalog catalog;
    char save[PATH_MAX],script[PJ_PATH];
    bool checked,opening,seeded,cover,preview,chartOpened,resultWasIdle;
    uint64_t since;
} run;
static uint64_t bench_now(void) { return clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW); }
static void set_phase(int next) {
    if(atomic_load(&phase)==next)return;
    atomic_store(&phase,next);run.since=bench_now();LOG("benchmark phase=%d chart=%d error=%d",next,atomic_load(&chart),atomic_load(&problem));
}
static void fail(int error) {
    atomic_store(&problem,error);set_phase(PJ_BENCH_FAILED);
}
static bool isolated_path(const char *save,const char *root) {
    char ra[PATH_MAX],sa[PATH_MAX];uuid_t uuid;
    if(!root || !save || !realpath(root,ra) || !realpath(save,sa))return false;
    const char *tail=strrchr(ra,'/');if(!tail || strcmp(tail+1,"AutoPlay"))return false;
    size_t length=strlen(ra);if(strncmp(sa,ra,length)||sa[length]!='/')return false;
    const char *name=sa+length+1;
    size_t raw=strlen(root);if(strncmp(save,root,raw)||save[raw]!='/' || strcmp(save+raw+1,name))return false;
    if(strlen(name)!=36+10 || strcmp(name+36,"/GuestSave"))return false;
    char id[37];memcpy(id,name,36);id[36]=0;if(uuid_parse(id,uuid))return false;
    const char *files[]={"sys.dat","pl.dat"};
    for(int i=0;i<2;i++){
        char file[PATH_MAX];struct stat st;
        if(snprintf(file,sizeof file,"%s/%s",save,files[i])>=(int)sizeof file)return false;
        if(lstat(file,&st)!=0){if(errno==ENOENT)continue;return false;}
        if(!S_ISREG(st.st_mode)||st.st_nlink!=1)return false;
    }
    return true;
}
int pjdv_bench_begin(const char *save,const char *root) {
    pthread_mutex_lock(&lock);
    if(atomic_load(&phase)!=PJ_BENCH_IDLE){pthread_mutex_unlock(&lock);return 0;}
    ++runEpoch;memset(&run,0,sizeof run);atomic_store(&owned,0);atomic_store(&problem,0);atomic_store(&chart,-1);
    if(!pjdv_guest_autoplay_supported())fail(PJ_BENCH_UNSUPPORTED_BUILD);
    else if(!isolated_path(save,root))fail(PJ_BENCH_SAVE_ISOLATION);
    else {strlcpy(run.save,save,sizeof run.save);set_phase(PJ_BENCH_PREPARING);}
    bool ok=atomic_load(&phase)==PJ_BENCH_PREPARING;pthread_mutex_unlock(&lock);return ok;
}
int pjdv_bench_owns_session(void){return atomic_load(&owned);}
void pjdv_bench_bind_save(const char *save){
    pthread_mutex_lock(&lock);
    if(atomic_load(&phase)!=PJ_BENCH_IDLE && run.save[0] && save && !strcmp(save,run.save) && !atomic_load(&owned)){
        atomic_store(&owned,1);
        pjdv_bench_clear_host_input();
    }
    pthread_mutex_unlock(&lock);
}
int pjdv_bench_active(void) { int p=atomic_load(&phase);return p>=PJ_BENCH_PREPARING && p<=PJ_BENCH_PLAYING; }
int pjdv_bench_error(void) {return atomic_load(&problem);}
int pjdv_bench_chart(void) {return atomic_load(&chart);}
void pjdv_bench_cancel(void){pthread_mutex_lock(&lock);if(pjdv_bench_active())set_phase(PJ_BENCH_CANCELLED);pthread_mutex_unlock(&lock);}
void pjdv_bench_reset(void){pthread_mutex_lock(&lock);memset(&run,0,sizeof run);atomic_store(&owned,0);atomic_store(&problem,0);atomic_store(&chart,-1);set_phase(PJ_BENCH_IDLE);pthread_mutex_unlock(&lock);}
static module_t *bench_main(void) {
    for(int i=0;i<g_nmod;i++)if(!strcmp(g_mod[i].name,"main"))return &g_mod[i];
    return NULL;
}
static bool verified_retail(void){
    module_t *m=bench_main();if(!m || m->size<0xbe39f370u+64)return false;
    static const uint8_t profile[]={0x00,0x74,0x44,0x39,0xc0,0x03,0x5f,0xd6};
    static const uint8_t task[]={0x81,0x1f,0x00,0xb0,0x21,0x14,0x0c,0x91};
    return !memcmp(m->base+0xca300,profile,sizeof profile) && !memcmp(m->base+0x6dd190,task,sizeof task);
}
static bool suffix(const char *str,const char *tail){
    size_t a=strlen(str),b=strlen(tail);return a>=b && !memcmp(str+a-b,tail,b);
}
bool pjdv_bench_is_catalog(const char *path) {
    const char *leaf=path?strrchr(path,'/'):NULL;
    return leaf && (!strcmp(leaf+1,"pv_db.txt") || suffix(leaf+1,"_pv_db.txt"));
}
static void scan_catalog(int fd,uint64_t size,const void *buffer,size_t bytes,int64_t offset) {
    if(!size || size>64*1024*1024){scan.catalog.bad=true;return;}
    const char *complete=(offset==0 && bytes==size)?buffer:NULL;
    size_t used=0;bool overflow=false;
    for(uint64_t pos=0;pos<size;){
        size_t n=size-pos>sizeof scan.block?sizeof scan.block:(size_t)(size-pos);
        const char *chunk=complete?complete+pos:scan.block;
        if(!complete){
            // Segmented guest reads still need the complete effective database.
            ssize_t got=dm_data_pread(fd,scan.block,n,(off_t)pos);
            if(got<0 && errno==EINTR)continue;
            if(got<=0){scan.catalog.bad=true;return;}
            n=(size_t)got;
        }
        for(size_t i=0;i<n;i++){
            if(chunk[i]=='\n'||chunk[i]=='\r'){
                if(overflow && !strncmp(scan.line,"pv_266.difficulty.",18))scan.catalog.bad=true;
                if(!overflow){scan.line[used]='\0';bench_parse_line(&scan.catalog,scan.line);}
                used=0;overflow=false;
            }else if(used<sizeof scan.line-1)scan.line[used++]=chunk[i];else overflow=true;
        }
        pos+=n;
    }
    if(overflow && !strncmp(scan.line,"pv_266.difficulty.",18))scan.catalog.bad=true;
    if(!overflow){scan.line[used]=0;bench_parse_line(&scan.catalog,scan.line);}
}
void pjdv_bench_catalog_read(int fd,uint64_t size,const void *buffer,size_t bytes,int64_t offset,
                             uint64_t token,bool (*accept)(uint64_t,uint64_t)){
    if(!bytes || !token || !accept)return;
    pthread_mutex_lock(&catalog_lock);
    pthread_mutex_lock(&lock);
    bool needed=pjdv_bench_active() && !run.seeded;
    uint64_t epoch=runEpoch;
    if(needed)scan.catalog=run.catalog;
    pthread_mutex_unlock(&lock);
    if(needed)scan_catalog(fd,size,buffer,bytes,offset);
    pthread_mutex_lock(&lock);
    if(accept((uint64_t)fd,token) && needed && epoch==runEpoch && pjdv_bench_active() && !run.seeded)run.catalog=scan.catalog;
    pthread_mutex_unlock(&lock);
    pthread_mutex_unlock(&catalog_lock);
}
void pjdv_bench_open(const char *path,int fd,int64_t size){
    if(!pjdv_bench_active() || !path)return;
    const char *leaf=strrchr(path,'/');if(!leaf)return;leaf++;
    int stage=atomic_load(&phase);
    if(stage==PJ_BENCH_CHART_LOADING || stage==PJ_BENCH_PLAYING)return;
    pthread_mutex_lock(&lock);
    if(!pjdv_bench_active())goto out;
    if(!run.checked){
        if(!verified_retail()){fail(PJ_BENCH_UNSUPPORTED_BUILD);goto out;}
        const char *save=getenv("DM_SAVE");
        if(!save || strcmp(save,run.save)){fail(PJ_BENCH_SAVE_ISOLATION);goto out;}
        run.checked=true;
    }
    (void)fd;(void)size;
    if(!run.opening && (!strcmp(leaf,"SEGAlogo_Attack_White_Ver.4.mp4") || !strcmp(leaf,"MEGA39sOP.mp4"))){
        run.opening=true;set_phase(PJ_BENCH_NAVIGATING);
    }
    if(!strncmp(leaf,"spr_sel_pv",10) && isdigit((unsigned char)leaf[10]) && suffix(leaf,".farc") && atomic_load(&phase)==PJ_BENCH_NAVIGATING){
        if(!run.seeded){fail(PJ_BENCH_PROFILE);goto out;}
        if(strcmp(leaf,"spr_sel_pv266.farc")){fail(PJ_BENCH_WRONG_SELECTION);goto out;}
        run.cover=true;
    }
    if(run.cover && strstr(path,"/sound/song/") && suffix(leaf,".ogg") && atomic_load(&phase)==PJ_BENCH_NAVIGATING){
        if(strcmp(leaf,"pv_266.ogg")){fail(PJ_BENCH_WRONG_SELECTION);goto out;}
        run.preview=true;
    }
    if(suffix(leaf,".dsc") && strstr(path,"/script/") && atomic_load(&phase)==PJ_BENCH_NAVIGATING){
        if(!run.cover || !run.preview || !run.script[0] || !suffix(path,run.script)){fail(PJ_BENCH_WRONG_SELECTION);goto out;}
        run.chartOpened=true;set_phase(PJ_BENCH_CHART_LOADING);
    }
out:pthread_mutex_unlock(&lock);
}
void pjdv_bench_profile_read(const char *path,void *buffer,size_t size,int64_t offset){
    if(!pjdv_bench_active() || !path || strcmp(path,"savedata:/sys.dat"))return;
    pthread_mutex_lock(&catalog_lock);
    pthread_mutex_lock(&lock);
    if(!pjdv_bench_active() || run.seeded)goto out;
    if(!run.checked || offset || size!=PJDV_PROFILE_BYTES || !buffer){fail(PJ_BENCH_PROFILE);goto out;}
    uint8_t *b=buffer;int32_t ver,old,diff,group;memcpy(&ver,b,4);memcpy(&diff,b+0x1525a8,4);
    memcpy(&old,b+0x1525ac,4);memcpy(&group,b+0x1525b4,4);
    if(ver!=0 || diff<0 || diff>4 || old<0 || old>24575 || group<0 || group>32){fail(PJ_BENCH_PROFILE);goto out;}
    const char *script=NULL;int rank=bench_pick_chart(&run.catalog,&script);
    if(rank<0){fail(rank==-1?PJ_BENCH_CHART_MISSING:PJ_BENCH_CATALOG);goto out;}
    // The game's own serialized menu preferences in its read buffer, never the user's file.
    int32_t id=266,targetGroup=1,edition=0;
    memcpy(b+0x1525a8,&rank,4);memcpy(b+0x1525ac,&id,4);memcpy(b+0x1525b0,&edition,4);memcpy(b+0x1525b4,&targetGroup,4);
    strlcpy(run.script,script,sizeof run.script);atomic_store(&chart,rank);run.seeded=true;
    LOG("benchmark selected PV266 rank=%d expected=%s",rank,run.script);
out:pthread_mutex_unlock(&lock);pthread_mutex_unlock(&catalog_lock);
}
int pjdv_bench_phase(void){
    int p=atomic_load(&phase);if(!pjdv_bench_active())return p;
    pthread_mutex_lock(&lock);p=atomic_load(&phase);
    if(p==PJ_BENCH_CHART_LOADING && run.chartOpened && pjdv_autoplay_hits() && pjdv_guest_rhythm_playback()==1){
        run.resultWasIdle=pjdv_guest_result_screen()==0;
        set_phase(PJ_BENCH_PLAYING);
    }else if(p==PJ_BENCH_PLAYING){
        int result=pjdv_guest_result_screen();
        if(result==0)run.resultWasIdle=true;
        if(result==1 && run.resultWasIdle)set_phase(PJ_BENCH_RESULT);
    }
    if(pjdv_bench_active()){
        uint64_t timeout=atomic_load(&phase)==PJ_BENCH_PLAYING?900:180;
        if(bench_now()-run.since>timeout*1000000000ULL)fail(p==PJ_BENCH_PLAYING?PJ_BENCH_RESULT_UNCONFIRMED:PJ_BENCH_NAVIGATION_TIMEOUT);
    }
    p=atomic_load(&phase);pthread_mutex_unlock(&lock);return p;
}
uint64_t pjdv_bench_pad(uint64_t frame){
    if(atomic_load(&phase)!=PJ_BENCH_NAVIGATING)return 0;
    pthread_mutex_lock(&lock);
    // The game polls several controller APIs per frame. All reads get the same edge.
    // Never send a confirm through an unverified song preview, chart or result.
    bool canConfirm=atomic_load(&phase)==PJ_BENCH_NAVIGATING && run.opening && (!run.cover || run.preview);
    pthread_mutex_unlock(&lock);return canConfirm && frame%24<3 ? 1u:0u;
}
