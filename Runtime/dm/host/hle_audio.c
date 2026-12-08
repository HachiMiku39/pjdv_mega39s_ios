// nn::audio AudioOut：游戏（FMOD nx 输出层）按块追加 PCM 缓冲，播完由系统放回「已释放」队列并触发事件。
// 宿主：真出声 = CoreAudio AudioUnit（Mac DefaultOutput / iOS RemoteIO）；静音接收端 = 按真实时间消耗缓冲（不出声，节奏与真机一致）。
//       iOS 缺省真出声（产品必须有声音），测试要静音显式 DM_AUDIO=0；Mac 缺省静音接收端（回放 / 闸门不出声），DM_AUDIO=1 真出声。
// AudioOut / AudioOutBuffer / AudioOutParameter 的内容只经下列接口读写，宿主自定内部布局，只写结构体前部。
// nn::audio AudioOut: the game (FMOD nx output layer) appends PCM buffers block by block; once played the system puts them back on the "released" queue and signals the event.
// Host: real audio output = CoreAudio AudioUnit (Mac DefaultOutput / iOS RemoteIO); silent sink = consumes buffers in real time (no sound, pacing matches the real device).
//       iOS defaults to real audio output (the product must have sound), tests that want silence set DM_AUDIO=0 explicitly; Mac defaults to the silent sink (replay / gate checks are silent), DM_AUDIO=1 for real audio output.
// The contents of AudioOut / AudioOutBuffer / AudioOutParameter are read and written only through the interfaces below; the host defines its own internal layout and only writes the front part of the structs.
#include "hle.h"
#include <AudioToolbox/AudioToolbox.h>
#include <TargetConditionals.h>
#include <dispatch/dispatch.h>
#include <stdatomic.h>
#include <unistd.h>

// Native audren serialization flushes source buffers before submitting them.
// Apple CPU-visible guest memory is coherent; Horizon's CTR_EL0/cache loop
// cannot execute in the iOS sandbox. Preserve publication ordering instead.
HLE_FORCE("_ZN2nn2os14FlushDataCacheEPKvm", "Publish coherent audio/source memory without privileged Horizon cache registers", void, h_ar_FlushDataCache, const void *ptr, uint64_t size) {
    (void)ptr;(void)size;atomic_thread_fence(memory_order_seq_cst);
}

enum { FMT_PCM16 = 2, STATE_STARTED = 0, STATE_STOPPED = 1, RATE = 48000 };

typedef struct { void *ptr; uint64_t cap, size; } gbuf;     // 写进客体 AudioOutBuffer 的前 24 字节 | The first 24 bytes written into the guest AudioOutBuffer
#define QMAX 64
#define RELMAX QMAX                    // 已释放最多 = 在途缓冲数（游戏收回缓冲才能再追加），与待播同上限 | Released max = number of in-flight buffers (the game must take a buffer back before it can append again), same limit as pending
typedef enum { SINK_STOPPED, SINK_HARDWARE, SINK_SILENT } audio_sink;
typedef struct {
    pthread_mutex_t m;
    audio_sink sink; // Active buffer consumer, guarded by g_aos_lock.
    void *event;                       // 客体 SystemEvent：有缓冲被释放就触发 | Guest SystemEvent: signaled whenever a buffer is released
    int ch;
    _Atomic int state, pulling;
    gbuf *q[QMAX]; _Atomic uint32_t q_head, q_tail;       // 待播：游戏侧写，出声端读 | Pending: written by the game side, read by the output side
    gbuf *rel[RELMAX]; _Atomic uint32_t rel_head, rel_tail; // 已释放：出声端写，游戏侧读 | Released: written by the output side, read by the game side
    _Atomic uint64_t played_bytes;
    uint64_t pos;                      // 当前块已播字节 | Bytes already played of the current block
    AudioUnit au;
    pthread_t null_th; _Atomic int null_run;
    dispatch_semaphore_t notify_sem;
    pthread_t notify_th; _Atomic int notify_run, notify_pending, notify_armed;
} aout;

// 打开中的输出登记表：前端生命周期（切后台）一次性暂停 / 恢复
// Registry of open outputs: suspended / resumed all at once by the front-end lifecycle (going to background)
#define AOMAX 8
static aout *g_aos[AOMAX];
static void *g_ao_keys[AOMAX];
static pthread_mutex_t g_aos_lock = PTHREAD_MUTEX_INITIALIZER;
static int g_suspended;
static aout *ao(const void *g) { aout *a = objmap_get(g); if (!a) die("AudioOut %p 不是宿主建的", g); return a; }

static void notify_release(aout *a) {
    atomic_store_explicit(&a->notify_pending, 1, memory_order_release);
    if (atomic_exchange_explicit(&a->notify_armed, 1, memory_order_acq_rel) == 0)
        dispatch_semaphore_signal(a->notify_sem);
}

static void *event_notify(void *p) {
    aout *a = p;
    for (;;) {
        dispatch_semaphore_wait(a->notify_sem, DISPATCH_TIME_FOREVER);
        if (atomic_exchange_explicit(&a->notify_pending, 0, memory_order_acq_rel)) {
            pthread_mutex_lock(&a->m);
            if (a->event) hle_signal_system_event(a->event);
            pthread_mutex_unlock(&a->m);
        }
        atomic_store_explicit(&a->notify_armed, 0, memory_order_release);
        if (!atomic_load_explicit(&a->notify_run, memory_order_acquire)) break;
        if (atomic_load_explicit(&a->notify_pending, memory_order_acquire) &&
            atomic_exchange_explicit(&a->notify_armed, 1, memory_order_acq_rel) == 0)
            dispatch_semaphore_signal(a->notify_sem);
    }
    return NULL;
}

// 从待播队列取 n 字节交给出声端；整块播完就挪到已释放并通知普通线程。
// Take n bytes from the pending queue and hand them to the output side; once a whole block has played, move it to released and notify the ordinary thread.
static void pull(aout *a, uint8_t *dst, uint64_t n) {
    // Publish the cursor and ring writes across a handoff from CoreAudio to the
    // silent sink (and back). A late callback must never wait on the new one.
    int idle = 0;
    if (!atomic_compare_exchange_strong_explicit(&a->pulling, &idle, 1, memory_order_acquire, memory_order_relaxed)) {
        memset(dst, 0, n);
        return;
    }
    int released = 0;
    uint32_t qh = atomic_load_explicit(&a->q_head, memory_order_relaxed);
    while (n) {
        uint32_t qt = atomic_load_explicit(&a->q_tail, memory_order_acquire);
        if (qh == qt || atomic_load_explicit(&a->state, memory_order_acquire) != STATE_STARTED) { memset(dst, 0, n); break; }
        gbuf *b = a->q[qh & (QMAX - 1)];
        uint64_t k = b->size - a->pos; if (k > n) k = n;
        memcpy(dst, (uint8_t *)b->ptr + a->pos, k);
        dst += k; n -= k; a->pos += k; atomic_fetch_add_explicit(&a->played_bytes, k, memory_order_relaxed);
        if (a->pos >= b->size) {
            uint32_t rw = atomic_load_explicit(&a->rel_tail, memory_order_relaxed);
            uint32_t rr = atomic_load_explicit(&a->rel_head, memory_order_acquire);
            if (rw - rr == RELMAX) die("AudioOut 已释放队列溢出");
            a->rel[rw & (RELMAX - 1)] = b;
            atomic_store_explicit(&a->rel_tail, rw + 1, memory_order_release);
            qh++;
            atomic_store_explicit(&a->q_head, qh, memory_order_release);
            a->pos = 0; released = 1;
        }
    }
    if (released) notify_release(a);
    atomic_store_explicit(&a->pulling, 0, memory_order_release);
}

static _Atomic uint64_t g_render_calls;   // 声卡回调累计（生命周期验证：恢复后须继续增长） | Cumulative sound card callbacks (lifecycle verification: must keep growing after resume)
uint64_t dm_audio_render_calls(void) { return atomic_load_explicit(&g_render_calls, memory_order_relaxed); }
static OSStatus au_render(void *ctx, AudioUnitRenderActionFlags *f, const AudioTimeStamp *ts, UInt32 bus, UInt32 frames, AudioBufferList *bl) {
    (void)f; (void)ts; (void)bus; (void)frames;
    aout *a = ctx;
    atomic_fetch_add_explicit(&g_render_calls, 1, memory_order_relaxed);
    pull(a, bl->mBuffers[0].mData, bl->mBuffers[0].mDataByteSize);
    return noErr;
}
static void au_open(aout *a) {
    AudioComponentDescription d = {.componentType = kAudioUnitType_Output,
#if TARGET_OS_IPHONE
                                   .componentSubType = kAudioUnitSubType_RemoteIO,
#else
                                   .componentSubType = kAudioUnitSubType_DefaultOutput,
#endif
                                   .componentManufacturer = kAudioUnitManufacturer_Apple};
    AudioComponent c = AudioComponentFindNext(NULL, &d);
    if (!c || AudioComponentInstanceNew(c, &a->au)) die("AudioUnit 建不出来");
    AudioStreamBasicDescription f = {.mSampleRate = RATE, .mFormatID = kAudioFormatLinearPCM,
                                     .mFormatFlags = kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked,
                                     .mBytesPerPacket = 2u * a->ch, .mFramesPerPacket = 1, .mBytesPerFrame = 2u * a->ch,
                                     .mChannelsPerFrame = (UInt32)a->ch, .mBitsPerChannel = 16};
    AURenderCallbackStruct cb = {au_render, a};
    if (AudioUnitSetProperty(a->au, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 0, &f, sizeof f) ||
        AudioUnitSetProperty(a->au, kAudioUnitProperty_SetRenderCallback, kAudioUnitScope_Input, 0, &cb, sizeof cb) ||
        AudioUnitInitialize(a->au)) die("AudioUnit 设置失败");
}
// 静音接收端：每 5 ms 按 48 kHz 实时消耗
// Silent sink: consumes in real time at 48 kHz every 5 ms
static void *null_sink(void *p) {
    aout *a = p; uint8_t scratch[RATE / 200 * 2 * 8];
    uint64_t bytes = (uint64_t)RATE / 200 * 2 * a->ch, t = now_ns();
    while (atomic_load_explicit(&a->null_run, memory_order_acquire)) {
        t += 5000000; uint64_t now = now_ns(); if (t > now) usleep((useconds_t)((t - now) / 1000));
        pull(a, scratch, bytes);
    }
    return NULL;
}
// Called with g_aos_lock held. Only one sink may consume the SPSC ring.
static void set_audio_sink(aout *a, audio_sink desired) {
    if (a->sink == desired) return;
    if (a->sink == SINK_HARDWARE) {
        OSStatus status = AudioOutputUnitStop(a->au);
        if (status) {
            LOG("AudioUnit stop returned %d, deferring sink handoff", (int)status);
            return;
        }
    } else if (a->sink == SINK_SILENT) {
        atomic_store_explicit(&a->null_run, 0, memory_order_release);
        pthread_join(a->null_th, NULL);
    }
    a->sink = SINK_STOPPED;
    if (desired == SINK_STOPPED) return;
    if (desired == SINK_HARDWARE) {
        OSStatus status = AudioOutputUnitStart(a->au);
        if (!status) {
            a->sink = SINK_HARDWARE;
            return;
        }
        LOG("AudioUnit is unavailable (%d), continuing with silent output", (int)status);
    }
    atomic_store_explicit(&a->null_run, 1, memory_order_release);
    if (pthread_create(&a->null_th, NULL, null_sink, a)) die("Could not start the silent audio sink");
    a->sink = SINK_SILENT;
}
static int real_audio(void) { const char *e = getenv("DM_AUDIO"); return e ? atoi(e) != 0 : TARGET_OS_IPHONE; }

// AudioOutParameter = { int32 sampleRate; uint16 channelCount; uint16 _r; ... }，0 = 系统默认（48 kHz / 2 声道）
// AudioOutParameter = { int32 sampleRate; uint16 channelCount; uint16 _r; ... }, 0 = system default (48 kHz / 2 channels)
HLE_FORCE("_ZN2nn5audio27InitializeAudioOutParameterEPNS0_17AudioOutParameterE", "音频输出参数默认值", void, h_au_InitParam, uint8_t *p) { memset(p, 0, 8); }
// AudioOutInfo = { char name[256] }
HLE_FORCE("_ZN2nn5audio13ListAudioOutsEPNS0_12AudioOutInfoEi", "音频输出设备列表；宿主 1 个", int, h_au_List, char *info, int n) {
    if (n < 1) return 0;
    memset(info, 0, 256); strcpy(info, "DeviceOut"); return 1;
}
HLE_FORCE("_ZN2nn5audio12OpenAudioOutEPNS0_8AudioOutEPNS_2os11SystemEventEPKcRKNS0_17AudioOutParameterE", "连 audout 服务；宿主 AudioUnit / 静音接收端",
          Result, h_au_Open, void *g, void *ev, const char *name, const uint8_t *param) {
    int ch = *(const uint16_t *)(param + 4); int rate = *(const int32_t *)param;
    if (!ch) ch = 2;
    if (ch < 1 || ch > 8) die("AudioOut channel count %d exceeds host support", ch);
    if (rate && rate != RATE) die("AudioOut 采样率 %d 不支持（只做 48 kHz）", rate);
    aout *a = calloc(1, sizeof *a);
    pthread_mutex_init(&a->m, NULL); a->event = ev; a->ch = ch;
    atomic_init(&a->state, STATE_STOPPED);
    atomic_init(&a->pulling, 0);
    atomic_init(&a->q_head, 0); atomic_init(&a->q_tail, 0);
    atomic_init(&a->rel_head, 0); atomic_init(&a->rel_tail, 0);
    atomic_init(&a->null_run, 0); atomic_init(&a->notify_run, 1);
    atomic_init(&a->notify_pending, 0); atomic_init(&a->notify_armed, 0);
    a->notify_sem = dispatch_semaphore_create(0);
    pthread_create(&a->notify_th, NULL, event_notify, a);
    if (ev) hle_bind_system_event(ev, 1);   // 缓冲释放事件：客体线程上绑内核事件（自动清除），之后由音频线程触发 | Buffer release event: bind a kernel event on the guest thread (auto-clear), afterwards signaled by the audio thread
    if (real_audio()) au_open(a);
    pthread_mutex_lock(&g_aos_lock);
    objmap_put(g, a);
    int slot = -1; for (int i = 0; i < AOMAX; i++) if (!g_aos[i]) { slot = i; break; }
    if (slot < 0) die("AudioOut 同时打开超过 %d 个", AOMAX);
    g_aos[slot] = a;g_ao_keys[slot]=g;
    pthread_mutex_unlock(&g_aos_lock);
    LOG("audio::OpenAudioOut %s 声道 %d %s", name ? name : "(默认)", ch, real_audio() ? "真出声" : "静音接收端");
    return RES_OK;
}
HLE_FORCE("_ZN2nn5audio12OpenAudioOutEPNS0_8AudioOutEPKcRKNS0_17AudioOutParameterE", "M39 AudioOut overload without release event", Result, h_au_OpenSimple, void *g, const char *name, const uint8_t *param) {
    return h_au_Open(g, NULL, name, param);
}
HLE_FORCE("_ZN2nn5audio19OpenDefaultAudioOutEPNS0_8AudioOutERKNS0_17AudioOutParameterE", "Default host AudioOut", Result, h_au_OpenDefault, void *g, const uint8_t *param) {
    return h_au_Open(g, NULL, NULL, param);
}
HLE_FORCE("_ZN2nn5audio19RegisterBufferEventEPNS0_8AudioOutEPNS_2os11SystemEventE", "Bind AudioOut release notification", Result, h_au_RegisterEvent, void *g, void *ev) {
    aout *a = ao(g); hle_bind_system_event(ev, 1);
    pthread_mutex_lock(&a->m); a->event = ev; pthread_mutex_unlock(&a->m);
    return RES_OK;
}
HLE_FORCE("_ZN2nn5audio28GetAudioOutPlayedSampleCountEPKNS0_8AudioOutE", "Frames actually consumed by host AudioOut", uint64_t, h_au_PlayedSamples, const void *g) {
    aout *a = ao(g); return atomic_load_explicit(&a->played_bytes, memory_order_relaxed)/(2u*a->ch);
}
HLE_FORCE("_ZN2nn5audio13StartAudioOutEPNS0_8AudioOutE", "开始播放", Result, h_au_Start, void *g) {
    pthread_mutex_lock(&g_aos_lock);
    aout *a = ao(g);
    atomic_store_explicit(&a->state, STATE_STARTED, memory_order_release);
    set_audio_sink(a, a->au && !g_suspended ? SINK_HARDWARE : SINK_SILENT);
    pthread_mutex_unlock(&g_aos_lock);
    return RES_OK;
}
HLE_FORCE("_ZN2nn5audio12StopAudioOutEPNS0_8AudioOutE", "停止播放", void, h_au_Stop, void *g) {
    pthread_mutex_lock(&g_aos_lock);
    aout *a = ao(g);
    atomic_store_explicit(&a->state, STATE_STOPPED, memory_order_release);
    set_audio_sink(a, SINK_STOPPED);
    pthread_mutex_unlock(&g_aos_lock);
}
HLE_FORCE("_ZN2nn5audio13CloseAudioOutEPNS0_8AudioOutE", "关闭音频输出", void, h_au_Close, void *g) {
    pthread_mutex_lock(&g_aos_lock);
    aout *a = ao(g);
    atomic_store_explicit(&a->state, STATE_STOPPED, memory_order_release);
    set_audio_sink(a, SINK_STOPPED);
    objmap_del(g);
    for (int i = 0; i < AOMAX; i++) if (g_aos[i] == a) {g_aos[i] = NULL;g_ao_keys[i]=NULL;}
    pthread_mutex_unlock(&g_aos_lock);
    atomic_store_explicit(&a->notify_run, 0, memory_order_release);
    dispatch_semaphore_signal(a->notify_sem);
    pthread_join(a->notify_th, NULL);
    if (a->au) { AudioUnitUninitialize(a->au); AudioComponentInstanceDispose(a->au); }
    dispatch_release(a->notify_sem);
    pthread_mutex_destroy(&a->m); free(a);
}
HLE_FORCE("_ZN2nn5audio16GetAudioOutStateEPKNS0_8AudioOutE", "播放状态", int, h_au_State, const void *g) { return atomic_load_explicit(&ao(g)->state, memory_order_acquire); }
HLE_FORCE("_ZN2nn5audio21GetAudioOutSampleRateEPKNS0_8AudioOutE", "采样率", int, h_au_Rate, const void *g) { (void)ao(g); return RATE; }
HLE_FORCE("_ZN2nn5audio23GetAudioOutChannelCountEPKNS0_8AudioOutE", "声道数", int, h_au_Ch, const void *g) { return ao(g)->ch; }
HLE_FORCE("_ZN2nn5audio23GetAudioOutSampleFormatEPKNS0_8AudioOutE", "采样格式；只做 PCM16", int, h_au_Fmt, const void *g) { (void)ao(g); return FMT_PCM16; }

HLE_FORCE("_ZN2nn5audio21SetAudioOutBufferInfoEPNS0_14AudioOutBufferEPvmm", "缓冲描述；写进客体结构体前 24 字节", void, h_au_SetBuf, gbuf *b, void *p, uint64_t cap, uint64_t size) {
    b->ptr = p; b->cap = cap; b->size = size;
}
HLE_FORCE("_ZN2nn5audio28GetAudioOutBufferDataPointerEPKNS0_14AudioOutBufferE", "缓冲数据指针", void *, h_au_BufPtr, const gbuf *b) { return b->ptr; }
HLE_FORCE("_ZN2nn5audio25GetAudioOutBufferDataSizeEPKNS0_14AudioOutBufferE", "缓冲数据大小", uint64_t, h_au_BufSize, const gbuf *b) { return b->size; }
static FILE *audio_dump;
static pthread_once_t audio_dump_once = PTHREAD_ONCE_INIT;
static void open_audio_dump(void) {
    const char *path = getenv("DM_AUDIO_DUMP");
    if (path && !(audio_dump = fopen(path, "wb"))) LOG("Cannot open DM_AUDIO_DUMP %s", path);
}
HLE_FORCE("_ZN2nn5audio20AppendAudioOutBufferEPNS0_8AudioOutEPNS0_14AudioOutBufferE", "追加待播缓冲", unsigned, h_au_Append, void *g, gbuf *b) {
    aout *a = ao(g);
    // 诊断开关 DM_AUDIO_DUMP=<文件>：游戏追加的每块 PCM 原样续写（16 位、48 kHz、声道数见 OpenAudioOut 日志，常见 6）。判「某个音播没播」用：
    // 拿原版音频对它做互相关（一档掉落音就这么验的）。只在设了变量时打开文件，没设时这里只多一次已缓存的判断
    // Diagnostic switch DM_AUDIO_DUMP=<file>: every PCM block the game appends is written out as is (16-bit, 48 kHz, channel count per the OpenAudioOut log, usually 6). Used to judge "did a given sound play or not":
    // cross-correlate the original game's audio against it (this is how the tier-one drop sound was verified). The file is opened only when the variable is set; when unset this costs only one extra cached check
    pthread_once(&audio_dump_once, open_audio_dump);
    if (audio_dump && b && b->ptr && b->size) fwrite(b->ptr, 1, (size_t)b->size, audio_dump);
    pthread_mutex_lock(&a->m);
    uint32_t qt = atomic_load_explicit(&a->q_tail, memory_order_relaxed);
    uint32_t qh = atomic_load_explicit(&a->q_head, memory_order_acquire);
    int ok = qt - qh < QMAX;
    if (ok) { a->q[qt & (QMAX - 1)] = b; atomic_store_explicit(&a->q_tail, qt + 1, memory_order_release); }
    pthread_mutex_unlock(&a->m);
    return ok;      // bool：队列满时 false（真机同样有上限） | bool: false when the queue is full (the real device has a limit too)
}
HLE_FORCE("_ZN2nn5audio25GetReleasedAudioOutBufferEPNS0_8AudioOutE", "取已播完的缓冲；没有则 NULL", gbuf *, h_au_Released, void *g) {
    aout *a = ao(g); gbuf *b = NULL;
    pthread_mutex_lock(&a->m);
    uint32_t rr = atomic_load_explicit(&a->rel_head, memory_order_relaxed);
    uint32_t rw = atomic_load_explicit(&a->rel_tail, memory_order_acquire);
    if (rr != rw) { b = a->rel[rr & (RELMAX - 1)]; atomic_store_explicit(&a->rel_head, rr + 1, memory_order_release); }
    pthread_mutex_unlock(&a->m);
    return b;
}

// 前端生命周期 / 音频会话打断：暂停真出声，期间由静音接收端接手按实时消耗（节奏不断）；恢复时切回 AudioUnit。
// 前端在 切后台 / 打断开始 时调 1，回前台 / 打断结束（shouldResume）时调 0。
// Front-end lifecycle / audio session interruption: suspend real audio output, with the silent sink taking over real-time consumption meanwhile (pacing unbroken); switch back to the AudioUnit on resume.
// The front end calls with 1 on going to background / interruption began, and with 0 on returning to foreground / interruption ended (shouldResume).
void dm_audio_suspend(int on) {
    pthread_mutex_lock(&g_aos_lock);
    g_suspended = !!on;
    for (int i = 0; i < AOMAX; i++) {
        aout *a = g_aos[i];
        if (a && a->au && atomic_load_explicit(&a->state, memory_order_acquire) == STATE_STARTED)
            set_audio_sink(a, on ? SINK_SILENT : SINK_HARDWARE);
    }
    pthread_mutex_unlock(&g_aos_lock);
}

// Native SDK graph serialization, host voice DSP, hardware-paced status updates.
typedef struct { void **vtable; uint64_t magic; void *event; uint64_t period_ns; _Atomic int started; uint32_t params[15]; uint64_t updates; void *audio_state; } renderer_probe;
static renderer_probe *g_renderers[8];
#define RENDERER_PROBE_MAGIC 0x504a445641554450ull
static renderer_probe *renderer_probe_get(uint64_t first, uint64_t second) {
    (void)second;
    renderer_probe *p = (renderer_probe *)(uintptr_t)first;
    if (!p || p->magic != RENDERER_PROBE_MAGIC) die("AudioRenderer handle invalid");
    return p;
}
#include "pjdv_audio_renderer.inc"
HLE_FORCE("_ZN2nn5audio30GetAudioRendererWorkBufferSizeERKNS0_22AudioRendererParameterE", "Host renderer service state; native SDK config sizing remains intact", int64_t, h_ar_WorkSize, const uint8_t *param) {
    (void)param;
    return 0x100000; // service state is host-owned; SDK config allocation remains native
}
HLE_FORCE("_ZN2nn5audio17OpenAudioRendererEPNS0_19AudioRendererHandleEPNS_2os11SystemEventERKNS0_22AudioRendererParameterEPvm", "Native audren packets to host voice mixing and CoreAudio", Result, h_ar_OpenProbe, uint64_t *handle, void *event, const uint8_t *param, void *work, uint64_t size) {
    (void)work;
    uint32_t rate, count; memcpy(&rate,param,4); memcpy(&count,param+4,4);
    if (!rate || !count || count > rate || size < 0x100000) die("Invalid AudioRenderer diagnostic parameters");
    renderer_probe *p = calloc(1,sizeof *p); p->magic = RENDERER_PROBE_MAGIC;
    memcpy(p->params,param,sizeof p->params);
    static void *vtable[12];vtable[8]=(void *)pjdv_renderer_packet;p->vtable=vtable;
    p->period_ns = (uint64_t)count*1000000000ull/rate; p->event = event;
    pjdv_renderer_init(p);
    int slot=0;while(slot<8 && g_renderers[slot])slot++;if(slot==8)die("Renderer session limit");g_renderers[slot]=p;
    handle[0]=(uint64_t)(uintptr_t)p;handle[1]=0;
    LOG("PJDV AudioRenderer: native config, host voice DSP, %u Hz stereo, %u samples/update, hardware-paced completion",rate,count);
    return RES_OK;
}
HLE_FORCE("_ZN2nn5audio18StartAudioRendererENS0_19AudioRendererHandleE", "Start hardware audio playback", Result, h_ar_StartProbe, uint64_t first, uint64_t second) {
    renderer_probe *p=renderer_probe_get(first,second);atomic_store(&p->started,1);pjdv_renderer_start(p);return RES_OK;
}
HLE_FORCE("_ZN2nn5audio17StopAudioRendererENS0_19AudioRendererHandleE", "Stop hardware audio playback", Result, h_ar_StopProbe, uint64_t first, uint64_t second) {
    renderer_probe *p=renderer_probe_get(first,second);atomic_store(&p->started,0);pjdv_renderer_stop(p);return RES_OK;
}
HLE_FORCE("_ZN2nn5audio18CloseAudioRendererENS0_19AudioRendererHandleE", "Close renderer DSP and CoreAudio", void, h_ar_CloseProbe, uint64_t first, uint64_t second) {
    renderer_probe *p=renderer_probe_get(first,second);
    for(int i=0;i<8;i++)if(g_renderers[i]==p)g_renderers[i]=NULL;
    pjdv_renderer_close(p);p->magic=0;free(p);
}
HLE_FORCE("_ZN2nn5audio26RequestUpdateAudioRendererENS0_19AudioRendererHandleEPKNS0_19AudioRendererConfigE", "Preserve native graph serialization and return consumed voice statuses", Result, h_ar_UpdateProbe, uint64_t first, uint64_t second, const void *config) {
    renderer_probe_get(first,second);
    static Result (*native)(uint64_t,uint64_t,const void *);
    if(!native)native=guest_sym("_ZN2nn5audio26RequestUpdateAudioRendererENS0_19AudioRendererHandleEPKNS0_19AudioRendererConfigE");
    if(!native)die("Native AudioRenderer config serializer unavailable");
    Result r=native(first,second,config);
    if(r)die("Native AudioRenderer update failed 0x%x",r);
    return r;
}

// Call only after every guest execution scope is quiescent. Close joins the
// audio notifier/null sink and disposes the AudioUnit, not just a mute switch.
void pjdv_audio_session_end(void) {
    for(int i=0;i<8;i++)if(g_renderers[i])h_ar_CloseProbe((uintptr_t)g_renderers[i],0);
    for(int i=0;i<AOMAX;i++)if(g_ao_keys[i])h_au_Close(g_ao_keys[i]);
    pthread_mutex_lock(&g_aos_lock);
    g_suspended = 0;
    pthread_mutex_unlock(&g_aos_lock);
    LOG("PJDV session audio released: renderers=0 outputs=0");
}
