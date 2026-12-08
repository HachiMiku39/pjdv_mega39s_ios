#ifndef PJDV_BENCHMARK_H
#define PJDV_BENCHMARK_H
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
enum PJDVBenchPhase {
    PJ_BENCH_IDLE, PJ_BENCH_PREPARING, PJ_BENCH_NAVIGATING, PJ_BENCH_CHART_LOADING,
    PJ_BENCH_PLAYING, PJ_BENCH_RESULT, PJ_BENCH_CANCELLED, PJ_BENCH_FAILED
};
enum PJDVBenchError {
    PJ_BENCH_OK, PJ_BENCH_UNSUPPORTED_BUILD, PJ_BENCH_SAVE_ISOLATION, PJ_BENCH_PROFILE,
    PJ_BENCH_CHART_MISSING, PJ_BENCH_CATALOG, PJ_BENCH_WRONG_SELECTION,
    PJ_BENCH_NAVIGATION_TIMEOUT, PJ_BENCH_RESULT_UNCONFIRMED
};
int pjdv_bench_begin(const char *isolatedSave, const char *autoPlayRoot);
int pjdv_bench_phase(void);
int pjdv_bench_chart(void);
int pjdv_bench_error(void);
void pjdv_bench_cancel(void);
void pjdv_bench_reset(void);
int pjdv_bench_request_exit(void);
/* Internal hooks, on the guest's normal FS, HID and task paths. */
int pjdv_bench_active(void);
int pjdv_bench_owns_session(void);
void pjdv_bench_clear_host_input(void);
void pjdv_bench_bind_save(const char *save);
void pjdv_bench_open(const char *path, int fd, int64_t bytes);
bool pjdv_bench_is_catalog(const char *path);
void pjdv_bench_catalog_read(int fd,uint64_t size,const void *buffer,size_t bytes,int64_t offset,
                             uint64_t token,bool (*accept)(uint64_t,uint64_t));
void pjdv_bench_profile_read(const char *path, void *buffer, size_t bytes, int64_t offset);
uint64_t pjdv_bench_pad(uint64_t frame);
#endif
