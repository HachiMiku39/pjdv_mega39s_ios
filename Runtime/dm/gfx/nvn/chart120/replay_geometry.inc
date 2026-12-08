// Local experimental Metal 3 renderer. Replays only measured full-screen composition programs.
#import "replay_geometry.h"
#include "chart_config.h"
#include "pjdv_note_snapshot.h"
extern int pjdv_note_snapshot_copy_for_frame(uint64_t,PJDVNoteSnapshot *) __attribute__((weak_import));
bool pjdv_ring_half(const PJDVNoteQuad *, double, float [4][2]);
typedef id<MTLRenderCommandEncoder> PJEncoder;
typedef void (^PJReplayCmd)(PJEncoder);
static _Atomic(PJDVQuadShift) pjResolver;
void pjdv_note_set_quad_resolver(PJDVQuadShift resolver) { atomic_store(&pjResolver,resolver); }
int pjdv_note_quad_resolver_ready(void){return atomic_load(&pjResolver)!=NULL;}
extern int pjdv_note_display_active(void) __attribute__((weak_import));
static BOOL pjReplayEnabled(void) {
#if PJDV_NOTE_GEOMETRY_QA
    const char *qa=getenv("PJDV_QA_UI_REPLAY"); if(qa && !strcmp(qa,"1"))return YES;
#endif
    return pjdv_note_display_active && pjdv_note_display_active();
}
static pthread_mutex_t pjReplayLock=PTHREAD_MUTEX_INITIALIZER;
static _Atomic uint64_t pjEpoch=1;
static _Atomic unsigned pjInFlight;
static _Atomic uint64_t pjLatestPublished=UINT64_MAX;
static struct { uint64_t frame,serial; id<MTLTexture> texture; } pjImages[4];
static void pjInvalidate(uint64_t frame,uint64_t serial) {
    if(frame!=atomic_load(&pjLatestPublished))return;
    pthread_mutex_lock(&pjReplayLock);
    unsigned i=frame%4;
    if(pjImages[i].frame==frame && (!serial || pjImages[i].serial==serial)) pjImages[i].texture=nil;
    pthread_mutex_unlock(&pjReplayLock);
}
id<MTLTexture> pjdv_note_replay_copy(uint64_t frame,uint64_t serial) {
    pthread_mutex_lock(&pjReplayLock);
    unsigned i=frame%4;
    id<MTLTexture> t=pjImages[i].frame==frame&&pjImages[i].serial==serial?pjImages[i].texture:nil;
    pthread_mutex_unlock(&pjReplayLock);
    return t;
}
void pjdv_note_replay_reset(void) {
    pthread_mutex_lock(&pjReplayLock);
    atomic_fetch_add(&pjEpoch,1);atomic_store(&pjLatestPublished,UINT64_MAX);
    for(unsigned i=0;i<4;i++){pjImages[i].frame=0;pjImages[i].serial=0;pjImages[i].texture=nil;}
    pthread_mutex_unlock(&pjReplayLock);
}
static BOOL pjStartCandidate;
static BOOL pjRecentNotes(uint64_t frame) {
    if(!pjdv_note_snapshot_copy_for_frame)return NO;
    PJDVNoteSnapshot s={0};
    return pjdv_note_snapshot_copy_for_frame(frame,&s) && s.sourceFrame==frame && !s.paused && s.count;
}
@interface PJReplayEncoder : NSObject {
@public
    PJEncoder real;
    id<MTLCommandBuffer> cb;
    MTLRenderPassDescriptor *desc;
    NSMutableArray<PJReplayCmd> *cmds;
    id<MTLBuffer> vbuf;
    NSUInteger vOffset,vRange,scratchBytes;
    BOOL activeNotes;
    uint64_t frame,serial,epoch;
    unsigned draws,moved;
    BOOL invalid,geometry;
    PJDVNoteQuad quad;
}
@end
static PJReplayEncoder *pjActive;
static void pjDrawMeta(PJReplayEncoder *p,const char *vs,const char *fs,uint64_t atlas,uint64_t address,
                       BOOL validatedLayout,BOOL depth,MTLViewport vp,MTLScissorRect sc) {
    id<MTLTexture> t=p->desc.colorAttachments[0].texture;
    if(p->draws==0) {
        if(strcmp(fs,"a6425740fca44220_b") || vp.originX!=0 || vp.originY!=0 ||
           vp.width!=t.width || vp.height!=t.height || sc.x || sc.y || sc.width!=t.width || sc.height!=t.height)
            p->invalid=YES;
    } else {
        const char *pairs[][2]={{"f3329b2c54a47eef_b","7a29c24fba838b2a_b"},{"3c402d53c862f9a0_b","d2f0ef775847d134_b"},
                               {"2b31c0f2784ee2d5_b","d09615c72b62d0a8_b"},{"e37e3bdd4f55712f_b","a4474a81243f97b9_b"},
                               {"f428cfd4ec761959_b","07fbfc971cc5c3c5_b"}};
        BOOL known=NO;
        for(unsigned j=0;j<5;j++) if(!strcmp(vs,pairs[j][0])&&!strcmp(fs,pairs[j][1])) known=YES;
        if(!known) p->invalid=YES;
    }
    if(depth || atlas==p->serial || (!p->draws && !atlas) || p->draws>=256) p->invalid=YES;
    p->geometry=validatedLayout && p->draws!=0;
    p->quad=(PJDVNoteQuad){.frame=p->frame,.surfaceSerial=p->serial,.drawIndex=p->draws,.atlasSerial=atlas,.bufferAddress=address};
    strlcpy(p->quad.vertexShader,vs,sizeof(p->quad.vertexShader)); strlcpy(p->quad.fragmentShader,fs,sizeof(p->quad.fragmentShader));
}
#if PJDV_NOTE_GEOMETRY_QA
static NSString *pjQAPath(const char *variable,NSString *fallback) {
    const char *value=getenv(variable);if(!value || !value[0])return nil;
    if(value[0]=='/')return [NSString stringWithUTF8String:value];
    const char *temp=getenv("DM_TEMP");if(!temp || temp[0]!='/')return nil;
    NSString *name=!strcmp(value,"1")?fallback:[NSString stringWithUTF8String:value];
    if(!name || [name isEqualToString:@"."] || [name isEqualToString:@".."] || [name containsString:@"/"])return nil;
    return [[NSString stringWithUTF8String:temp] stringByAppendingPathComponent:name];
}
static void pjReadback(id<MTLCommandBuffer> cb,id<MTLTexture> src,id<MTLTexture> dupe,
                       uint64_t frame,uint64_t serial,unsigned draws,unsigned moved) {
    NSString *file=pjQAPath("PJDV_QA_UI_RECEIPT",@"note-ui-receipt.jsonl");
    if(!file || src.pixelFormat!=MTLPixelFormatRGBA8Unorm) return;
    static unsigned readbacks; if(readbacks>=1200)return;
    static uint64_t last; if(last && frame>last && frame-last<20) return; last=frame;readbacks++;
    NSUInteger w=src.width,h=src.height,row=(w*4+255)&~(NSUInteger)255,len=row*h;
    if(!len || len>64*1024*1024) return;
    id<MTLBuffer> a=[cb.device newBufferWithLength:len options:MTLResourceStorageModeShared];
    id<MTLBuffer> b=[cb.device newBufferWithLength:len options:MTLResourceStorageModeShared];
    if(!a||!b) return;
    id<MTLBlitCommandEncoder> e=[cb blitCommandEncoder]; MTLSize sz=MTLSizeMake(w,h,1);
    [e copyFromTexture:src sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:sz toBuffer:a destinationOffset:0 destinationBytesPerRow:row destinationBytesPerImage:len];
    [e copyFromTexture:dupe sourceSlice:0 sourceLevel:0 sourceOrigin:MTLOriginMake(0,0,0) sourceSize:sz toBuffer:b destinationOffset:0 destinationBytesPerRow:row destinationBytesPerImage:len]; [e endEncoding];
    [cb addCompletedHandler:^(id<MTLCommandBuffer> c){
        if(c.status!=MTLCommandBufferStatusCompleted)return;
        const uint8_t *x=a.contents,*y=b.contents; NSUInteger changed=0; int maxDelta=0;
        for(NSUInteger i=0;i<h;i++) if(memcmp(x+i*row,y+i*row,w*4))
            for(NSUInteger j=0;j<w;j++){BOOL different=NO;for(unsigned k=0;k<4;k++){NSUInteger n=i*row+j*4+k;int diff=abs((int)x[n]-(int)y[n]);if(diff>maxDelta)maxDelta=diff;different|=diff!=0;}changed+=different;}
        // Retain only the first zero-offset and first displaced pair per run. The row stride
        // is recorded; the Python decoder keeps both original channel values and orientation.
        static _Atomic int saved[2];unsigned group=moved!=0;
        if(!atomic_exchange(&saved[group],1)){
            for(unsigned i=0;i<2;i++){
                NSString *name=[NSString stringWithFormat:@"ui-F%llu-%@.rgba",(unsigned long long)frame,i?@"replay":@"source"];
                NSString *dest=[[file stringByDeletingLastPathComponent] stringByAppendingPathComponent:name];
                FILE *image=fopen(dest.fileSystemRepresentation,"wb");
                if(image){const uint8_t *pixels=i?y:x;for(NSUInteger y0=0;y0<h;y0++)fwrite(pixels+y0*row,4,w,image);fclose(image);}
            }
        }
        FILE *f=fopen(file.fileSystemRepresentation,"a");
        if(f){fprintf(f,"{\"frame\":%llu,\"surface\":%llu,\"width\":%zu,\"height\":%zu,\"draws\":%u,\"movedQuads\":%u,\"differentPixels\":%zu,\"maxChannelError\":%d}\n",
                     (unsigned long long)frame,(unsigned long long)serial,(size_t)w,(size_t)h,draws,moved,(size_t)changed,maxDelta);fclose(f);}
    }];
}
#else
static inline void pjReadback(id<MTLCommandBuffer> cb,id<MTLTexture> src,id<MTLTexture> dst,uint64_t f,uint64_t s,unsigned n,unsigned m){}
#endif
static id<MTLTexture> pjNewTarget(id<MTLDevice> dev,id<MTLTexture> src,BOOL color){
    if(!src || src.textureType!=MTLTextureType2D || src.sampleCount!=1)return nil;
    MTLTextureDescriptor *d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:src.pixelFormat width:src.width height:src.height mipmapped:NO];
    d.storageMode=MTLStorageModePrivate; d.usage=MTLTextureUsageRenderTarget | (color?MTLTextureUsageShaderRead:0);
    return [dev newTextureWithDescriptor:d];
}
#if PJDV_NOTE_GEOMETRY_QA
static void pjTimeSample(PJReplayEncoder *p,MTLRenderPassDescriptor *pass) {
    NSString *timing=pjQAPath("PJDV_QA_UI_GPU_TIMING",@"note-ui-gpu.csv");
    static unsigned timeSamples;if(timeSamples>=6000)return;
    if(!timing || p->frame%12 || ![p->cb.device supportsCounterSampling:MTLCounterSamplingPointAtStageBoundary])return;
    id<MTLCounterSet> set=nil;
    for(id<MTLCounterSet> s in p->cb.device.counterSets)if([s.name isEqualToString:MTLCommonCounterSetTimestamp]){set=s;break;}
    if(!set)return;
    MTLCounterSampleBufferDescriptor *cfg=[MTLCounterSampleBufferDescriptor new];cfg.counterSet=set;cfg.storageMode=MTLStorageModeShared;cfg.sampleCount=4;
    id<MTLCounterSampleBuffer> samples=[p->cb.device newCounterSampleBufferWithDescriptor:cfg error:nil];if(!samples)return;
    timeSamples++;
    MTLRenderPassSampleBufferAttachmentDescriptor *a=pass.sampleBufferAttachments[0];
    a.sampleBuffer=samples;a.startOfVertexSampleIndex=0;a.endOfVertexSampleIndex=1;a.startOfFragmentSampleIndex=2;a.endOfFragmentSampleIndex=3;
    uint64_t frame=p->frame;unsigned draws=p->draws,moved=p->moved;
    [p->cb addCompletedHandler:^(id<MTLCommandBuffer> cb){
        if(cb.status!=MTLCommandBufferStatusCompleted)return;NSData *data=[samples resolveCounterRange:NSMakeRange(0,4)];
        if(data.length!=4*sizeof(MTLCounterResultTimestamp))return;
        const MTLCounterResultTimestamp *v=data.bytes;uint64_t start=v[0].timestamp,end=v[3].timestamp;
        if(!start || start==MTLCounterErrorValue || end==MTLCounterErrorValue || end<start)return;
        FILE *fp=fopen(timing.fileSystemRepresentation,"a");if(fp){fprintf(fp,"%llu,%u,%u,%llu,%llu\n",(unsigned long long)frame,draws,moved,(unsigned long long)start,(unsigned long long)end);fclose(fp);}
    }];
}
#else
static inline void pjTimeSample(PJReplayEncoder *p,MTLRenderPassDescriptor *pass){}
#endif
static BOOL pjQAIdentity(void){
#if PJDV_NOTE_GEOMETRY_QA
    return getenv("PJDV_QA_UI_RECEIPT")!=NULL;
#else
    return NO;
#endif
}
static void pjFinish(PJReplayEncoder *p){
    if(!p->activeNotes || p->invalid || p->draws<2 || (!p->moved&&!pjQAIdentity()))return;
    if(atomic_load(&pjInFlight)>=4)return; // One serialized renderer submit thread; GPU completions decrement.
    id<MTLTexture> src=p->desc.colorAttachments[0].texture;
    id<MTLTexture> dst=pjNewTarget(p->cb.device,src,YES); if(!dst)return;
    MTLRenderPassDescriptor *d=[p->desc copy]; d.visibilityResultBuffer=nil;
    // Inherit no source-pass query slots. Game counters belong to the original pass only.
    for(unsigned i=0;i<4;i++) if(d.sampleBufferAttachments[i].sampleBuffer)d.sampleBufferAttachments[i].sampleBuffer=nil;
    pjTimeSample(p,d);
    d.colorAttachments[0].texture=dst; d.colorAttachments[0].loadAction=MTLLoadActionClear;
    d.colorAttachments[0].storeAction=MTLStoreActionStore;
    // Full viewport, scissor and magnify shader are validated. Independent depth/stencil
    // attachments preserve PSO formats; the accepted programs disable all depth/stencil access.
    id<MTLTexture> oldDepth=d.depthAttachment.texture,oldStencil=d.stencilAttachment.texture;
    if(oldDepth){ d.depthAttachment.texture=pjNewTarget(p->cb.device,oldDepth,NO); if(!d.depthAttachment.texture)return;
        d.depthAttachment.loadAction=MTLLoadActionDontCare;d.depthAttachment.storeAction=MTLStoreActionDontCare; }
    if(oldStencil){ d.stencilAttachment.texture=oldDepth==oldStencil?d.depthAttachment.texture:pjNewTarget(p->cb.device,oldStencil,NO);if(!d.stencilAttachment.texture)return;
        d.stencilAttachment.loadAction=MTLLoadActionDontCare;d.stencilAttachment.storeAction=MTLStoreActionDontCare; }
    PJEncoder other=[p->cb renderCommandEncoderWithDescriptor:d];if(!other)return;
    atomic_fetch_add(&pjInFlight,1);
    [p->cb addCompletedHandler:^(id<MTLCommandBuffer> completed){atomic_fetch_sub(&pjInFlight,1);}];
    other.label=@"PJDV native note composition";
    for(PJReplayCmd cmd in p->cmds)cmd(other);
    [other endEncoding];
    pjReadback(p->cb,src,dst,p->frame,p->serial,p->draws,p->moved);
    if(p->moved) {
        pthread_mutex_lock(&pjReplayLock);
        if(p->epoch==atomic_load(&pjEpoch)){
            unsigned i=p->frame%4;pjImages[i].frame=p->frame;pjImages[i].serial=p->serial;pjImages[i].texture=dst;atomic_store(&pjLatestPublished,p->frame);
        }
        pthread_mutex_unlock(&pjReplayLock);
    }
}
static PJEncoder pjWrap(PJEncoder e,MTLRenderPassDescriptor *d,id<MTLCommandBuffer> cb,uint64_t frame,uint64_t serial) {
    id<MTLTexture> t=d.colorAttachments[0].texture;
    if(!e || !t || t.width>4096 || t.height>4096 || t.width*t.height>4096u*2160u || !pjRecentNotes(frame) || t.textureType!=MTLTextureType2D || t.sampleCount!=1 || t.pixelFormat!=MTLPixelFormatRGBA8Unorm ||
       d.colorAttachments[0].resolveTexture || d.colorAttachments[0].level || d.colorAttachments[0].slice) return e;
    PJReplayEncoder *p=[PJReplayEncoder new];p->real=e;p->cb=cb;p->desc=[d copy];p->frame=frame;p->serial=serial;p->epoch=atomic_load(&pjEpoch);p->activeNotes=YES;
    p->cmds=[NSMutableArray array]; pjActive=p;return (PJEncoder)p;
}
static BOOL pjCanRecord(PJReplayEncoder *p){
    if(p->invalid)return NO;
    if(p->cmds.count<16384)return YES;
    p->invalid=YES;[p->cmds removeAllObjects];return NO;
}
@implementation PJReplayEncoder
- (id)forwardingTargetForSelector:(SEL)s {
    static unsigned diagnosticCount; if(!invalid && activeNotes && diagnosticCount<12 && pjQAIdentity()){
        diagnosticCount++;fprintf(stderr,"PJDV UI replay skipped selector %s at frame %llu draw %u\n",NSStringFromSelector(s).UTF8String,(unsigned long long)frame,draws);
    }
    invalid=YES;return real;
} // Unknown state still reaches the unmodified original.
// The guest selects final attachment stores after drawing. Preserve these actions on
// the original pass and apply this private pass's own stores to its independent attachments.
- (void)setColorStoreAction:(MTLStoreAction)a atIndex:(NSUInteger)i {
    [real setColorStoreAction:a atIndex:i];if(i || a!=MTLStoreActionStore)invalid=YES;
}
- (void)setDepthStoreAction:(MTLStoreAction)a {[real setDepthStoreAction:a];}
- (void)setStencilStoreAction:(MTLStoreAction)a {[real setStencilStoreAction:a];}
- (void)setLabel:(NSString *)label {real.label=label;}
- (NSString *)label{return real.label;}
- (void)endEncoding {[real endEncoding];pjFinish(self);pjActive=nil;[cmds removeAllObjects];}
#define PJ_CMD(signature,call) - (void)signature { [real call]; if(pjCanRecord(self))[cmds addObject:^(PJEncoder r){[r call];}]; }
PJ_CMD(setRenderPipelineState:(id<MTLRenderPipelineState>)state,setRenderPipelineState:state)
PJ_CMD(setDepthStencilState:(id<MTLDepthStencilState>)state,setDepthStencilState:state)
PJ_CMD(setViewport:(MTLViewport)v,setViewport:v)
PJ_CMD(setScissorRect:(MTLScissorRect)v,setScissorRect:v)
PJ_CMD(setCullMode:(MTLCullMode)v,setCullMode:v)
PJ_CMD(setFrontFacingWinding:(MTLWinding)v,setFrontFacingWinding:v)
PJ_CMD(setTriangleFillMode:(MTLTriangleFillMode)v,setTriangleFillMode:v)
PJ_CMD(setDepthClipMode:(MTLDepthClipMode)v,setDepthClipMode:v)
PJ_CMD(setDepthBias:(float)a slopeScale:(float)b clamp:(float)c,setDepthBias:a slopeScale:b clamp:c)
PJ_CMD(setStencilReferenceValue:(uint32_t)v,setStencilReferenceValue:v)
PJ_CMD(setBlendColorRed:(float)a green:(float)b blue:(float)c alpha:(float)d,setBlendColorRed:a green:b blue:c alpha:d)
PJ_CMD(setFragmentBuffer:(id<MTLBuffer>)b offset:(NSUInteger)o atIndex:(NSUInteger)i,setFragmentBuffer:b offset:o atIndex:i)
PJ_CMD(useResource:(id<MTLResource>)rsc usage:(MTLResourceUsage)u stages:(MTLRenderStages)s,useResource:rsc usage:u stages:s)
PJ_CMD(useResource:(id<MTLResource>)rsc usage:(MTLResourceUsage)u,useResource:rsc usage:u)
- (void)setVisibilityResultMode:(MTLVisibilityResultMode)m offset:(NSUInteger)o { [real setVisibilityResultMode:m offset:o]; }
- (void)setVertexBuffer:(id<MTLBuffer>)b offset:(NSUInteger)o atIndex:(NSUInteger)i {
    [real setVertexBuffer:b offset:o atIndex:i];if(i==16){vbuf=b;vOffset=o;}
    if(pjCanRecord(self))[cmds addObject:^(PJEncoder r){[r setVertexBuffer:b offset:o atIndex:i];}];
}
- (void)drawPrimitives:(MTLPrimitiveType)t vertexStart:(NSUInteger)s vertexCount:(NSUInteger)n {
    [real drawPrimitives:t vertexStart:s vertexCount:n];draws++;
    if(pjCanRecord(self))[cmds addObject:^(PJEncoder r){[r drawPrimitives:t vertexStart:s vertexCount:n];}];
}
- (void)drawPrimitives:(MTLPrimitiveType)t vertexStart:(NSUInteger)s vertexCount:(NSUInteger)n instanceCount:(NSUInteger)i baseInstance:(NSUInteger)b {
    [real drawPrimitives:t vertexStart:s vertexCount:n instanceCount:i baseInstance:b];draws++;
    if(pjCanRecord(self))[cmds addObject:^(PJEncoder r){[r drawPrimitives:t vertexStart:s vertexCount:n instanceCount:i baseInstance:b];}];
}
- (void)drawIndexedPrimitives:(MTLPrimitiveType)t indexCount:(NSUInteger)n indexType:(MTLIndexType)it indexBuffer:(id<MTLBuffer>)ib indexBufferOffset:(NSUInteger)io instanceCount:(NSUInteger)ic baseVertex:(NSInteger)base baseInstance:(NSUInteger)bi {
    [real drawIndexedPrimitives:t indexCount:n indexType:it indexBuffer:ib indexBufferOffset:io instanceCount:ic baseVertex:base baseInstance:bi];
    draws++;if(!pjCanRecord(self))return;
    id<MTLBuffer> original=vbuf, shifted=nil; NSUInteger offset=vOffset;
    NSInteger newBase=base;
    const size_t stride=24, width=it==MTLIndexTypeUInt16?2:4;
    PJDVQuadShift resolver=atomic_load(&pjResolver);
#if PJDV_NOTE_GEOMETRY_QA
    static uint64_t firstReferenceFrame;
    const char *hold=getenv("PJDV_QA_NOTE_REFERENCE");
    if(hold && !strcmp(hold,"1") && activeNotes){
        if(!firstReferenceFrame)firstReferenceFrame=frame;
        if(frame>=firstReferenceFrame && frame-firstReferenceFrame<120) resolver=NULL;
    }
#endif
    BOOL tracing=NO;
#if PJDV_NOTE_GEOMETRY_QA
    static FILE *trace;
    static size_t traceBytes;static const char *traceName;static dispatch_once_t once;
    dispatch_once(&once,^{traceName=getenv("PJDV_QA_UI_QUADS");});
    tracing=traceName && frame%4==0 && traceBytes<32u*1024*1024;
#endif
    // Only CPU-readable chart sprite data may be inspected in this optional experiment.
    if(activeNotes && (resolver || tracing) && geometry && t==MTLPrimitiveTypeTriangle && ic==1 && n && n%6==0 && n<=1536 &&
       vbuf && vbuf.storageMode!=MTLStorageModePrivate && ib.storageMode!=MTLStorageModePrivate && vbuf.contents && ib.contents &&
       io<=ib.length && n<=(ib.length-io)/width && vOffset<=vbuf.length){
        const uint8_t *indexData=(const uint8_t*)ib.contents+io,*vertices=(const uint8_t*)vbuf.contents+vOffset;
        uint32_t indices[1536];NSInteger lo=LONG_MAX,hi=-1;
        for(NSUInteger k=0;k<n;k++){uint32_t index=0;memcpy(&index,indexData+k*width,width);
            int64_t v=(int64_t)base+index;if(v<0||(uint64_t)v>=MIN(vRange,vbuf.length-vOffset)/stride){hi=-1;break;}
            indices[k]=(uint32_t)v;lo=MIN(lo,(NSInteger)v);hi=MAX(hi,(NSInteger)v);}
        if(hi>=lo && hi-lo<1536){
            float shifts[1536][2]={0};uint8_t seen[1536]={0}; unsigned changed=0;BOOL disjoint=YES;
            for(NSUInteger k=0;k<n;k+=6){
                uint32_t distinct[4];unsigned count=0;
                for(unsigned j=0;j<6;j++){uint32_t v=indices[k+j];unsigned i=0;while(i<count&&distinct[i]!=v)i++;
                    if(i==count){if(count==4){count=5;break;}distinct[count++]=v;}}
                if(count!=4){disjoint=NO;break;}
                for(unsigned i=0;i<4;i++){unsigned local=distinct[i]-(uint32_t)lo;if(seen[local]++){disjoint=NO;break;}
                    quad.vertexIndices[i]=distinct[i];memcpy(quad.vertices[i],vertices+distinct[i]*stride,12);
                    memcpy(quad.uv[i],vertices+distinct[i]*stride+16,8);}
                if(!disjoint)break;
                quad.quadIndex=(uint32_t)(k/6);
#if PJDV_NOTE_GEOMETRY_QA
                if(traceName && frame%4==0 && traceBytes<32u*1024*1024){
                    if(!trace)trace=fopen(traceName,"ab");
                    if(trace){traceBytes+=fwrite(&quad,1,sizeof quad,trace);if(quad.quadIndex==0)fflush(trace);}
                }
#endif
                float delta[2]={0,0},perVertex[4][2]={{0}};
                BOOL animated=NO;
                if(resolver && resolver(&quad,1.0/120.0,delta)) {
                    for(unsigned j=0;j<4;j++)memcpy(perVertex[j],delta,sizeof delta);
                    animated=YES;
                } else if(resolver) {
                    animated=pjdv_ring_half(&quad,1.0/120.0,perVertex);
                }
                BOOL finite=YES,nonzero=NO;
                for(unsigned j=0;j<4;j++) {
                    finite &= isfinite(perVertex[j][0]) && isfinite(perVertex[j][1]);
                    nonzero |= perVertex[j][0]!=0 || perVertex[j][1]!=0;
                }
                if(animated && finite && nonzero) {
                    for(unsigned j=0;j<4;j++)memcpy(shifts[distinct[j]-lo],perVertex[j],sizeof delta);
                    changed++;
                }
            }
            if(disjoint&&changed){
                NSUInteger length=(NSUInteger)(hi-lo+1)*stride;
                if(length>2u*1024*1024-scratchBytes){invalid=YES;return;}
                shifted=[cb.device newBufferWithBytes:vertices+lo*stride length:length options:MTLResourceStorageModeShared];
                if(shifted){scratchBytes+=length;uint8_t *v=shifted.contents;for(NSInteger j=0;j<=hi-lo;j++){float pos[2];memcpy(pos,v+j*stride,8);pos[0]+=shifts[j][0];pos[1]+=shifts[j][1];memcpy(v+j*stride,pos,8);}
                    newBase=base-lo;moved+=changed;}
            }
        }
    }
    [cmds addObject:^(PJEncoder r){
        if(shifted)[r setVertexBuffer:shifted offset:0 atIndex:16];
        [r drawIndexedPrimitives:t indexCount:n indexType:it indexBuffer:ib indexBufferOffset:io instanceCount:ic baseVertex:newBase baseInstance:bi];
        if(shifted)[r setVertexBuffer:original offset:offset atIndex:16];
    }];
}
#undef PJ_CMD
@end
