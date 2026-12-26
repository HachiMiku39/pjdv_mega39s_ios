// clang -I <dm/host> -fsanitize=address,undefined roundtrip.c -lz -o check
// Pass an empty parent temp directory. Never use an installed game directory.
#include <stdio.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>
#include <stdlib.h>
#include <pthread.h>
#include <errno.h>
#include <assert.h>
#include <string.h>
#include "pjdv_profile.h"
#define LOG(...) ((void)0)
#define PJDV_SCORE_UNIT_TEST
static int pjdv_unlock_enabled(void){return 0;}
static int fail_write;
static int pjdv_profile_write_all(int fd,const uint8_t *p,size_t n){
    if(fail_write){errno=ENOSPC;return -1;}
    while(n){ssize_t size=write(fd,p,n);if(size<=0)return -1;p+=size;n-=size;}
    return 0;
}
#include "pjdv_scores.inc"
static void reset(void){
    for(unsigned j=0;j<scoreBank.count;j++)free(scoreBank.rows[j]);
    free(scoreBank.frozen);memset(&scoreBank,0,sizeof scoreBank);
}
int main(int argc,char **argv){
    assert(argc==2 && !chdir(argv[1]));
    char dir[]="roundtrip.XXXXXX";assert(mkdtemp(dir)&&!chdir(dir));
    char id[65];memset(id,'a',64);id[64]=0;
    setenv("PJDV_SCORE_DOMAIN",id,1);setenv("DM_SAVE",".",1);
    assert(!score_load());
    for(int i=1000;i<1410;i++)assert(!score_add(i,NULL));
    assert(score_add(1000,NULL) && score_add(24576,NULL) && !score_add(24575,NULL));
    assert(!score_add(999,NULL));
    for(unsigned j=0;j<scoreBank.count;j++){
        uint32_t value=100000+j;
        memcpy((uint8_t*)scoreBank.rows[j]+1132,&value,4);
    }
    assert(!score_freeze() && !score_stage("."));
    memset((uint8_t*)scoreBank.byID[1384]+1132,0,4);
    fail_write=1;
    assert(!score_freeze() && score_stage(".")==ENOSPC);
    fail_write=0;reset();
    id[0]='b';setenv("PJDV_SCORE_DOMAIN",id,1);assert(score_load()==EINVAL && !scoreBank.count);
    id[0]='a';setenv("PJDV_SCORE_DOMAIN",id,1);
    assert(!score_load() && scoreBank.count==412);
    for(unsigned j=0;j<scoreBank.count;j++){
        assert(score_word((uint8_t*)scoreBank.rows[j]+1132)==100000+j);
    }
    assert(score_word((uint8_t*)scoreBank.byID[1384]+1132)==100384);
    reset();int fd=open("pjdv-scores.v1",O_RDWR);assert(fd>=0);
    assert(pwrite(fd,"!",1,99)==1 && score_load()==EINVAL);
    assert(!ftruncate(fd,79) && score_load()==EINVAL);
    close(fd);reset();
    puts("PASS 412 records, high and low ids, duplicates, restart, changed domain, ENOSPC, CRC and truncation");
}
