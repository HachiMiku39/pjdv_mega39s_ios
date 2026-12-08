#include "pjdv_bench_catalog.h"
#include <assert.h>
static void row(BenchCatalog *c,const char *s){char b[1024];assert(strlen(s)<sizeof b);strcpy(b,s);bench_parse_line(c,b);}
static void standard(BenchCatalog *c){
 row(c,"pv_266.difficulty.attribute.original=1");row(c,"pv_266.difficulty.attribute.slide=1");
 row(c,"pv_266.difficulty.extreme.length=1");row(c,"pv_266.difficulty.extreme.0.edition=0");
 row(c,"pv_266.difficulty.extreme.0.script_file_name=rom/script/pv_266_extreme.dsc");
 row(c,"pv_266.difficulty.normal.length=1");row(c,"pv_266.difficulty.normal.0.edition=0");
 row(c,"pv_266.difficulty.normal.0.script_file_name=rom/script/pv_266_normal.dsc");
}
int main(int argc,char **argv){
 const char *path;BenchCatalog c={0};assert(bench_pick_chart(&c,&path)==-1 && !path);
 standard(&c);assert(bench_pick_chart(&c,&path)==3 && !strcmp(path,"rom/script/pv_266_extreme.dsc"));
 row(&c,"pv_266.difficulty.extreme.length=2");
 row(&c,"pv_266.difficulty.extreme.1.edition=1");row(&c,"pv_266.difficulty.extreme.1.script_file_name=rom/script/pv_266_extreme_1.dsc");
 assert(bench_pick_chart(&c,&path)==4 && !strcmp(path,"rom/script/pv_266_extreme_1.dsc"));
 row(&c,"pv_266.difficulty.extreme.1.display_setting=NOT_DISP");assert(bench_pick_chart(&c,&path)==3);
 row(&c,"pv_266.difficulty.extreme.0.display_setting=NOT_DISP");assert(bench_pick_chart(&c,&path)==1);
 row(&c,"pv_266.difficulty.extreme.0.script_file_name=rom/script/different.dsc");assert(bench_pick_chart(&c,&path)==-2);
 c=(BenchCatalog){0};standard(&c);row(&c,"pv_266.difficulty.extreme.0.script_file_name=rom/script/../../unknown.dsc");assert(bench_pick_chart(&c,&path)==-2);
 c=(BenchCatalog){0};standard(&c);row(&c,"pv_266.difficulty.other.length=1");assert(bench_pick_chart(&c,&path)==-2);
 c=(BenchCatalog){0};standard(&c);row(&c,"pv_266.difficulty.extreme.length=2123");assert(bench_pick_chart(&c,&path)==-2);
 c=(BenchCatalog){0};standard(&c);row(&c,"pv_1266.difficulty.extreme.length=3");assert(bench_pick_chart(&c,&path)==3);
 // Reject the same ambiguous chart set regardless of enumeration order.
 for (int exIndex=0;exIndex<3;exIndex++){
  c=(BenchCatalog){0};c.count[3]=3;
  for(int i=0;i<3;i++){
   BenchEntry *entry=&c.entry[3][i];entry->hasEdition=true;entry->edition=(i==exIndex);
   snprintf(entry->script,sizeof entry->script,"rom/script/sample_%d.dsc",i);
  }
  assert(bench_pick_chart(&c,&path)==-2);
 }
 if(argc==2){
  FILE *f=fopen(argv[1],"r");assert(f);char *line=NULL;size_t cap=0;c=(BenchCatalog){0};
  while(getline(&line,&cap,f)>=0){line[strcspn(line,"\r\n")]=0;bench_parse_line(&c,line);}
  free(line);fclose(f);assert(bench_pick_chart(&c,&path)==3);assert(!strcmp(path,"rom/script/pv_266_extreme.dsc"));
 }
 puts("PASS missing/exact PV, base, EX edition, hidden charts, conflicting packages, traversal, unknown tier, count bounds, real catalog");
}
