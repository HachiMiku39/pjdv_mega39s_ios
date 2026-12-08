// End-to-end checks through the guest filesystem using generated ADP records.
#include "hle_fs.c"
#include <sys/resource.h>
struct dm_flags g_flag;
uint64_t g_t0_ns;
uint64_t now_ns(void) { return clock_gettime_nsec_np(CLOCK_MONOTONIC); }
void dm_prof_add(int id, uint64_t ns, uint64_t b) {
    (void)id;
    (void)ns;
    (void)b;
}
void dm_guest_write_prepare(void *a, size_t n) {
    (void)a;
    (void)n;
}
static const char *dlc;
int pjdv_dlc_path(int i, char *path, size_t size) {
    if (!dlc || i != 15)
        return 0;
    return strlcpy(path, dlc, size) < size;
}

module_t g_mod[MAX_MOD];
int g_nmod;
static void check(int ok, const char *which) {
    if (!ok) {
        fprintf(stderr, "FAILED: %s\n", which);
        exit(3);
    }
}
static uint8_t *read_native(const char *path, size_t *len) {
    FILE *f = fopen(path, "rb");
    check(f != NULL, "expected fixture");
    fseek(f, 0, SEEK_END);
    *len = ftell(f);
    rewind(f);
    uint8_t *out = calloc(*len + 1, 1);
    check(fread(out, 1, *len, f) == *len, "native contents");
    fclose(f);
    return out;
}
static uint64_t u64(const uint8_t *p) {
    uint64_t v;
    memcpy(&v, p, 8);
    return v;
}
static uint32_t u32(const uint8_t *p) {
    uint32_t v;
    memcpy(&v, p, 4);
    return v;
}
static void check_slice(uint64_t h, size_t off, size_t count, const uint8_t *expect, size_t len) {
    uint8_t *out = malloc(count + 2);
    memset(out, 0xcd, count + 2);
    size_t n = SIZE_MAX;
    size_t want = off >= len ? 0 : count < len - off ? count : len - off;
    check(h_fs_ReadFile(&n, h, off, out + 1, count) == RES_OK, "range read result");
    check(want == n && (!n || !memcmp(expect + off, out + 1, n)), "range contents");
    check(out[0] == 0xcd && out[count + 1] == 0xcd && (n == count || out[1 + n] == 0xcd),
          "write extent");
    free(out);
}
typedef struct {
    uint64_t handle;
    const uint8_t *expected;
    size_t length;
    uint32_t seed;
} reader;
static void *read_series(void *arg) {
    reader *r = arg;
    for (int i = 0; i < 400; i++) {
        r->seed = r->seed * 1664525u + 1013904223u;
        size_t offset = r->seed % (r->length + 32);
        r->seed = r->seed * 1664525u + 1013904223u;
        size_t n = r->seed % 4097;
        check_slice(r->handle, offset, n, r->expected, r->length);
    }
    return NULL;
}
static size_t directory_size(const char *guest) {
    char dir[1024];
    strlcpy(dir, guest, sizeof dir);
    char *end = strrchr(dir, '/');
    check(end != NULL, "directory");
    *end = 0;
    const char *name = strrchr(guest, '/') + 1;
    uint64_t h;
    int64_t n;
    DirectoryEntry entry;
    check(h_fs_OpenDirectory(&h, dir, DIRMODE_FILE) == RES_OK, "directory open");
    while (h_fs_ReadDirectory(&n, &entry, h, 1) == RES_OK && n == 1)
        if (!strcmp(entry.name, name)) {
            h_fs_CloseDirectory(h);
            return entry.size;
        }
    h_fs_CloseDirectory(h);
    check(0, "directory enumeration");
    return 0;
}
static void phase(const char *root, const char *path, const uint8_t *physical, size_t size,
                  int prop) {
    setenv("DM_ROMFS", root, 1);
    check(h_fs_MountRom("rom", NULL, 0) == RES_OK, "mount");
    if (!strncmp(path, "aoc:/", 5)) {
        dlc = root;
        check(h_fs_MountDlc("aoc", 15, NULL, 0) == RES_OK, "DLC mount");
    }
    size_t len = size + (prop > 0 ? 32 : 0);
    size_t listed = directory_size(path);
    if (listed != len)
        fprintf(stderr, "expected %zu, directory %zu\n", len, listed);
    check(listed == len, "directory logical length before opening");
    uint64_t h1, h2;
    int64_t reported;
    check(h_fs_OpenFile(&h1, path, MODE_READ) == RES_OK &&
              h_fs_OpenFile(&h2, path, MODE_READ) == RES_OK && h1 != h2,
          "open independent handles");
    check(!h_fs_GetFileSize(&reported, h1), "fstat");
    if (reported != (int64_t)listed)
        fprintf(stderr, "fd %llu, directory %zu, GetFileSize %lld\n", h1, listed, reported);
    check(reported == len, "logical size 1");
    check(!h_fs_GetFileSize(&reported, h2) && reported == len, "logical size 2");
    uint8_t *buf = malloc(len + 1);
    size_t n = 0;
    check(!h_fs_ReadFile(&n, h1, 0, buf, len + 1) && n == len, "whole logical file");
    size_t insert = 0;
    if (prop > 0) {
        check(u64(buf) == u64(physical) + 1 && u64(buf + 8) == u64(physical + 8) + 32 &&
                  u64(buf + 16) == u64(physical + 16),
              "ADP header");
        for (insert = 24; insert < len; insert += 32)
            if (u32(buf + insert + 20) == (unsigned)prop)
                break;
        check(insert < len && !memcmp(buf + 24, physical + 24, insert - 24) &&
                  !memcmp(buf + insert + 32, physical + insert, size - insert),
              "all original records preserved in order");
        check(!memcmp(buf + insert, physical + 24, 20) && u32(buf + insert + 24) == 0x3f800000 &&
                  u32(buf + insert + 28) == 0,
              "new scale prop/value");
    } else if (prop < 0) {
        size_t field = 24;
        for (; field < size; field += 32)
            if (u32(physical + field + 20) == (unsigned)-prop)
                break;
        check(field + 32 <= size, "expected existing scale property");
        insert = field + 24;
        check(!memcmp(buf, physical, insert) && u32(buf + insert) == 0x3f800000 &&
                  !memcmp(buf + insert + 4, physical + insert + 4, len - insert - 4),
              "only authored time-zero retail scale field changed");
    } else {
        check(!memcmp(buf, physical, size), "unmodified fallback");
    }
    size_t boundaries[] = {0,      1,           8,           23,      24,  25,
                           insert, insert + 31, insert + 32, len - 1, len, len + 1};
    for (unsigned i = 0; i < sizeof boundaries / sizeof *boundaries; i++)
        for (size_t j = 0; j < 68; j += 3)
            check_slice(h2, boundaries[i], j, buf, len);
    check_slice(h1, INT64_MAX, 8, buf, len);
    uint8_t byte;
    size_t ignored;
    check(h_fs_ReadFile(&ignored, h1, -1, &byte, 1) != RES_OK, "negative offset must fail");
    reader requests[4] = {
        {h1, buf, len, 13}, {h2, buf, len, 19}, {h1, buf, len, 31}, {h2, buf, len, 41}};
    pthread_t workers[4];
    for (int i = 0; i < 4; i++)
        check(!pthread_create(&workers[i], NULL, read_series, &requests[i]), "reader thread");
    for (int i = 0; i < 4; i++)
        pthread_join(workers[i], NULL);
    h_fs_CloseFile(h1);
    check_slice(h2, 0, len, buf, len);
    // Session teardown must close the remaining handle and discard any prior interpretation.
    pjdv_fs_session_end();
    free(buf);
}
int main(int argc, char **argv) {
    check(argc == 7, "args root, virtual path, underlying fixture, prop, height, mode");
    size_t n;
    uint8_t *orig = read_native(argv[3], &n);
    setenv("PJDV_INTERNAL_HEIGHT", argv[5], 1);
    setenv("DM_OPMODE", argv[6], 1);
    if (getenv("QA_RESERVE_FDS")) {
        struct rlimit fd_limit;
        if (getrlimit(RLIMIT_NOFILE, &fd_limit) < 0 || fd_limit.rlim_max < 4200)
            return 77;
        if (fd_limit.rlim_cur < 4200) {
            fd_limit.rlim_cur = 4200;
            if (setrlimit(RLIMIT_NOFILE, &fd_limit) < 0)
                return 77;
        }
        for (int i = 0; i < 4110; i++)
            check(open("/dev/null", O_RDONLY) >= 0, "reserve fd");
    }
    phase(argv[1], argv[2], orig, n, atoi(argv[4]));
    setenv("PJDV_INTERNAL_HEIGHT", "0", 1);
    phase(argv[1], argv[2], orig, n, 0);
    free(orig);
    puts("PASS");
    return 0;
}
