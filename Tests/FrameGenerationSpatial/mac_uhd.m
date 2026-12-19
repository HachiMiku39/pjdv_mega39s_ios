// GPU cost by default, optional --display for a 4K drawable in a scaled test panel. No game loop.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <MetalFX/MetalFX.h>
#import <QuartzCore/QuartzCore.h>
#include <stdatomic.h>
#include <assert.h>
#define PJDV_HAS_METALFX 1
#define PJDV_FG_ALGORITHM_TEST 1
#define DM_NVN_M3 1
#define CBUF id<MTLCommandBuffer>
#define BENC id<MTLBlitCommandEncoder>
#define MLOG(...) ((void)0)
static id<MTLDevice> g_dev;
static int pjdv_test_macos11_api(void) { return 0; }
#define res_remove(t) ((void)(t))
#define res_add(t) ((void)(t))
#define res_commit() ((void)0)
#include "pjdv_metalfx.inc"
#include "PJDVMacGameFG.inc"

enum { W=1920,H=1080, Warmup=12, Samples=120 };
static double finish(CBUF cb) {
    [cb commit]; [cb waitUntilCompleted];
    NSCAssert(cb.status == MTLCommandBufferStatusCompleted, @"%@", cb.error);
    double ms=1000*(cb.GPUEndTime-cb.GPUStartTime);
    assert(ms>0 && isfinite(ms));
    return ms;
}
static int compare(const void *x, const void *y) {
    double a=*(const double *)x,b=*(const double *)y;
    return (a>b)-(a<b);
}
static void report(const char *label,double *a) {
    qsort(a,Samples,sizeof(double),compare);
    printf("%s n=%d GPU ms median=%.3f p95=%.3f p99=%.3f max=%.3f\n",label,Samples,
           a[Samples/2-1],a[(int)ceil(.95*Samples)-1],a[(int)ceil(.99*Samples)-1],a[Samples-1]);
}
static id<MTLTexture> texture(int scale){
    MTLTextureDescriptor *d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:
        scale==1?MTLPixelFormatRGBA8Unorm:MTLPixelFormatBGRA8Unorm width:W*scale height:H*scale mipmapped:NO];
    d.storageMode=MTLStorageModeShared;
    d.usage=MTLTextureUsageShaderRead|MTLTextureUsageRenderTarget;
    id<MTLTexture> t=[g_dev newTextureWithDescriptor:d];assert(t);return t;
}
static void checkCorners(id<MTLTexture> dst){
    assert(dst.width==3840 && dst.height==2160);
    for(int y=16;y<2160;y+=2127)for(int x=16;x<3840;x+=3807) {
        uint8_t pixel[4]={0};
        [dst getBytes:pixel bytesPerRow:4 fromRegion:MTLRegionMake2D(x,y,1,1) mipmapLevel:0];
        assert(pixel[0]+pixel[1]+pixel[2]>45 && pixel[3]>200);
    }
}
#include "mac_display.inc"
int main(int argc, char **argv) { @autoreleasepool {
    g_dev=MTLCreateSystemDefaultDevice();
    if(!g_dev || ![MTLFXSpatialScalerDescriptor supportsDevice:g_dev])return 77;
    printf("GPU: %s, synthetic 1920x1080 -> 3840x2160, SDR\n",g_dev.name.UTF8String);
    id<MTLCommandQueue> queue=[g_dev newCommandQueue];
    PJDVGameFG *fg=[PJDVGameFG new];
    id<MTLTexture> dst=texture(2),src[2]={texture(1),texture(1)};
    assert([fg prepare:g_dev width:W height:H format:dst.pixelFormat]);
    uint8_t *data=malloc(W*H*4);
    for(int n=0;n<2;n++){
        for(int y=0;y<H;y++)for(int x=0;x<W;x++){
            uint8_t *p=data+(y*W+x)*4;
            p[0]=48+(x+4*n)%172;p[1]=68+y%130;
            p[2]=((x/16+y/16)&1)?170:80;p[3]=255;
        }
        [src[n] replaceRegion:MTLRegionMake2D(0,0,W,H) mipmapLevel:0 withBytes:data bytesPerRow:W*4];
    }
    free(data);
    id<MTLBuffer> stats=[g_dev newBufferWithLength:16 options:MTLResourceStorageModeShared];
    pjdv_set_upscale_mode(1);
    if(argc==2 && !strcmp(argv[1],"--display"))return displayProbe(fg,queue,src);
    double display[Samples],midpoint[Samples],real[Samples],pair[Samples];
    for(int i=-Warmup;i<Samples;i++) @autoreleasepool {
        CBUF cb=[queue commandBuffer];
        id<MTLTexture> s=pjdv_spatial_encode(cb,src[i&1],dst,NULL,(i+Warmup)%3);
        assert(s.width==3840 && s.height==2160 && pjdv_upscale_status()==1);
        double t=finish(cb);
        if(i>=0)display[i]=t;
    }
    report("Spatial only (no final blit)",display);
    for(int i=-Warmup;i<Samples;i++) @autoreleasepool {
        CBUF cb=[queue commandBuffer];
        memset(stats.contents,0,16);
        BOOL generated=[fg source:src[i&1] crop:NULL command:cb destination:dst stats:stats];
        double m=finish(cb);
        if(i>=0) {
            assert(generated && pjdv_upscale_status()==1);
            assert(((uint32_t*)stats.contents)[0] && ((uint32_t*)stats.contents)[1]*2<=((uint32_t*)stats.contents)[0]);
            checkCorners(dst);
        }
        cb=[queue commandBuffer];
        [fg copy:cb source:fg.current destination:dst rect:(vector_float4){0,0,1,1}];
        fg.pendingReal=NO;
        double r=finish(cb);
        if(i>=0){checkCorners(dst);midpoint[i]=m;real[i]=r;pair[i]=m+r;}
    }
    report("PV flow + midpoint + Spatial + blit",midpoint);
    report("PV original + Spatial + blit",real);
    report("PV pair (excludes game rendering)",pair);
    puts("PASS synthetic UHD textures and real / generated readback. No display FPS measured.");
}return 0;}
