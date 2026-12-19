// Offscreen test of the compiled Mac pass. Solid color inputs and two small
// quads exercise buffer offsets and background stability without guest assets.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <stdatomic.h>
#include <assert.h>
#include "MacRenderIO.h"
#include "PJDVMacReplay.inc"
#include "PJDVMacNoteResolver.inc"
#include "chart120/target_ring.inc"

static unsigned snapshotReads;
int pjdv_note_display_active(void) { return 1; }
int pjdv_note_snapshot_copy_for_frame(uint64_t frame,PJDVNoteSnapshot *out) {
    ++snapshotReads;
    *out=(PJDVNoteSnapshot){.sourceFrame=frame,.count=1};
    return 1;
}
int pjdv_note_atlas_sha256(uint64_t serial,char hash[65]) { return 0; }
static bool shift(const PJDVNoteQuad *q,double dt,float xy[2]) {
    assert(dt==1./120. && q->drawIndex>0);
    xy[0]=q->drawIndex==1?8:-8;
    xy[1]=0;
    return true;
}
static NSString *const shaders =
    @"#include <metal_stdlib>\nusing namespace metal;\n"
    "vertex float4 screen(uint i [[vertex_id]]) {return float4((i&1)*2.f-1.f,(i/2)*2.f-1.f,0,1);}\n"
    "fragment float4 direct(constant float4 &a [[buffer(0)]]) {return a;}\n"
    "fragment float4 history(constant float4 &a [[buffer(0)]], constant float4 &b [[buffer(1)]]) {return (a+b)*.5;}\n"
    "vertex float4 sprite(uint i [[vertex_id]], device const float *v [[buffer(16)]]) {"
    "return float4(v[i*6]/32.f-1.f,1.f-v[i*6+1]/32.f,0,1);}\n"
    "fragment float4 solid() {return float4(1,0,0,1);}\n";

static id<MTLRenderPipelineState> pipeline(id<MTLDevice> dev,id<MTLLibrary> lib,NSString *vs,NSString *fs) {
    MTLRenderPipelineDescriptor *d=[MTLRenderPipelineDescriptor new];
    d.vertexFunction=[lib newFunctionWithName:vs]; d.fragmentFunction=[lib newFunctionWithName:fs];
    d.colorAttachments[0].pixelFormat=MTLPixelFormatRGBA8Unorm;
    NSError *error=nil;
    id<MTLRenderPipelineState> p=[dev newRenderPipelineStateWithDescriptor:d error:&error];
    if(!p)NSLog(@"%@",error);
    assert(p);
    return p;
}

static void runPass(id<MTLCommandQueue> queue, id<MTLLibrary> lib, BOOL history, BOOL invalidate) {
    id<MTLDevice> dev=queue.device;
    id<MTLCommandBuffer> cb=[queue commandBuffer];
    MTLTextureDescriptor *tex=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:64 height:64 mipmapped:NO];
    tex.usage=MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead;
    id<MTLTexture> src=[dev newTextureWithDescriptor:tex];
    MTLRenderPassDescriptor *pass=[MTLRenderPassDescriptor renderPassDescriptor];
    pass.colorAttachments[0].texture=src;
    pass.colorAttachments[0].loadAction=MTLLoadActionClear;
    pass.colorAttachments[0].storeAction=MTLStoreActionStore;
    pjdv_note_replay_reset();
    unsigned prior=snapshotReads;
    PJEncoder wrapped=pjWrap([cb renderCommandEncoderWithDescriptor:pass],pass,cb,5,41);
    assert(pjActive && wrapped==(id)pjActive && pjReplayEnabled());
    MTLViewport vp={0,0,64,64,0,1}; MTLScissorRect sc={0,0,64,64};
    [wrapped setViewport:vp]; [wrapped setScissorRect:sc];
    [wrapped setRenderPipelineState:pipeline(dev,lib,@"screen",history?@"history":@"direct")];
    const float scene[]={0,0,1,1}, prev[]={0,1,0,1};
    [wrapped setFragmentBuffer:[dev newBufferWithBytes:scene length:sizeof scene options:MTLResourceStorageModeShared] offset:0 atIndex:0];
    if(history)[wrapped setFragmentBuffer:[dev newBufferWithBytes:prev length:sizeof prev options:MTLResourceStorageModeShared] offset:0 atIndex:1];
    pjDrawMeta(pjActive,history?"f1ef2d1cfe608b1c_b":"88b04564c96e5987_b",
               history?"bea1640c5b0d28ba_b":"a6425740fca44220_b",8,0,NO,NO,vp,sc);
    [wrapped drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
    [wrapped setRenderPipelineState:pipeline(dev,lib,@"sprite",@"solid")];
    uint16_t indices[]={0,1,2,1,3,2};
    id<MTLBuffer> ib=[dev newBufferWithBytes:indices length:sizeof indices options:MTLResourceStorageModeShared];
    for(unsigned i=0;i<2;i++) {
        float x=i?48:8;
        const float v[4][6]={{x,16},{x+4,16},{x,20},{x+4,20}};
        id<MTLBuffer> vb=[dev newBufferWithBytes:v length:sizeof v options:MTLResourceStorageModeShared];
        [wrapped setVertexBuffer:vb offset:0 atIndex:16];
        pjDrawMeta(pjActive,"f3329b2c54a47eef_b","7a29c24fba838b2a_b",7,0,YES,NO,vp,sc);
        pjActive->vRange=sizeof v;
        [wrapped drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:6 indexType:MTLIndexTypeUInt16 indexBuffer:ib indexBufferOffset:0 instanceCount:1 baseVertex:0 baseInstance:0];
    }
    assert(pjActive->moved==2 && !pjActive->invalid);
    if(invalidate)pjdv_note_replay_reset();
    [wrapped endEncoding];
    assert(snapshotReads==prior+1);
    id<MTLTexture> out=pjdv_note_replay_copy(5,41);
    assert(!pjdv_note_replay_copy(6,41) && !pjdv_note_replay_copy(5,42));
    if(invalidate) {
        assert(!out);
        [cb commit];[cb waitUntilCompleted];
        assert(cb.status==MTLCommandBufferStatusCompleted);
        return;
    }
    assert(out && out!=src);
    const NSUInteger size=64*64*4;
    id<MTLBuffer> pixels=[dev newBufferWithLength:size*2 options:MTLResourceStorageModeShared];
    id<MTLBlitCommandEncoder> blit=[cb blitCommandEncoder];
    for(int i=0;i<2;i++)
        [blit copyFromTexture:i?out:src sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0)
            sourceSize:MTLSizeMake(64,64,1) toBuffer:pixels destinationOffset:i*size destinationBytesPerRow:256 destinationBytesPerImage:size];
    [blit endEncoding];
    [cb commit]; [cb waitUntilCompleted];
    assert(cb.status==MTLCommandBufferStatusCompleted);
    const uint8_t *raw=pixels.contents;
    for(int y=0;y<64;y++)for(int x=0;x<64;x++)for(int i=0;i<2;i++) {
        const uint8_t *p=raw+i*size+4*(64*y+x);
        const int left=i?16:8,right=i?40:48;
        BOOL red=(y>=16 && y<20 && ((x>=left && x<left+4)||(x>=right && x<right+4)));
        assert(p[3]==255);
        if(red)assert(p[0]==255 && !p[1] && !p[2]);
        else if(history)assert(!p[0] && p[1]==128 && p[2]==128);
        else assert(!p[0] && !p[1] && p[2]==255);
    }
    pjInvalidate(5,41);
    assert(!pjdv_note_replay_copy(5,41));
}
int main(void) {
    @autoreleasepool {
        id<MTLDevice> dev=MTLCreateSystemDefaultDevice();
        if(!dev)return 77;
        NSError *error=nil;
        id<MTLLibrary> lib=[dev newLibraryWithSource:shaders options:nil error:&error];
        if(!lib)NSLog(@"%@",error);
        assert(lib);
        id<MTLCommandQueue> queue=[dev newCommandQueue];
        pjdv_note_set_quad_resolver(shift);
        runPass(queue,lib,NO,NO);
        runPass(queue,lib,YES,NO);
        runPass(queue,lib,YES,YES);
        pjdv_note_replay_reset();
        puts("PASS Metal synthetic direct/history passes, two shifted sprites, unchanged background and stale-frame rejection");
    }
    return 0;
}
