#import <Foundation/Foundation.h>
#import "MacNoteScratch.h"
#include <assert.h>
#include <stdatomic.h>
#include <stdio.h>

static void stress(void) {
    // Keep GPU driver work out of the concurrency check.
    dispatch_apply(10000, dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0), ^(size_t round) {
        @autoreleasepool {
            PJMacNoteScratch *scratch=macNoteTake();
            assert(scratch && !scratch->used);
            scratch->used=round+1;
            if(round%61==0) macNoteClear();
            assert(scratch->used==round+1);
            macNoteReturn(scratch);
        }
    });
    macNoteClear();
    PJMacNoteScratch *stale=macNoteTake();
    macNoteClear();
    macNoteReturn(stale);
    assert(macNoteIdleCount==0);
    PJMacNoteScratch *busy[PJMacNotePoolSize+1];
    for(int i=0;i<=PJMacNotePoolSize;i++)busy[i]=macNoteTake();
    for(int i=0;i<=PJMacNotePoolSize;i++)macNoteReturn(busy[i]);
    assert(macNoteIdleCount==PJMacNotePoolSize);
    macNoteClear();
    puts("PASS concurrent lease/reset, generation and pool bound");
}

static id<MTLTexture> makeDepth(id<MTLDevice> device, NSUInteger w) {
    MTLTextureDescriptor *d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatDepth32Float width:w height:32 mipmapped:NO];
    d.storageMode=MTLStorageModePrivate;
    d.usage=MTLTextureUsageRenderTarget;
    return [device newTextureWithDescriptor:d];
}
static void verifyMetal(id<MTLDevice> device) {
    PJMacNoteScratch *s=macNoteTake();
    uint8_t bytes[512]={0};
    NSUInteger a,b,c;
    memset(bytes,0x31,sizeof(bytes));
    id<MTLBuffer> first=macNoteVertices(s,device,bytes,96,&a);
    memset(bytes,0x62,sizeof(bytes));
    id<MTLBuffer> next=macNoteVertices(s,device,bytes,288,&b);
    assert(first && next==first && a==0 && b==256);
    assert(!memcmp((char*)next.contents+b,bytes,288));
    for(unsigned i=0;i<96;i++)assert(((uint8_t*)first.contents)[i]==0x31);
    assert(!macNoteVertices(s,device,NULL,32,&c));
    assert(!macNoteVertices(s,device,bytes,0,&c));
    while(s->used<PJMacNoteVertexBytes) {
        assert(macNoteVertices(s,device,bytes,256,&c)==first);
        assert(c%256==0 && c+256<=first.length);
    }
    id<MTLBuffer> spill=macNoteVertices(s,device,bytes,64,&c);
    assert(spill && spill!=first && c==0);
    id<MTLTexture> original=makeDepth(device,64);
    s->depth=macNoteAttachment(device,original,nil);
    assert(s->depth && s->depth!=original);
    assert(macNoteAttachment(device,original,s->depth)==s->depth);
    id<MTLTexture> changed=macNoteAttachment(device,makeDepth(device,128),s->depth);
    assert(changed && changed!=s->depth && changed.width==128);
    id<MTLCommandQueue> queue=[device newCommandQueue];
    id<MTLCommandBuffer> cb=[queue commandBuffer];
    id<MTLBuffer> check=[device newBufferWithLength:384 options:MTLResourceStorageModeShared];
    id<MTLBlitCommandEncoder> blit=[cb blitCommandEncoder];
    [blit copyFromBuffer:first sourceOffset:a toBuffer:check destinationOffset:0 size:96];
    [blit copyFromBuffer:next sourceOffset:b toBuffer:check destinationOffset:96 size:288];
    [blit endEncoding];
    [cb addCompletedHandler:^(id<MTLCommandBuffer> command){
        assert(command.status==MTLCommandBufferStatusCompleted);
        macNoteReturn(s);
    }];
    assert(macNoteTake()!=s);
    [cb commit];
    [cb waitUntilCompleted];
    assert(cb.status==MTLCommandBufferStatusCompleted);
    for(unsigned i=0;i<384;i++)assert(((uint8_t*)check.contents)[i]==(i<96?0x31:0x62));
    PJMacNoteScratch *again=macNoteTake();
    assert(again==s && !again->used && again->vertices==first);
    macNoteReturn(again);
    macNoteClear();
    puts("PASS Metal vertex slices, spill, depth resize, GPU readback and completion reuse");
}

int main(int argc, const char **argv) {
    @autoreleasepool {
        stress();
        if(argc==2 && !strcmp(argv[1],"--cpu-only"))return 0;
        id<MTLDevice> dev=MTLCreateSystemDefaultDevice();
        if(!dev) { fputs("No Metal device for GPU test\n",stderr); return 77; }
        verifyMetal(dev);
    }
    return 0;
}
