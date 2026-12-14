// Standalone macOS test for the exact shader/scaler code included by Catalyst.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <MetalFX/MetalFX.h>
#include <assert.h>
#include "MacFXPolicy.h"
#define MLOG(fmt,...) fprintf(stderr,fmt "\n",##__VA_ARGS__)
#define PJDV_METALFX_TEST 1
static id<MTLDevice> g_dev;
static id<MTLCommandBuffer> g_cb;
static _Atomic int macFXStatus;
static int macActiveMode;
static PJMacBudget macBudget;
#include "MacScene.inc"
static void checkPixel(id<MTLTexture> t) {
    assert(t.width==1920 && t.height==1080);
    id<MTLBuffer> pixel=[g_dev newBufferWithLength:256 options:MTLResourceStorageModeShared];
    id<MTLBlitCommandEncoder> read=[g_cb blitCommandEncoder];
    [read copyFromTexture:t sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(960,540,0)
                 sourceSize:MTLSizeMake(1,1,1) toBuffer:pixel destinationOffset:0 destinationBytesPerRow:256 destinationBytesPerImage:256];
    [read endEncoding];[g_cb commit];[g_cb waitUntilCompleted];
    if(g_cb.error)NSLog(@"%@",g_cb.error);
    assert(g_cb.status==MTLCommandBufferStatusCompleted);
    unsigned char *p=pixel.contents;
    printf("%d %d %d\n",p[0],p[1],p[2]);
    assert(p[0]>15 && p[0]<130 && p[1]>80 && p[1]<190 && p[2]>140);
}
int main(void) {@autoreleasepool {
    g_dev=MTLCreateSystemDefaultDevice();assert(g_dev);
    printf("GPU %s\n",g_dev.name.UTF8String);
    id<MTLCommandQueue> q=[g_dev newCommandQueue];
    const unsigned heights[]={720,810,900,900,900,900,900,900};
    for(int i=0;i<8;i++)@autoreleasepool {
        unsigned h=heights[i],w=h*16/9;
        id<MTLTexture> src=macNewTexture(w,h,MTLPixelFormatRGBA8Unorm,MTLTextureUsageShaderRead|MTLTextureUsageRenderTarget);
        macDepth=macNewTexture(w,h,MTLPixelFormatDepth32Float,MTLTextureUsageShaderRead|MTLTextureUsageRenderTarget);
        macDepthFrame=i+1;macDepthID=i==6?7:5;macActiveMode=PJProbe;
        g_cb=[q commandBuffer];
        MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor new];
        pass.colorAttachments[0].texture=src;pass.colorAttachments[0].loadAction=MTLLoadActionClear;
        pass.colorAttachments[0].clearColor=MTLClearColorMake(.25,.5,.75,1);
        pass.colorAttachments[0].storeAction=MTLStoreActionStore;
        pass.depthAttachment.texture=macDepth;pass.depthAttachment.loadAction=MTLLoadActionClear;
        pass.depthAttachment.clearDepth=.5;pass.depthAttachment.storeAction=MTLStoreActionStore;
        [[g_cb renderCommandEncoderWithDescriptor:pass] endEncoding];
        id<MTLTexture> t=nil;
        if(i>2){
            MTLViewport v={0,0,w,h,0,1};macJitterViewport(&v,i+1);
            assert(!macTemporalScene(src,i));
            t=macTemporalScene(src,i+1);
            assert(t);assert(!macTemporalScene(src,i+1));
            assert(macHistory.lastReset==(i==3||i==6||i==7));
        }else t=macSpatialScene(src);
        checkPixel(t);
    }
    printf("spatial=3 temporal=%u interpolationProbe=%u\n",macTemporalCount,macProbeCount);
    macFXEnd();assert(!macHistory && !macDepth && !macSlots[0] && !macSlots[1]);g_cb=nil;
    return 0;
}}
