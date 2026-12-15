#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <os/lock.h>
#include <assert.h>

// Exercise the device patch's actual C1 allocator with a real Metal device.
// No guest runtime, assets or application data are required.
static id<MTLDevice> g_dev;
static unsigned registrations;
static void res_add(id<MTLBuffer> buffer) {
    assert(buffer && buffer.device == g_dev);
    registrations++;
}
static uint64_t pjdv_buffer_address(id<MTLBuffer> buffer) { return buffer.gpuAddress; }
#define MDIE(...) abort()
@interface NvShader : NSObject {
@public
    struct { uint8_t *c1; size_t c1_len; } rf;
    char key[24];
    id<MTLBuffer> c1buf;
    uint64_t c1_gpu;
    size_t c1off;
}
@end
@implementation NvShader @end
#include "Constants.inc"

int main(void) {
    @autoreleasepool {
        g_dev = MTLCreateSystemDefaultDevice();
        assert(g_dev);
        uint8_t seed[] = {1,2,3,4};
        NvShader *first = [NvShader new];
        first->rf.c1 = seed;
        first->rf.c1_len = sizeof seed;
        c1_store(first);
        seed[0] = 0; // The cache owns its key; input storage is disposable.
        assert(first->c1buf.length == C1_DECL_SIZE);
        assert(first->c1_gpu == first->c1buf.gpuAddress);
        assert(((uint8_t *)first->c1buf.contents)[0] == 1);
        for (size_t i = sizeof seed; i < C1_DECL_SIZE; ++i)
            assert(((uint8_t *)first->c1buf.contents)[i] == 0);

        dispatch_apply(2048, DISPATCH_APPLY_AUTO, ^(size_t i) {
            @autoreleasepool {
                uint8_t values[] = {1,2,3,4};
                NvShader *shader = [NvShader new];
                snprintf(shader->key, sizeof shader->key, "%016zx_b", i);
                shader->rf.c1 = values;
                shader->rf.c1_len = sizeof values;
                c1_store(shader);
                assert(shader->c1buf == first->c1buf && shader->c1_gpu == first->c1_gpu);
            }
        });
        assert(registrations == 1 && mobileConstantHits == 2048);
        NvShader *different = [NvShader new];
        different->rf.c1 = seed;
        different->rf.c1_len = sizeof seed;
        c1_store(different);
        NvShader *prefix = [NvShader new];
        prefix->rf.c1 = seed;
        prefix->rf.c1_len = sizeof seed - 1;
        c1_store(prefix);
        assert(different->c1buf != first->c1buf && prefix->c1buf != different->c1buf);
        assert(registrations == 3 && g_c1_alloc_bytes == 3 * C1_DECL_SIZE);
        puts("PASS concurrent reuse, private copy of key, distinct bytes/length, 64 KiB zero tail");
    }
}
