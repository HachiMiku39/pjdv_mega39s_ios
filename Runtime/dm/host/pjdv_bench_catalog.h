// Only parse Ghost Rule's arcade chart declarations from databases the game actually opened.
#ifndef PJDV_BENCH_CATALOG_H
#define PJDV_BENCH_CATALOG_H
#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
enum { PJ_DIFFS = 4, PJ_EDITIONS = 3, PJ_PATH = 240 };
typedef struct { int edition; bool hasEdition, hidden; char script[PJ_PATH]; } BenchEntry;
typedef struct { int count[PJ_DIFFS]; BenchEntry entry[PJ_DIFFS][PJ_EDITIONS]; bool bad; } BenchCatalog;
static bool bench_integer(const char *s, int limit, int *out) {
    if (!s || *s < '0' || *s > '9') return false;
    char *end; long n = strtol(s, &end, 10);
    if (*end || n<0 || n>limit) return false;
    *out=(int)n; return true;
}
static bool bench_safe_script(const char *s) {
    size_t n=strlen(s);
    return n>15 && n<PJ_PATH && !strncmp(s,"rom/script/",11) && !strcmp(s+n-4,".dsc") &&
           !strstr(s,"..") && !strchr(s,':') && !strchr(s,'\\') && !strstr(s,"//");
}
static void bench_parse_line(BenchCatalog *c,char *line) {
    const char prefix[]="pv_266.difficulty.";
    if (strncmp(line,prefix,sizeof(prefix)-1)) return;
    char *field=line+sizeof(prefix)-1,*value=strchr(field,'=');
    if (!value) { c->bad=true;return; } *value++=0;
    static const char *const names[]={"easy","normal","hard","extreme"};
    char *key=strchr(field,'.');
    if (!key) { c->bad=true;return; } *key++=0;
    if(!strcmp(field,"attribute"))return; // song-wide chart metadata, e.g. original/slide
    int d=0;while(d<PJ_DIFFS && strcmp(names[d],field))d++;
    if(d==PJ_DIFFS){if(strcmp(field,"encore") || (strcmp(key,"length")==0 && strcmp(value,"0")))c->bad=true;return;}
    if(!strcmp(key,"length")) { if(!bench_integer(value,PJ_EDITIONS,&c->count[d]))c->bad=true;return; }
    char *attribute=strchr(key,'.'); if(!attribute)return; *attribute++=0;
    int index; if(!bench_integer(key,PJ_EDITIONS-1,&index)){c->bad=true;return;}
    BenchEntry *e=&c->entry[d][index];
    if(!strcmp(attribute,"edition")){e->hasEdition=bench_integer(value,2,&e->edition);if(!e->hasEdition)c->bad=true;}
    if(!strcmp(attribute,"display_setting")) {
        if(!strcmp(value,"DISP"))e->hidden=false;else if(!strcmp(value,"NOT_DISP"))e->hidden=true;else c->bad=true;
    }
    if(!strcmp(attribute,"script_file_name")){
        if(!bench_safe_script(value) || (e->script[0] && strcmp(e->script,value))){c->bad=true;return;}
        memcpy(e->script,value,strlen(value)+1);
    }
}
// The archive encodes EX EXTREME as difficulty.extreme, edition 1.
static int bench_pick_chart(const BenchCatalog *c, const char **script) {
    unsigned seen = 0;
    int best=-1;*script=NULL;
    if(c->bad)return -2;
    for(int d=0;d<PJ_DIFFS;d++)for(int i=0;i<c->count[d];i++){
        const BenchEntry *e=&c->entry[d][i];if(e->hidden)continue;
        if(!e->hasEdition || !e->script[0] || e->edition>1 || (d!=3 && e->edition!=0))return -2;
        int rank=d+e->edition;
        if(seen & (1u << rank))return -2;
        seen |= 1u << rank;
        if(rank>best){best=rank;*script=e->script;}
    }
    return best;
}
#endif
