// Offline regression only. Compare reconstruction of recorded frames, never
// count these command buffers as gameplay frames or camera motion vectors.
#import <Foundation/Foundation.h>
#import <MetalKit/MetalKit.h>
#import <MetalFX/MetalFX.h>
#import <MetalPerformanceShaders/MetalPerformanceShaders.h>
#include "MacFXPolicy.h"
#include <assert.h>
#define MLOG(fmt,...) fprintf(stderr,fmt "\n",##__VA_ARGS__)
#define PJDV_METALFX_TEST 1
static id<MTLDevice> g_dev;
static id<MTLCommandBuffer> g_cb;
static _Atomic int macFXStatus;
static int macActiveMode;
static PJMacBudget macBudget;
#include "MacScene.inc"
static id<MTLBuffer> readback(id<MTLTexture> t) {
    assert(t.width==1920 && t.height==1080 && t.pixelFormat==MTLPixelFormatRGBA8Unorm);
    id<MTLBuffer> buf=[g_dev newBufferWithLength:1920*1080*4 options:MTLResourceStorageModeShared];
    id<MTLBlitCommandEncoder> b=[g_cb blitCommandEncoder];
    [b copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0)
      sourceSize:MTLSizeMake(1920,1080,1) toBuffer:buf destinationOffset:0
      destinationBytesPerRow:1920*4 destinationBytesPerImage:1920*1080*4];
    [b endEncoding];return buf;
}
static double mae(id<MTLBuffer> a,id<MTLBuffer> b) {
    const uint8_t *x=a.contents,*y=b.contents;uint64_t sum=0;
    for(unsigned i=0;i<1920*1080*4;i+=4)
        for(int c=0;c<3;c++)sum+=abs((int)x[i+c]-(int)y[i+c]);
    return sum/(1920.*1080.*3.);
}
int main(int argc,const char **argv) {@autoreleasepool {
    g_dev=MTLCreateSystemDefaultDevice();assert(g_dev && argc>1);
    id<MTLCommandQueue> q=[g_dev newCommandQueue];
    MTKTextureLoader *loader=[[MTKTextureLoader alloc] initWithDevice:g_dev];
    MPSImageLanczosScale *reduce=[[MPSImageLanczosScale alloc] initWithDevice:g_dev];
    MPSImageBilinearScale *basic=[[MPSImageBilinearScale alloc] initWithDevice:g_dev];
    const MTLTextureUsage rw=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;
    printf("capture,height,linear_mae,spatial_mae\n");
    for(int n=1;n<argc;n++)@autoreleasepool {
        NSURL *url=[NSURL fileURLWithPath:@(argv[n])];
        NSError *err=nil;
        id<MTLTexture> raw=[loader newTextureWithContentsOfURL:url options:@{MTKTextureLoaderOptionSRGB:@NO} error:&err];
        if(err)NSLog(@"%@",err);
        assert(raw.width==1920 && raw.height==1080);
        for(int h=720;h<=900;h+=90)@autoreleasepool {
            g_cb=[q commandBuffer];
            id<MTLTexture> ref=macNewTexture(1920,1080,MTLPixelFormatRGBA8Unorm,rw);
            [basic encodeToCommandBuffer:g_cb sourceTexture:raw destinationTexture:ref];
            id<MTLTexture> src=macNewTexture(h*16/9,h,ref.pixelFormat,rw);
            [reduce encodeToCommandBuffer:g_cb sourceTexture:ref destinationTexture:src];
            id<MTLTexture> bilinear=macNewTexture(1920,1080,ref.pixelFormat,rw);
            [basic encodeToCommandBuffer:g_cb sourceTexture:src destinationTexture:bilinear];
            id<MTLTexture> enhanced=macSpatialScene(src);assert(enhanced);
            id<MTLBuffer> a=readback(ref),b=readback(bilinear),c=readback(enhanced);
            [g_cb commit];[g_cb waitUntilCompleted];
            if(g_cb.error)NSLog(@"%@",g_cb.error);
            assert(g_cb.status==MTLCommandBufferStatusCompleted);
            double l=mae(a,b),s=mae(a,c);
            assert(isfinite(l) && isfinite(s) && s<20 && l>0);
            printf("%s,%d,%.4f,%.4f\n",url.lastPathComponent.UTF8String,h,l,s);
        }
    }
    macFXEnd();return 0;
}}
