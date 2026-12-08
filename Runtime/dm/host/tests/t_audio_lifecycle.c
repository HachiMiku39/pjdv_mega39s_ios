// Model route loss with two independent output units, then overlap playback and interruptions.
#include <AudioToolbox/AudioToolbox.h>
#include <stdatomic.h>
#include <stdint.h>
#include <assert.h>
static _Atomic int running[2], reject_first, transition_errors, notifications;
static OSStatus test_start(AudioUnit unit) {
    unsigned n = (unsigned)(uintptr_t)unit - 1;
    if (n == 0 && atomic_exchange(&reject_first, 0)) return -1;
    if (atomic_exchange(&running[n], 1)) atomic_fetch_add(&transition_errors, 1);
    return 0;
}
static OSStatus test_stop(AudioUnit unit) {
    unsigned n = (unsigned)(uintptr_t)unit - 1;
    if (!atomic_exchange(&running[n], 0)) atomic_fetch_add(&transition_errors, 1);
    return 0;
}
#define AudioOutputUnitStart test_start
#define AudioOutputUnitStop test_stop
#ifndef PJDV_AUDIO_SOURCE
#define PJDV_AUDIO_SOURCE "../hle_audio.c"
#endif
#include PJDV_AUDIO_SOURCE
#include <time.h>
static char handles[2][64], events[2][64];
static aout *outputs[2];
uint64_t now_ns(void) {
    struct timespec t;
    clock_gettime(CLOCK_MONOTONIC, &t);
    return (uint64_t)t.tv_sec * 1000000000ull + t.tv_nsec;
}
static unsigned index_for(const void *key) {
    assert(key == handles[0] || key == handles[1]);
    return key == handles[1];
}
void *objmap_get(const void *key) { return outputs[index_for(key)]; }
void objmap_put(const void *key, void *value) { outputs[index_for(key)] = value; }
void *objmap_del(const void *key) {
    unsigned n = index_for(key);
    void *value = outputs[n];
    outputs[n] = NULL;
    return value;
}
void *guest_sym(const char *name) { (void)name; return NULL; }
void hle_signal_system_event(void *event) {
    assert(event == events[0] || event == events[1]);
    atomic_fetch_add(&notifications, 1);
}
void hle_bind_system_event(void *event, int autoclear) { (void)event; (void)autoclear; }
static void *interruptions(void *unused) {
    (void)unused;
    for (int i = 0; i < 64; i++) { dm_audio_suspend(1); dm_audio_suspend(0); }
    return NULL;
}
static void *playback(void *unused) {
    (void)unused;
    for (int i = 0; i < 128; i++) { h_au_Stop(handles[0]); h_au_Start(handles[0]); }
    return NULL;
}
static void *rebind(void *unused) {
    (void)unused;
    for (int i = 0; i < 4000; i++) h_au_RegisterEvent(handles[0], events[i % 2]);
    return NULL;
}
int main(void) {
    uint8_t param[16] = {0};
    setenv("DM_AUDIO", "0", 1);
    for (int i = 0; i < 2; i++) {
        assert(h_au_Open(handles[i], events[i], NULL, param) == RES_OK);
        outputs[i]->au = (AudioUnit)(uintptr_t)(i + 1);
        h_au_Start(handles[i]);
    }
    // Exercise the production callback while both ordinary-thread locks are held.
    int16_t pcm[2] = {17, -21}, rendered[2] = {0};
    gbuf buffer;
    h_au_SetBuf(&buffer, pcm, sizeof pcm, sizeof pcm);
    assert(h_au_Append(handles[0], &buffer));
    AudioBufferList bl = {.mNumberBuffers = 1, .mBuffers = {{2, sizeof rendered, rendered}}};
    pthread_mutex_lock(&g_aos_lock);
    pthread_mutex_lock(&outputs[0]->m);
    assert(au_render(outputs[0], NULL, NULL, 0, 1, &bl) == noErr);
    pthread_mutex_unlock(&outputs[0]->m);
    pthread_mutex_unlock(&g_aos_lock);
    assert(!memcmp(pcm, rendered, sizeof pcm) && h_au_Released(handles[0]) == &buffer);

    dm_audio_suspend(1);
    atomic_store(&reject_first, 1);
    dm_audio_suspend(0);
    assert(!atomic_load(&running[0]) && atomic_load(&running[1]));
    dm_audio_suspend(1);
    if (atomic_load(&running[0]) || atomic_load(&running[1])) {
        puts("FAIL: second interruption left a hardware output running");
        return 1;
    }
    dm_audio_suspend(0);
    assert(atomic_load(&running[0]) && atomic_load(&running[1]));
    pthread_t inter, player, binder;
    assert(!pthread_create(&inter, NULL, interruptions, NULL));
    assert(!pthread_create(&player, NULL, playback, NULL));
    assert(!pthread_create(&binder, NULL, rebind, NULL));
    for (int i = 0; i < 4000; i++) notify_release(outputs[0]);
    pthread_join(binder, NULL); pthread_join(player, NULL); pthread_join(inter, NULL);
    for (int i = 0; i < 2; i++) {
        h_au_Stop(handles[i]); outputs[i]->au = NULL; h_au_Close(handles[i]);
    }
    assert(!atomic_load(&running[0]) && !atomic_load(&running[1]));
    assert(!atomic_load(&transition_errors) && atomic_load(&notifications) > 0);
    puts("PASS: partial route restoration; 64 interruption cycles, 128 stop/start cycles, 4000 event rebinds");
    return 0;
}
