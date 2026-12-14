#include "MacFlow.inc"
// No persistent references to guest color/depth beyond one submission.
@interface PJMacHistory : NSObject
@property(nonatomic,strong) id<MTLFXTemporalScaler> fx API_AVAILABLE(macos(13.0),macCatalyst(16.0));
@property(nonatomic,strong) id<MTLFXFrameInterpolator> probe API_AVAILABLE(macos(26.0),macCatalyst(26.0));
@property(nonatomic,strong) id<MTLComputePipelineState> estimate, validate;
@property(nonatomic,strong) id<MTLTexture> previous, tiles, motion, mask, output, middle;
@property(nonatomic) uint64_t last, depthID;
@property(nonatomic) BOOL reversed, lastReset;
@end
@implementation PJMacHistory
@end
static PJMacHistory *macHistory;
static uint64_t macDepthID,macJitterFrame;
static BOOL macReverse,macFailed;
static float macJX,macJY;
static unsigned macTemporalCount,macProbeCount;

static void macForgetHistory(void) {
    macHistory=nil;macFailed=NO;macJX=macJY=0;
    macDepthID=macJitterFrame=0;macTemporalCount=macProbeCount=0;
}
static void macJitterViewport(MTLViewport *v,uint64_t frame) {
    // Shift rasterization only after the composition and depth pair are known.
    if(!macHistory || macHistory.last+1!=frame || !frame)return;
    static const float pattern[8][2]={{0,-.16667f},{-.25f,.16667f},{.25f,-.38889f},{-.375f,-.05556f},
        {.125f,.27778f},{-.125f,-.27778f},{.375f,.05556f},{-.4375f,.38889f}};
    macJitterFrame=frame;
    macJX=pattern[frame&7][0];macJY=pattern[frame&7][1];
    v->originX+=macJX;v->originY+=macJY;
}
static PJMacHistory *macMakeHistory(id<MTLTexture> src,id<MTLTexture> depth)
    API_AVAILABLE(macos(14.4),macCatalyst(17.4)) {
    if(![MTLFXTemporalScalerDescriptor supportsDevice:g_dev])return nil;
    NSUInteger w=src.width,h=src.height;
    MTLFXTemporalScalerDescriptor *d=[MTLFXTemporalScalerDescriptor new];
    d.inputWidth=w;d.inputHeight=h;d.outputWidth=1920;d.outputHeight=1080;
    d.colorTextureFormat=d.outputTextureFormat=src.pixelFormat;
    d.motionTextureFormat=MTLPixelFormatRG16Float;d.depthTextureFormat=depth.pixelFormat;
    d.autoExposureEnabled=NO;
    d.reactiveMaskTextureEnabled=YES;d.reactiveMaskTextureFormat=MTLPixelFormatR8Unorm;
    PJMacHistory *p=[PJMacHistory new];p.fx=[d newTemporalScalerWithDevice:g_dev];
    if(!p.fx)return nil;
    NSError *error=nil;
    id<MTLLibrary> lib=[g_dev newLibraryWithSource:macFlowSource options:nil error:&error];
    if(!lib){MLOG("MacFX flow library failed: %s",error.localizedDescription.UTF8String);return nil;}
    p.estimate=[g_dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"macEstimate"] error:&error];
    p.validate=[g_dev newComputePipelineStateWithFunction:[lib newFunctionWithName:@"macValidate"] error:&error];
    if(!p.estimate || !p.validate)return nil;
    const MTLTextureUsage rw=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;
    p.previous=macNewTexture(w,h,src.pixelFormat,MTLTextureUsageShaderRead);
    p.tiles=macNewTexture((w+7)/8,(h+7)/8,MTLPixelFormatRGBA16Float,rw);
    p.motion=macNewTexture(w,h,MTLPixelFormatRG16Float,rw|p.fx.motionTextureUsage);
    MTLTextureUsage maskUsage=rw;
    if(@available(macOS 27.0,macCatalyst 27.0,*))maskUsage|=p.fx.reactiveMaskTextureUsage;
    else maskUsage|=p.fx.reactiveTextureUsage;
    p.mask=macNewTexture(w,h,MTLPixelFormatR8Unorm,maskUsage);
    p.output=macNewTexture(1920,1080,src.pixelFormat,p.fx.outputTextureUsage|MTLTextureUsageShaderRead);
    if(!p.previous||!p.tiles||!p.motion||!p.mask||!p.output)return nil;
    p.output.label=@"Temporal scene before notes";
    return p;
}
// Developer-only capability probe. The game's camera constants are not yet
// validated. Never send this estimate to the display or the judgment clock.
static void macProbeFrame(PJMacHistory *p,id<MTLTexture> color,id<MTLTexture> depth,BOOL reset)
    API_AVAILABLE(macos(26.0),macCatalyst(26.0)) {
    if(![MTLFXFrameInterpolatorDescriptor supportsDevice:g_dev])return;
    if(!p.probe){
        MTLFXFrameInterpolatorDescriptor *d=[MTLFXFrameInterpolatorDescriptor new];
        d.inputWidth=d.outputWidth=color.width;d.inputHeight=d.outputHeight=color.height;
        d.colorTextureFormat=d.outputTextureFormat=color.pixelFormat;
        d.depthTextureFormat=depth.pixelFormat;d.motionTextureFormat=p.motion.pixelFormat;
        p.probe=[d newFrameInterpolatorWithDevice:g_dev];
        if(!p.probe)return;
        p.middle=macNewTexture(color.width,color.height,color.pixelFormat,p.probe.outputTextureUsage|MTLTextureUsageShaderRead);
        reset=YES;
    }
    id<MTLFXFrameInterpolator> fi=p.probe;
    if(!p.middle || (color.usage&fi.colorTextureUsage)!=fi.colorTextureUsage ||
       (depth.usage&fi.depthTextureUsage)!=fi.depthTextureUsage ||
       (p.motion.usage&fi.motionTextureUsage)!=fi.motionTextureUsage ||
       (p.previous.usage&fi.colorTextureUsage)!=fi.colorTextureUsage)return;
    fi.shouldResetHistory=reset;fi.colorTexture=color;fi.prevColorTexture=reset?color:p.previous;
    fi.outputTexture=p.middle;fi.depthTexture=depth;fi.motionTexture=p.motion;
    fi.nearPlane=.1f;fi.farPlane=1000;fi.fieldOfView=45;fi.aspectRatio=16.f/9;
    fi.deltaTime=1.f/60;fi.depthReversed=macReverse;fi.motionVectorScaleX=fi.motionVectorScaleY=1;
    [fi encodeToCommandBuffer:g_cb];
    fi.colorTexture=nil;fi.prevColorTexture=nil;fi.depthTexture=nil;
    if(++macProbeCount==2)MLOG("MacFX Apple interpolation probe encoded (offscreen only)");
}
static id<MTLTexture> macTemporalScene(id<MTLTexture> src,uint64_t f)
    API_AVAILABLE(macos(14.4),macCatalyst(17.4)) {
    id<MTLTexture> depth=macDepth;
    if(macFailed || !f || !depth || macDepthFrame!=f || !macDepthID ||
       depth.pixelFormat!=MTLPixelFormatDepth32Float || depth.width!=src.width || depth.height!=src.height ||
       depth.textureType!=MTLTextureType2D || depth.sampleCount!=1 ||
       depth.storageMode==MTLStorageModeMemoryless || !(src.usage&MTLTextureUsageShaderRead) ||
       depth.hazardTrackingMode==MTLHazardTrackingModeUntracked || src.hazardTrackingMode==MTLHazardTrackingModeUntracked)return nil;
    if(!macHistory || macHistory.previous.width!=src.width || macHistory.previous.pixelFormat!=src.pixelFormat) {
        macHistory=macMakeHistory(src,depth);
        if(!macHistory){macFailed=YES;MLOG("MacFX Temporal unavailable; keeping Spatial");return nil;}
    }
    PJMacHistory *p=macHistory;
    id<MTLFXTemporalScaler> fx=p.fx;
    if((depth.usage&fx.depthTextureUsage)!=fx.depthTextureUsage || (src.usage&fx.colorTextureUsage)!=fx.colorTextureUsage)return nil;
    if(p.last==f)return nil;
    int reset=!macRetainHistory(p.last,f,p.depthID==macDepthID,p.reversed!=macReverse);
    id<MTLComputeCommandEncoder> e=[g_cb computeCommandEncoder];if(!e)return nil;
    e.label=@"Scene motion estimation and reactive mask";
    [e setComputePipelineState:p.estimate];
    [e setTexture:src atIndex:0];[e setTexture:reset?src:p.previous atIndex:1];
    [e setTexture:p.tiles atIndex:2];[e setBytes:&reset length:sizeof reset atIndex:0];
    [e dispatchThreads:MTLSizeMake(p.tiles.width,p.tiles.height,1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];
    [e memoryBarrierWithScope:MTLBarrierScopeTextures];
    [e setComputePipelineState:p.validate];
    [e setTexture:p.motion atIndex:3];[e setTexture:p.mask atIndex:4];
    [e dispatchThreads:MTLSizeMake(src.width,src.height,1) threadsPerThreadgroup:MTLSizeMake(16,8,1)];
    [e endEncoding];
    p.lastReset=reset;
    fx.reset=reset;fx.depthReversed=macReverse;fx.colorTexture=src;fx.depthTexture=depth;
    fx.reactiveMaskTexture=p.mask;fx.motionTexture=p.motion;fx.outputTexture=p.output;
    fx.motionVectorScaleX=1;fx.motionVectorScaleY=1;fx.preExposure=1;
    fx.jitterOffsetX=macJitterFrame==f ? macJX:0;fx.jitterOffsetY=macJitterFrame==f ? macJY:0;
    fx.inputContentWidth=src.width;fx.inputContentHeight=src.height;
    [fx encodeToCommandBuffer:g_cb];
    fx.colorTexture=nil;fx.depthTexture=nil;
    if(@available(macOS 26.0,macCatalyst 26.0,*)){
        if(macActiveMode==PJProbe)macProbeFrame(p,src,depth,reset);
    }
    id<MTLBlitCommandEncoder> copy=[g_cb blitCommandEncoder];
    if(!copy){p.last=0;return nil;}
    [copy copyFromTexture:src sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0)
               sourceSize:MTLSizeMake(src.width,src.height,1) toTexture:p.previous
         destinationSlice:0 destinationLevel:0 destinationOrigin:MTLOriginMake(0,0,0)];
    [copy endEncoding];
    p.last=f;p.depthID=macDepthID;p.reversed=macReverse;
    if(++macTemporalCount==1 || macTemporalCount%1800==0)MLOG("MacFX Temporal count=%u reset=%d",macTemporalCount,reset);
    return p.output;
}
