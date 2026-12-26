// M39 JP 1.0.9. Keep native rows, costume and item offsets unchanged.
// Guest-owned map nodes refer to non-moving rows for the lifetime of a session.
// The serializer (not the filesystem thread) freezes the score bytes.
#include <zlib.h>
enum { SCORE_LIMIT=4096, SCORE_ID_MAX=24575, SCORE_HEADER=80 };
typedef struct {int32_t id; uint8_t bytes[PJDV_SONG_BYTES-4];} M39Song;
_Static_assert(sizeof(M39Song)==PJDV_SONG_BYTES,"score ABI");
static struct {
    M39Song *byID[SCORE_ID_MAX+1],*rows[SCORE_LIMIT];
    unsigned count; int ready,error;
    char identity[65];
    uint8_t *frozen;
    size_t length;
} scoreBank;
static pthread_mutex_t scoreMutex=PTHREAD_MUTEX_INITIALIZER;
static uint32_t score_word(const uint8_t *p){uint32_t n;memcpy(&n,p,4);return n;}
static int score_add(int32_t id,const uint8_t *bytes){
    if(id<=0 || id>SCORE_ID_MAX || scoreBank.byID[id] || scoreBank.count>=SCORE_LIMIT)return EINVAL;
    M39Song *s=calloc(1,sizeof *s);if(!s)return ENOMEM;
    if(bytes)memcpy(s,bytes,PJDV_SONG_BYTES);
    else {
        // The guest's unused row, including its six unset performer slots.
        s->id=id;uint8_t *p=(uint8_t*)s;
        for(int i=0;i<15;i++)p[288+288*i]=1;
        for(int i=0;i<6;i++)memset(p+4328+i*28,255,24);
        p[4500]=1;p[4510]=1;
    }
    if(pjdv_unlock_enabled())for(int d=0;d<15;d++)((uint8_t*)s)[4+d*0x120+0x11d]=1;
    scoreBank.rows[scoreBank.count++]=s;scoreBank.byID[id]=s;
    return 0;
}
static int score_load(void){
    const char *root=getenv("DM_SAVE"),*ident=getenv("PJDV_SCORE_DOMAIN");
    if(!root || !ident || strlen(ident)!=64)return EINVAL;
    memcpy(scoreBank.identity,ident,65);
    char path[1400];if(snprintf(path,sizeof path,"%s/pjdv-scores.v1",root)>=(int)sizeof path)return ENAMETOOLONG;
    int fd=open(path,O_RDONLY|O_NOFOLLOW|O_NONBLOCK);
    if(fd<0)return errno==ENOENT?0:errno;
    struct stat st;int err=EINVAL;
    if(fstat(fd,&st) || !S_ISREG(st.st_mode) || st.st_size<SCORE_HEADER ||
       st.st_size>SCORE_HEADER+SCORE_LIMIT*PJDV_SONG_BYTES){close(fd);return err;}
    size_t n=st.st_size,got=0;uint8_t *data=malloc(n);
    if(!data){close(fd);return ENOMEM;}
    while(got<n){ssize_t r=read(fd,data+got,n-got);if(r<0&&errno==EINTR)continue;if(r<=0)break;got+=r;}
    close(fd);
    if(got==n && !memcmp(data,"PJSCR01",8) && !memcmp(data+16,ident,64) &&
       score_word(data+8)<=SCORE_LIMIT && n==SCORE_HEADER+score_word(data+8)*PJDV_SONG_BYTES &&
       score_word(data+12)==crc32(0,data+16,(uInt)n-16)){
        err=0;
        for(size_t j=SCORE_HEADER;j<n;j+=PJDV_SONG_BYTES)
            if((err=score_add((int32_t)score_word(data+j),data+j)))break;
    }
    free(data);return err;
}
static int score_freeze(void){
    if(!scoreBank.count)return 0;
    size_t n=SCORE_HEADER+scoreBank.count*PJDV_SONG_BYTES;
    uint8_t *buf=malloc(n);if(!buf)return ENOMEM;
    memcpy(buf,"PJSCR01",8);memcpy(buf+8,&scoreBank.count,4);memcpy(buf+16,scoreBank.identity,64);
    for(unsigned i=0;i<scoreBank.count;i++){
        M39Song *s=scoreBank.rows[i];
        if(s->id<=0 || s->id>SCORE_ID_MAX || scoreBank.byID[s->id]!=s){free(buf);return EINVAL;}
        memcpy(buf+SCORE_HEADER+i*PJDV_SONG_BYTES,s,PJDV_SONG_BYTES);
    }
    uint32_t crc=(uint32_t)crc32(0,buf+16,(uInt)n-16);memcpy(buf+12,&crc,4);
    free(scoreBank.frozen);scoreBank.frozen=buf;scoreBank.length=n;
    return 0;
}
static int score_stage(const char *dir){
    pthread_mutex_lock(&scoreMutex);
    int err=scoreBank.error;
    if(!err && scoreBank.frozen){
        char path[1400],tmp[1420];
        if(snprintf(path,sizeof path,"%s/pjdv-scores.v1",dir)>=(int)sizeof path)err=ENAMETOOLONG;
        else {
            snprintf(tmp,sizeof tmp,"%s.XXXXXX",path);
            int fd=mkstemp(tmp);
            if(fd<0)err=errno;
            else {
                if(pjdv_profile_write_all(fd,scoreBank.frozen,scoreBank.length)||fsync(fd))err=errno?errno:EIO;
                if(close(fd)&&!err)err=errno;
                if(!err && rename(tmp,path))err=errno;
                if(err)unlink(tmp);
                else LOG("PJDV song records staged=%u",score_word(scoreBank.frozen+8));
            }
        }
    }
    pthread_mutex_unlock(&scoreMutex);
    return err;
}
#ifndef PJDV_SCORE_UNIT_TEST
// This runs on the same game thread as map construction, before enumeration.
static void score_enumerated(module_t *m,uintptr_t *vector,const uint8_t *native){
    if(!native || vector[1]<vector[0] || vector[1]-vector[0]>8*24576 || ((vector[1]-vector[0])&7))return;
    uint8_t used[SCORE_ID_MAX+1]={0};
    unsigned freeRows=0,high=0,total=0;
    const uint8_t *defaults=NULL;
    for(unsigned j=0;j<300;j++){
        int id=(int32_t)score_word(native+j*PJDV_SONG_BYTES);
        if(id==-1){freeRows++;if(!defaults)defaults=native+j*PJDV_SONG_BYTES+4544;continue;}
        if(id<1 || id>SCORE_ID_MAX || used[id]){LOG("PJDV unexpected native score row %u id=%d",j,id);return;}
        used[id]=1;
    }
    pthread_mutex_lock(&scoreMutex);
    if(!scoreBank.ready){scoreBank.error=score_load();scoreBank.ready=1;LOG("PJDV song records restored=%u error=%d",scoreBank.count,scoreBank.error);}
    for(uintptr_t pos=vector[0];!scoreBank.error && pos<vector[1];pos+=8){
        const uint8_t *item=*(const uint8_t**)pos;
        if(!item)continue;
        int id=(int32_t)score_word(item);
        if(id<=0 || id>SCORE_ID_MAX)continue;
        total++;if(id>=1000)high++;
        if(used[id])continue;
        used[id]=1;
        if(scoreBank.byID[id])continue;
        // Copy only the standard controls defaults when creating a new row.
        if(id<1000 && freeRows){freeRows--;continue;}
        scoreBank.error=score_add(id,NULL);
        if(!scoreBank.error && defaults)memcpy((uint8_t*)scoreBank.byID[id]+4544,defaults,52);
    }
    int err=scoreBank.error;unsigned count=scoreBank.count;
    pthread_mutex_unlock(&scoreMutex);
    LOG("PJDV song records list=%u high=%u detached=%u error=%d",total,high,count,err);
    if(err)return;
    typedef void (*register_fn)(int,void*);
    register_fn reg=(register_fn)(m->base+0xc86f0);
    for(unsigned i=0;i<count;i++)reg(scoreBank.rows[i]->id,scoreBank.rows[i]);
}
uint64_t pjdv_score_gate(uint64_t *r,uint64_t site){
    module_t *m=NULL;
    for(int i=0;i<g_nmod;i++)if(!strcmp(g_mod[i].name,"main"))m=&g_mod[i];
    if(!m || (site!=0xc5c10 && site!=0xc637c && site!=0xc986c))die("invalid song record binding");
    typedef uint64_t (*call_fn)(uint64_t,uint64_t,uint64_t,uint64_t);
    int saving=site==0xc986c;
    call_fn forward=(call_fn)(m->base+(saving?0x1f48f0:0x4be740));
    int enabled=getenv("PJDV_SCORE_DOMAIN")!=NULL;
    if(saving && enabled && r[1]==PJDV_PROFILE_BYTES){
        pthread_mutex_lock(&scoreMutex);
        if(!scoreBank.error)scoreBank.error=score_freeze();
        pthread_mutex_unlock(&scoreMutex);
    }
    uint64_t result=forward(r[0],r[1],r[2],r[3]);
    if(!saving && enabled)score_enumerated(m,(uintptr_t*)r[0],(const uint8_t*)r[4]);
    return result;
}
#endif
