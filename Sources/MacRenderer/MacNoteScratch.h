#pragma once
#import <Metal/Metal.h>
#include <pthread.h>
#include <string.h>

// Only the replay pass reads these buffers. Its completion handler returns
// them. The color output has a separate lifetime on the presentation queue.
@interface PJMacNoteScratch : NSObject {
@public
    id<MTLBuffer> vertices;
    id<MTLTexture> depth, stencil;
    NSUInteger used;
    uint64_t generation;
}
@end
@implementation PJMacNoteScratch
@end

enum { PJMacNotePoolSize = 4, PJMacNoteVertexBytes = 64 * 1024 };
static pthread_mutex_t macNotePoolLock = PTHREAD_MUTEX_INITIALIZER;
static PJMacNoteScratch *macNoteIdle[PJMacNotePoolSize];
static unsigned macNoteIdleCount;
static uint64_t macNoteGeneration = 1;

static PJMacNoteScratch *macNoteTake(void) {
    pthread_mutex_lock(&macNotePoolLock);
    PJMacNoteScratch *s = nil;
    uint64_t generation = macNoteGeneration;
    if (macNoteIdleCount) {
        s = macNoteIdle[--macNoteIdleCount];
        macNoteIdle[macNoteIdleCount] = nil;
    }
    pthread_mutex_unlock(&macNotePoolLock);
    if (!s) s = [PJMacNoteScratch new];
    if (!s) return nil;
    s->used = 0;
    s->generation = generation;
    return s;
}

static void macNoteReturn(PJMacNoteScratch *s) {
    if (!s) return;
    pthread_mutex_lock(&macNotePoolLock);
    if (s->generation == macNoteGeneration && macNoteIdleCount < PJMacNotePoolSize)
        macNoteIdle[macNoteIdleCount++] = s;
    pthread_mutex_unlock(&macNotePoolLock);
}

static void macNoteClear(void) {
    pthread_mutex_lock(&macNotePoolLock);
    ++macNoteGeneration;
    while (macNoteIdleCount) macNoteIdle[--macNoteIdleCount] = nil;
    pthread_mutex_unlock(&macNotePoolLock);
}

// Each draw gets its own range. Large or unusually busy passes keep the
// existing dedicated allocation path, under the same 2 MiB per-pass limit.
static id<MTLBuffer> macNoteVertices(PJMacNoteScratch *s,id<MTLDevice> dev,
                                    const void *src,NSUInteger size,NSUInteger *offset) {
    if (!offset) return nil;
    *offset = 0;
    if (!src || !size || !dev) return nil;
    if (s && size <= PJMacNoteVertexBytes - s->used) {
        if (!s->vertices || s->vertices.device != dev) {
            s->vertices = [dev newBufferWithLength:PJMacNoteVertexBytes options:MTLResourceStorageModeShared];
        }
        if (s->vertices) {
            *offset = s->used;
            memcpy((uint8_t *)s->vertices.contents + s->used, src, size);
            s->used += (size + 255) & ~(NSUInteger)255;
            return s->vertices;
        }
    }
    return [dev newBufferWithBytes:src length:size options:MTLResourceStorageModeShared];
}

static id<MTLTexture> macNoteAttachment(id<MTLDevice> dev,id<MTLTexture> src,id<MTLTexture> cached) {
    if (!dev || !src || src.textureType != MTLTextureType2D || src.sampleCount != 1) return nil;
    if (cached && cached.device == dev && cached.width == src.width &&
        cached.height == src.height && cached.pixelFormat == src.pixelFormat) return cached;
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:src.pixelFormat
        width:src.width height:src.height mipmapped:NO];
    d.storageMode = MTLStorageModePrivate;
    d.usage = MTLTextureUsageRenderTarget;
    return [dev newTextureWithDescriptor:d];
}
