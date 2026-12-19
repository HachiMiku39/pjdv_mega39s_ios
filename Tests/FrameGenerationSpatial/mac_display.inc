// Optional real display probe. A small non-activating panel keeps the desktop usable.
// Its 4K Metal drawable is scaled by the compositor. No game runs in this test.
#import <AppKit/AppKit.h>
enum { MaxTicks=1200 };
static _Atomic int gpuErrors;
static double presented[MaxTicks];
static BOOL midpointTick[MaxTicks];
static unsigned tickCount;
static id<MTLCommandQueue> displayQueue;
static PJDVGameFG *generator;
static id<MTLTexture> inputFrames[2];

@interface PJDisplayProbe : NSObject<CAMetalDisplayLinkDelegate>
@end
@implementation PJDisplayProbe
- (void)metalDisplayLink:(CAMetalDisplayLink *)link needsUpdate:(CAMetalDisplayLinkUpdate *)update {
    (void)link;
    @autoreleasepool {
        id<CAMetalDrawable> drawable=update.drawable;
        if(!drawable || tickCount>=MaxTicks)return;
        NSUInteger i=tickCount++;
        assert(drawable.texture.width==2*W && drawable.texture.height==2*H);
        CBUF cb=[displayQueue commandBuffer];
        id<MTLBuffer> stats=nil;
        if(generator.pendingReal){
            [generator copy:cb source:generator.current destination:drawable.texture rect:(vector_float4){0,0,1,1}];
            generator.pendingReal=NO;
        }else{
            stats=[g_dev newBufferWithLength:16 options:MTLResourceStorageModeShared];
            memset(stats.contents,0,16);
            midpointTick[i]=[generator source:inputFrames[(i/2)%2] crop:NULL command:cb destination:drawable.texture stats:stats];
        }
        assert(pjdv_upscale_status()==1);
        [cb addCompletedHandler:^(id<MTLCommandBuffer> done){
            if(done.error){atomic_fetch_add(&gpuErrors,1);NSLog(@"%@",done.error);}
        }];
        [drawable addPresentedHandler:^(id<MTLDrawable> item){
            double t=item.presentedTime;
            if(t<=0)return;
            BOOL cut=NO;
            if(stats){uint32_t *v=stats.contents;cut=v[0] && v[1]*2>v[0];}
            dispatch_async(dispatch_get_main_queue(),^{
                presented[i]=t;
                if(cut)midpointTick[i]=NO;
            });
        }];
        [cb presentDrawable:drawable]; [cb commit];
    }
}
@end
static int displayProbe(PJDVGameFG *fg,id<MTLCommandQueue> queue,id<MTLTexture> __strong *inputs){
    [NSApplication sharedApplication];
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    NSScreen *screen=NSScreen.mainScreen;
    if(!screen || screen.maximumFramesPerSecond<120 || NSProcessInfo.processInfo.lowPowerModeEnabled)return 77;
    NSRect bounds=screen.visibleFrame;
    NSPanel *window=[[NSPanel alloc] initWithContentRect:NSMakeRect(NSMaxX(bounds)-496,NSMinY(bounds)+18,480,270)
        styleMask:NSWindowStyleMaskNonactivatingPanel|NSWindowStyleMaskTitled backing:NSBackingStoreBuffered defer:NO];
    window.title=@"PJDV · 4K Metal display test";
    window.ignoresMouseEvents=YES;window.hidesOnDeactivate=NO;window.releasedWhenClosed=NO;
    CAMetalLayer *layer=[CAMetalLayer layer];
    layer.device=g_dev;layer.pixelFormat=MTLPixelFormatBGRA8Unorm;
    layer.framebufferOnly=YES;layer.displaySyncEnabled=YES;
    window.contentView.layer=layer;window.contentView.wantsLayer=YES;
    [window orderFrontRegardless];
    layer.drawableSize=CGSizeMake(W*2,H*2);
    generator=fg;generator.history=NO;generator.pendingReal=NO;displayQueue=queue;
    inputFrames[0]=inputs[0];inputFrames[1]=inputs[1];
    PJDisplayProbe *probe=[PJDisplayProbe new];
    CAMetalDisplayLink *link=[[CAMetalDisplayLink alloc] initWithMetalLayer:layer];
    link.preferredFrameRateRange=CAFrameRateRangeMake(60,120,120);
    link.delegate=probe;
    [link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSDefaultRunLoopMode];
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:5]];
    [link invalidate];
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.25]];
    [window orderOut:nil];[window close];
    unsigned n=0,midpoints=0,over=0;
    double intervals[MaxTicks],warm=0,start=0,last=0;
    // Exclude one second of warm-up by presented time. Ignore missing and duplicate stamps.
    for(unsigned i=0;i<tickCount;i++) {
        if(presented[i]<=0 || presented[i]<=last)continue;
        if(!warm)warm=presented[i];
        if(presented[i]<warm+1)continue;
        if(last) {
            intervals[n]=(presented[i]-last)*1000;
            over+=intervals[n]>12.5;
            midpoints+=midpointTick[i];
            n++;
        } else start=presented[i];
        last=presented[i];
    }
    if(n<2){fprintf(stderr,"Insufficient presentation timestamps, callbacks=%u\n",tickCount);return 2;}
    qsort(intervals,n,sizeof(double),compare);
    printf("Synthetic 4K drawable, scaled panel, maxHz=%ld, callbacks=%u, sample=%.3f s, intervals=%u, midpoint=%u, presented=%.2f FPS, p95=%.3f ms, p99=%.3f ms, >12.5ms=%u, GPU errors=%d\n",
        (long)screen.maximumFramesPerSecond,tickCount,last-start,n,midpoints,n/(last-start),intervals[(int)ceil(n*.95)-1],intervals[(int)ceil(n*.99)-1],over,atomic_load(&gpuErrors));
    return atomic_load(&gpuErrors)?1:0;
}
