#ifndef PJDV_BENCH_FD_H
#define PJDV_BENCH_FD_H
#include <stdatomic.h>
#include <stdint.h>
#include <stdbool.h>
enum { PJ_BENCH_FD_LIMIT=4096 };
static _Atomic uint64_t benchFileGeneration[PJ_BENCH_FD_LIMIT], benchNextGeneration=1;
// A catalog token and its logical size refer to one open file description.
static _Atomic uint64_t benchCatalogGeneration[PJ_BENCH_FD_LIMIT], benchCatalogSize[PJ_BENCH_FD_LIMIT];
static inline void bench_catalog_opened(uint64_t fd, uint64_t size) {
    if(fd>=PJ_BENCH_FD_LIMIT)return;
    atomic_store_explicit(&benchCatalogSize[fd],size,memory_order_relaxed);
    atomic_store_explicit(&benchCatalogGeneration[fd],atomic_fetch_add_explicit(&benchNextGeneration,1,memory_order_relaxed),memory_order_release);
}
static inline bool bench_catalog_consumed(uint64_t fd,uint64_t token) {
    return fd<PJ_BENCH_FD_LIMIT && atomic_compare_exchange_strong(&benchCatalogGeneration[fd],&token,0);
}
static inline uint64_t bench_catalog_generation(uint64_t fd) {
    return fd<PJ_BENCH_FD_LIMIT?atomic_load_explicit(&benchCatalogGeneration[fd],memory_order_acquire):0;
}
static inline void bench_file_opened(uint64_t fd,bool isProfile) {
    if(fd>=PJ_BENCH_FD_LIMIT)return;
    uint64_t generation=isProfile?atomic_fetch_add_explicit(&benchNextGeneration,1,memory_order_relaxed):0;
    atomic_store_explicit(&benchFileGeneration[fd],generation,memory_order_release);
}
static inline void bench_file_closing(uint64_t fd) {
    if(fd>=PJ_BENCH_FD_LIMIT)return;
    atomic_store_explicit(&benchFileGeneration[fd],0,memory_order_release);
    atomic_store_explicit(&benchCatalogGeneration[fd],0,memory_order_release);
}
static inline uint64_t bench_file_generation(uint64_t fd) {
    return fd<PJ_BENCH_FD_LIMIT?atomic_load_explicit(&benchFileGeneration[fd],memory_order_acquire):0;
}
#endif
