// Called by the NVN submission thread. g_cb is retained, single queue Metal 3.
// Never reuse the display thread's MetalFX scaler, fences or intermediate resources.
@interface PJMacSpatial : NSObject
@property(nonatomic,strong) id<MTLFXSpatialScaler> scaler API_AVAILABLE(macCatalyst(16.0));
@property(nonatomic,strong) id<MTLTexture> result;
@property(nonatomic,strong) id<MTLTexture> input;
@end
@implementation PJMacSpatial
@end
static PJMacSpatial *macSlots[2];
static id<MTLTexture> macComposite, macDepth;
static uint64_t macDepthFrame;
static int macSourceID;
static unsigned macTraces, macSuccesses;
static BOOL macWarmed;
static _Atomic int g_pjdv_upscale_mode;
static void macFXClear(void) {
    macComposite = nil;
    macSourceID = 0;
}
static void macForgetHistory(void);
static void macFXEnd(void) {
    macForgetHistory();
    macFXClear();
    macBudget=(PJMacBudget){0};macActiveMode=PJSpatial;
    macDepth=nil; macDepthFrame=0;
    macSlots[0]=macSlots[1]=nil;
    macTraces=macSuccesses=0;macWarmed=NO;
    atomic_store(&macFXStatus,0);
}
static id<MTLTexture> macNewTexture(NSUInteger w, NSUInteger h, MTLPixelFormat fmt, MTLTextureUsage usage) {
    MTLTextureDescriptor *d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:fmt width:w height:h mipmapped:NO];
    d.usage=usage;
    d.storageMode=MTLStorageModePrivate;
    return [g_dev newTextureWithDescriptor:d];
}
static PJMacSpatial *macSpatialSlot(id<MTLTexture> src) API_AVAILABLE(macos(13.0),macCatalyst(16.0)) {
    if(![MTLFXSpatialScalerDescriptor supportsDevice:g_dev])return nil;
    PJMacSpatial *slot=macSlots[src.height==900];
    if (!slot || slot.scaler.inputWidth!=src.width || slot.scaler.colorTextureFormat!=src.pixelFormat) {
        MTLFXSpatialScalerDescriptor *d=[MTLFXSpatialScalerDescriptor new];
        d.inputWidth=src.width;d.inputHeight=src.height;
        d.outputWidth=1920;d.outputHeight=1080;
        d.outputTextureFormat=d.colorTextureFormat=src.pixelFormat;
        d.colorProcessingMode=MTLFXSpatialScalerColorProcessingModePerceptual;
        slot=[PJMacSpatial new];
        slot.scaler=[d newSpatialScalerWithDevice:g_dev];
        if (!slot.scaler)return nil;
        slot.result=macNewTexture(1920,1080,src.pixelFormat,slot.scaler.outputTextureUsage|MTLTextureUsageShaderRead);
        if(!slot.result)return nil;
        slot.result.label=@"Mac MetalFX scene before chart";
        macSlots[src.height==900]=slot;
    }
    return slot;
}
static id<MTLTexture> macSpatialScene(id<MTLTexture> source) API_AVAILABLE(macos(13.0),macCatalyst(16.0)) {
    id<MTLTexture> src=source;
    PJMacSpatial *slot=macSpatialSlot(src);
    if(!slot)return nil;
    id<MTLFXSpatialScaler> fx=slot.scaler;
    if ((src.usage & fx.colorTextureUsage)!=fx.colorTextureUsage || src.hazardTrackingMode==MTLHazardTrackingModeUntracked) {
        if(!slot.input)slot.input=macNewTexture(src.width,src.height,src.pixelFormat,fx.colorTextureUsage|MTLTextureUsageShaderRead);
        if(!slot.input)return nil;
        id<MTLBlitCommandEncoder> copy=[g_cb blitCommandEncoder];
        if(!copy)return nil;
        [copy copyFromTexture:src sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0)
                  sourceSize:MTLSizeMake(src.width,src.height,1) toTexture:slot.input
            destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0,0,0)];
        [copy endEncoding];
        src=slot.input;
    }
    fx.colorTexture=src;fx.outputTexture=slot.result;
    fx.inputContentWidth=src.width;fx.inputContentHeight=src.height;
    [fx encodeToCommandBuffer:g_cb];
    fx.colorTexture=nil;
    return slot.result;
}
#include "MacTemporal.inc"
#ifndef PJDV_METALFX_TEST
static void macWarmScene(void) {
    if(macWarmed || !atomic_load(&g_pjdv_upscale_mode))return;
    if(g_pjdv_internal_height!=900 && g_pjdv_internal_height!=720)return;
    macWarmed=YES;
    if(@available(macCatalyst 16.0,*)) {
        NSUInteger h=g_pjdv_internal_height;
        id<MTLTexture> sample=macNewTexture(h*16/9,h,MTLPixelFormatRGBA8Unorm,MTLTextureUsageShaderRead);
        if(!sample)return;
        PJMacSpatial *main=macSpatialSlot(sample);
        if(macActiveMode==PJAdaptive) {
            id<MTLTexture> small=macNewTexture(1440,810,sample.pixelFormat,MTLTextureUsageShaderRead);
            if(small)macSpatialSlot(small);
        }
        if(@available(macCatalyst 17.4,*)) {
            if(macActiveMode==PJTemporal || macActiveMode==PJProbe) {
                id<MTLTexture> d=macNewTexture(sample.width,h,MTLPixelFormatDepth32Float,MTLTextureUsageShaderRead);
                if(d)macHistory=macMakeHistory(sample,d);
            }
        }
        MLOG("MacFX session warmup %lup spatial=%d temporal=%d policy=%d",h,main!=nil,macHistory!=nil,macActiveMode);
    }
}
static void macSceneCompose(void) {
    if (!g_cb || g_enc || R.rt.n!=1 || !R.rt.color[0] || !atomic_load(&g_pjdv_upscale_mode)) return;
    const tex_t *target=R.rt.color[0];
    if(target->d.width!=1280 || target->d.height!=720 ||
       (!(target->d.flags & NVN_TEXTURE_FLAGS_DISPLAY) && !xv_present(target->serial)))return;
    id<MTLTexture> dest=serial_get(target->serial);
    const int tid=S.tex[1][0]&0xfffff;
    if(!tid)return;
    pthread_mutex_lock(&g_rmu);
    id<MTLTexture> src=tid<g_ntreg && g_treg[tid].ok ? tex_by_id(tid):nil;
    uint64_t serial=tid<g_ntreg ? g_treg[tid].t.serial:0;
    pthread_mutex_unlock(&g_rmu);
    uint64_t frame=atomic_load(&g_cur_frame);
    if (macTraces<12 || (frame%600==0 && macTraces<52)) {
        macTraces++;
        MLOG("MacFX composition F%llu src=%llu %lux%lu fmt=%lu dst=%llu %lux%lu flags=0x%x depth=%lux%lu sameFrame=%d",
             frame,serial,src.width,src.height,src.pixelFormat,target->serial,dest.width,dest.height,target->d.flags,
             macDepth.width,macDepth.height,macDepthFrame==frame);
    }
    if (!src || serial==target->serial || dest.width!=1920 || dest.height!=1080 ||
        src.textureType!=MTLTextureType2D || src.sampleCount!=1 ||
        !macSceneSize((unsigned)src.width,(unsigned)src.height) ||
        (src.pixelFormat!=MTLPixelFormatRGBA8Unorm && src.pixelFormat!=MTLPixelFormatBGRA8Unorm))return;
    if (g_blit) { enc_b_end(g_blit);g_blit=nil; }
    BOOL temporal=NO;
    if (@available(macCatalyst 17.4,*)) {
        if(macActiveMode==PJTemporal || macActiveMode==PJProbe) {
            macComposite=macTemporalScene(src,frame);
            temporal=(macComposite!=nil);
        }
    }
    if (@available(macCatalyst 16.0,*)) {
        if(!macComposite)macComposite=macSpatialScene(src);
    }
    if (macComposite) {
        macSourceID=tid;
        g_args_dirty[1]=1;
        atomic_store(&macFXStatusFrame,frame);
        atomic_store(&macFXStatus,temporal?6:(src.height==810?7:5));
        if(++macSuccesses==1 || macSuccesses%1800==0) MLOG("MacFX before UI count=%u frame=%llu input=%lux%lu output=1920x1080",macSuccesses,frame,src.width,src.height);
    }
}
#endif
