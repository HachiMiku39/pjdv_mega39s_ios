#include "MacRenderIO.h"
#include <assert.h>
#include <limits.h>
#include <pthread.h>

static FILE *fixture(const char *text, size_t count) {
    FILE *f = tmpfile();
    assert(f && fwrite(text, 1, count, f) == count);
    rewind(f);
    return f;
}

static void requests(void) {
    const char *bad[] = {"", " ", "-1", "0", "0x12", "18446744073709551616",
        "1 2", "3.0", "3e4", "99\n42", "0012345678901234567890123456789012345678901234567890123456789012345"};
    unsigned long long token = 17;
    for (size_t i = 0; i < sizeof bad / sizeof *bad; ++i) {
        FILE *f = fixture(bad[i], strlen(bad[i]));
        assert(!macReadToken(f, &token) && token == 17);
        fclose(f);
    }
    FILE *f = fixture("2\0bad", 5);
    assert(!macReadToken(f, &token) && token == 17);
    fclose(f);
    const char *max = "  18446744073709551615\r\n";
    f = fixture(max, strlen(max));
    assert(macReadToken(f, &token) && token == ULLONG_MAX);
    fclose(f);

    f = tmpfile();
    assert(f);
    fputs("invalid\n-7\n123junk\n10000000000000000\n"
          "0123456789abcdef\t", f);
    for (int i = 0; i < 500; ++i) fputc('a', f);
    fputs("\t45\nFFFFFFFFFFFFFFFF\n0", f);
    rewind(f);
    uint64_t tag = 0;
    assert(macReadXVTag(f, &tag) && tag == 0x0123456789abcdefull);
    assert(macReadXVTag(f, &tag) && tag == UINT64_MAX);
    assert(macReadXVTag(f, &tag) && tag == 0);
    assert(!macReadXVTag(f, &tag));
    fclose(f);
}

static void coordinates(void) {
    int w = 0, h = 0;
    assert(macShotSize("1920x1080", &w, &h) && w == 1920 && h == 1080);
    assert(macShotSize("8192x4320", &w, &h));
    const char *bad[] = {NULL,"","-1x20","0x1080","1x","1x0","4x-3","100x200x","1e4x1",
        "1920X1080","16777216x2","18446744073709551617x1","16384x16384"," 2x2"};
    for (size_t i = 0; i < sizeof bad / sizeof *bad; ++i)
        assert(!macShotSize(bad[i], &w, &h) && w == 8192 && h == 4320);

    float v[8];
    assert(macNormalized("0,.5,1,0,1.0,0.9,0.8,1e-2", v, 8, 0));
    assert(!macNormalized("0,1,1,1junk", v, 4, 0));
    assert(!macNormalized("0,0,1", v, 4, 0));
    const char *badRegion[] = {NULL, "0,0,1,1", "-.1,0,1,1:a", "1,0,0,1:a", "0,0,0,1:a",
        "0,.6,1,.4:a", "0,0,1,1.1:a", "0,nan,1,1:a","0,0,inf,1:a","0,0,1,1e999:a",
        "0,0,1,1,0:a","0,0,1,1junk:a"};
    for (size_t i = 0; i < sizeof badRegion / sizeof *badRegion; ++i)
        assert(!macReadRegion(badRegion[i], v));
    PJMacRegion r;
    assert(macReadRegion("0,.25,.5,1:file", v));
    assert(macRegionPixels(v, 1920, 1080, &r) && r.x == 0 && r.y == 270 &&
           r.width == 960 && r.height == 810 && r.bytes == 960u*810*4);
    assert(!macRegionPixels(v, SIZE_MAX, 0, &r));
    assert(macReadRegion("0,0,.00001,1:file", v) && !macRegionPixels(v, 1920, 1080, &r));
    assert(macReadRegion("0,0,1,1:file", v) && !macRegionPixels(v, 16384, 16384, &r));
    v[0] = NAN;
    assert(!macRegionPixels(v, 1920, 1080, &r));
    double at = 0, dur = 0;
    assert(macLinkStall("1.5,2.0", &at, &dur) && at == 1.5 && dur == 2.0);
    assert(!macLinkStall("1,-1", &at, &dur));
    assert(!macLinkStall("1,2x", &at, &dur));
    assert(!macLinkStall("nan,1", &at, &dur));
    assert(!macLinkStall("1,inf", &at, &dur));
    assert(!macLinkStall("1e308,1e308", &at, &dur));
    assert(at == 1.5 && dur == 2.0);
}

enum { writers = 4, iterations = 1000 };
typedef struct { FILE *f; int thread; } Task;
static void *writer(void *arg) {
    const Task *task = arg;
    for (int i = 0; i < iterations; i++) {
        assert(macWriteRecord(task->f, "[%d] %04d %s\n", task->thread, i, "镜头切换"));
    }
    return NULL;
}
static void records(void) {
    FILE *f = tmpfile();
    assert(f);
    char *data = malloc(65538);
    assert(data);
    memset(data, 'x', 65537);
    data[65537] = 0;
    assert(!macWriteRecord(f, "%s", data) && ftell(f) == 0);
    for (int n = 65536; n >= 1023; n = n > 1024 ? 1024 : n-1) {
        data[n] = 0;
        long start = ftell(f);
        assert(macWriteRecord(f, "%s", data) && ftell(f) == start+n);
    }
    free(data);
    fclose(f);
    f = tmpfile();
    assert(f);
    pthread_t threads[writers];
    Task tasks[writers];
    int next[writers] = {0};
    for (int i = 0; i < writers; ++i) {
        tasks[i] = (Task){f, i};
        assert(!pthread_create(threads+i, NULL, writer, tasks+i));
    }
    for (int i = 0; i < writers; ++i) assert(!pthread_join(threads[i], NULL));
    rewind(f);
    char line[128], expected[128];
    while (fgets(line, sizeof line, f)) {
        int id = line[1]-'0';
        assert(id >= 0 && id < writers);
        int size = snprintf(expected, sizeof expected, "[%d] %04d 镜头切换\n", id, next[id]++);
        assert(size > 0 && (size_t)size < sizeof expected && !strcmp(line, expected));
    }
    for (int i = 0; i < writers; i++) assert(next[i] == iterations);
    fclose(f);
}
int main(void) {
    requests();
    coordinates();
    records();
    puts("PASS renderer I/O: strict tokens, TSV, bounded dimensions, readback, finite controls, 4000 concurrent records");
}
