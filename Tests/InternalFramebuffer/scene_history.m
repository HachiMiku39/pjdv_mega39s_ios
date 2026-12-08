// Compile with clang -fobjc-arc -framework Foundation -framework Metal and
// the runtime gfx/nvn and gfx/nvn/include directories on the include path.
// The in-memory texture/blit fixture exercises the production history hook
// without a GPU. It deliberately stores every byte to catch truncated copies.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <stdatomic.h>
#include <assert.h>
#include "nvn_obj.h"
#include "pjdv_scene_history.h"

@interface HistoryTexture : NSObject
@property NSUInteger width, height;
@property MTLPixelFormat pixelFormat;
@property MTLTextureUsage usage;
@property(copy) NSString *label;
@property(strong) NSMutableData *pixels;
@end
@implementation HistoryTexture @end

static id<MTLTexture> texture(NSUInteger width, NSUInteger height) {
    HistoryTexture *t = [HistoryTexture new];
    t.width = width; t.height = height; t.pixelFormat = MTLPixelFormatRGBA8Unorm;
    t.usage = MTLTextureUsageShaderRead;
    t.pixels = [NSMutableData dataWithLength:width * height * 4];
    return (id<MTLTexture>)t;
}
static bool failAllocation, failEncoder;
@interface HistoryDevice : NSObject
- (id<MTLTexture>)newTextureWithDescriptor:(MTLTextureDescriptor *)d;
@end
@implementation HistoryDevice
- (id<MTLTexture>)newTextureWithDescriptor:(MTLTextureDescriptor *)d {
    return failAllocation ? nil : texture(d.width, d.height);
}
@end
static HistoryDevice *g_dev;
static int g_pjdv_internal_height = 1080;
static _Atomic uint64_t g_cur_frame = 1;
static PJDVSceneHistory g_pjdv_scene_history;
static NSString *const PJDVNativeFramebuffer = @"pinned";
static NSMutableDictionary<NSNumber *, id<MTLTexture>> *registry;
static bool pjdv_is_promoted(const tex_t *t, id<MTLTexture> s) { return s.width > t->d.width && s.height > t->d.height; }
static MTLTextureDescriptor *tex_desc(const tex_t *t, int _) {
    return [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
        width:t->d.width height:t->d.height mipmapped:NO];
}
#define BENC id
static BENC blit(void) { return failEncoder ? nil : g_dev; }
static void res_add(id r) {}
static void serial_put(uint64_t serial, id<MTLTexture> t) { registry[@(serial)]=t; }
static void enc_b_copy_texture(id encoder, id<MTLTexture> src, NSUInteger ss, NSUInteger sl, MTLOrigin so,
                               MTLSize size, id<MTLTexture> dst, NSUInteger ds, NSUInteger dl, MTLOrigin to) {
    assert(encoder && !ss && !sl && !ds && !dl && !so.x && !so.y && !so.z && !to.x && !to.y && !to.z);
    assert(size.width == src.width && size.width == dst.width && size.height == src.height && size.height == dst.height && size.depth == 1);
    HistoryTexture *from=(id)src,*target=(id)dst;
    memcpy(target.pixels.mutableBytes, from.pixels.bytes, target.pixels.length);
}
#define MLOG(...) ((void)0)
#include "pjdv_scene_history_copy.inc"

static tex_t guest(uint64_t serial) {
    tex_t t={.serial=serial};
    t.d.width=1280; t.d.height=720; t.d.levels=1;
    t.d.target=NVN_TEXTURE_TARGET_2D; t.d.format=NVN_FORMAT_RGBA8;
    return t;
}
static bool whole(const tex_t *src, const tex_t *dst) {
    NVNcopyRegion full = {.width=1280, .height=720, .depth=1};
    p_copy_t2t c = {.src=src, .dst=dst, .sr=full, .dr=full};
    return pjdv_copy_scene_history(&c,registry[@(src->serial)],registry[@(dst->serial)]);
}
static void pattern(HistoryTexture *t, uint32_t seed) {
    uint32_t *p=t.pixels.mutableBytes;
    for (NSUInteger i=0; i<t.width*t.height; i++) p[i]=(uint32_t)i * 2654435761u + seed;
}
int main(void) { @autoreleasepool {
    g_dev=[HistoryDevice new]; registry=[NSMutableDictionary dictionary];
    tex_t a=guest(19), b=guest(75), c=guest(461), unknown=guest(1200);
    registry[@19]=texture(1920,1080); registry[@75]=texture(1280,720); registry[@461]=texture(1280,720); registry[@1200]=texture(1280,720);
    pattern((id)registry[@19], 3);
    NSData *frame=[((HistoryTexture *)(id)registry[@19]).pixels copy];
    const char *blend="bea1640c5b0d28ba_b";
    assert(!whole(&b,&c) && !whole(&a,&b));
    pjdv_history_confirm(&g_pjdv_scene_history,1,"single-input",a.serial,c.serial);
    assert(!g_pjdv_scene_history.color);
    pjdv_history_confirm(&g_pjdv_scene_history,1,blend,a.serial,unknown.serial);
    assert(!g_pjdv_scene_history.color);
    pjdv_history_confirm(&g_pjdv_scene_history,1,blend,a.serial,c.serial);
    assert(g_pjdv_scene_history.staging == b.serial);
    g_cur_frame=2;
    assert(!whole(&b,&c));
    failAllocation=true; assert(!whole(&a,&b)); failAllocation=false;
    assert(registry[@75].width==1280 && registry[@461].width==1280);
    g_cur_frame=3; assert(!whole(&b,&c)); assert(whole(&a,&b));
    assert([((HistoryTexture *)(id)registry[@75]).pixels isEqual:frame]);
    pjdv_history_confirm(&g_pjdv_scene_history,3,blend,a.serial,c.serial);
    g_cur_frame=4;
    NVNcopyRegion part={.xoffset=1,.width=1279,.height=720,.depth=1};
    p_copy_t2t crop={.src=&b,.dst=&c,.sr=part,.dr=part};
    assert(!pjdv_copy_scene_history(&crop,registry[@75],registry[@461]));
    failEncoder=true; assert(!whole(&b,&c)); failEncoder=false;
    assert(registry[@461].width==1280);
    assert(whole(&b,&c));
    assert([((HistoryTexture *)(id)registry[@461]).pixels isEqual:frame]);
    pattern((id)registry[@19],7);
    assert([((HistoryTexture *)(id)registry[@461]).pixels isEqual:frame]);
    assert(!whole(&a,&unknown) && registry[@1200].width==1280);
    g_pjdv_internal_height=1440; registry[@19]=texture(2560,1440); registry[@75]=texture(1280,720); registry[@461]=texture(1280,720);
    g_cur_frame=5; assert(!whole(&b,&c) && !whole(&a,&b));
    assert(!g_pjdv_scene_history.color);
    pjdv_history_confirm(&g_pjdv_scene_history,5,blend,a.serial,c.serial);
    g_cur_frame=6; assert(!whole(&b,&c) && whole(&a,&b));
    assert(registry[@75].width==2560 && registry[@75].height==1440);
    g_cur_frame=30; assert(!whole(&b,&c));
    puts("Whole-frame history provenance, native fallback, 1080p/1440p, full byte copies, crop, allocation and encoder failure passed.");
} return 0; }
