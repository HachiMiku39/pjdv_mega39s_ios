#ifndef PJDV_HID_SOURCE
#define PJDV_HID_SOURCE "../Runtime/dm/host/hle_hid.c"
#endif
#include PJDV_HID_SOURCE
// Normal play only. Tests/SongBenchmark/guest-input-test.c links the full
// benchmark controller and verifies exclusive input and the hand-off.
int pjdv_bench_active(void) { return 0; }
int pjdv_bench_owns_session(void) { return 0; }
uint64_t dm_nvn_frame_count(void) { abort(); }
uint64_t pjdv_bench_pad(uint64_t frame) { (void)frame; abort(); }
void dm_touch_reset(void) { abort(); }
static int mode;
module_t *module_of(const void *p){(void)p;return NULL;}
void pjdv_host_vibration_send(int32_t side,float low,float low_hz,float high,float high_hz){(void)side;(void)low;(void)low_hz;(void)high;(void)high_hz;}
void pjdv_profile_input_poll(void *caller){(void)caller;}
int dm_opmode(void){return mode;}
uint64_t now_ns(void){return 1000000000;}
uint64_t guest_ns(void){return now_ns();}
int touch_fill(void *out,uint64_t t){(void)out;(void)t;return 0;}
int touch_fill_capacity(void *out,unsigned n,uint64_t t){(void)out;(void)n;(void)t;return 0;}
#define CHECK(x) do{if(!(x)){fprintf(stderr,"Npad failure line %d: %s\n",__LINE__,#x);return 1;}}while(0)
enum { reader_count = 4, samples_per_reader = 4096 };
typedef struct { int64_t ids[samples_per_reader]; } poll_result;
static void *poll_full_key(void *opaque) {
    poll_result *result = opaque;
    const uint32_t player = 0;
    for (int i = 0; i < samples_per_reader; i++) {
        NpadState snapshot;
        h_hid_GetFullKey(&snapshot, &player);
        result->ids[i] = snapshot.sampling;
    }
    return NULL;
}

static int verify_concurrent_sample_ids(void) {
    poll_result results[reader_count];
    pthread_t readers[reader_count];
    unsigned char seen[reader_count * samples_per_reader] = {0};
    const int64_t first = dm_input_samples() + 1;
    for (int i = 0; i < reader_count; i++)
        CHECK(pthread_create(&readers[i], NULL, poll_full_key, &results[i]) == 0);
    for (int i = 0; i < reader_count; i++)
        CHECK(pthread_join(readers[i], NULL) == 0);
    for (int i = 0; i < reader_count; i++) {
        for (int j = 0; j < samples_per_reader; j++) {
            const int64_t slot = results[i].ids[j] - first;
            CHECK(slot >= 0 && slot < (int64_t)sizeof(seen) && !seen[slot]);
            seen[slot] = 1;
        }
    }
    return 0;
}

int main(void){
 uint32_t handheld=0x20,player=0;NpadState state;
 h_hid_SetIds(&handheld,1);
 CHECK(h_hid_GetStyle(&handheld)==STYLE_HANDHELD);
 dm_pad_set(1,0,0,0,0);dm_pad_set(0,0,0,0,0);
 h_hid_GetFullKey(&state,&player);CHECK(state.buttons==0 && state.attributes==0);
 h_hid_GetHandheld(&state,&handheld);CHECK(state.buttons==1 && state.attributes==0x3f);
 int64_t first=state.sampling;
 h_hid_GetHandheld(&state,&handheld);CHECK(state.buttons==0 && state.sampling>first);
 uint32_t requested[]={0,1,2,3};h_hid_SetIds(requested,4);
 CHECK(h_hid_GetStyle(&player)==STYLE_FULLKEY && h_hid_GetStyle(&handheld)==STYLE_HANDHELD);
 dm_pad_set(2,0,0,0,0);dm_pad_set(0,0,0,0,0);
 h_hid_GetJoyDual(&state,&player);CHECK(state.buttons==0 && state.attributes==0);
 h_hid_GetFullKey(&state,&player);CHECK(state.buttons==2 && state.attributes==ATTR_CONNECTED);
 h_hid_GetFullKey(&state,&player);CHECK(state.buttons==0);
 // Touch Play selects the handheld (0x20) input object even when the host
 // uses the original docked graphics profile. Its connection gates scoring,
 // separately from the touch samples that animate the on-screen lanes.
 mode=1;
 uint32_t both[]={0,0x20};h_hid_SetIds(both,2);
 CHECK(h_hid_GetStyle(&player)==STYLE_FULLKEY);
 CHECK(h_hid_GetStyle(&handheld)==STYLE_HANDHELD);
 dm_pad_set(1,0,0,0,0);
 h_hid_GetHandheld(&state,&handheld);CHECK(state.buttons==1 && state.attributes==0x3f);
 h_hid_GetFullKey(&state,&player);CHECK(state.buttons==1 && state.attributes==ATTR_CONNECTED);
 dm_pad_set(0,0,0,0,0);
 h_hid_GetHandheld(&state,&handheld);CHECK(state.buttons==0 && state.attributes==0x3f);
 h_hid_SetStyles(STYLE_FULLKEY);
 CHECK(h_hid_GetStyle(&handheld)==0);
 h_hid_GetHandheld(&state,&handheld);CHECK(state.buttons==0 && state.attributes==0);
 h_hid_SetStyles(7);h_hid_SetIds(requested,4);
 CHECK(h_hid_GetStyle(&handheld)==STYLE_HANDHELD); // integrated Touch Play device
 h_hid_GetHandheld(&state,&handheld);CHECK(state.attributes==0x3f);
 h_hid_SetIds(NULL,0);CHECK(h_hid_GetStyle(&handheld)==0 && h_hid_GetStyle(&player)==0);
 h_hid_SetIds(requested,4);
 CHECK(h_hid_GetStyle(&player)==STYLE_FULLKEY);
 h_hid_SetStyles(STYLE_FULLKEY);CHECK(h_hid_GetStyle(&player)==STYLE_FULLKEY);
 dm_pad_set(1ull<<6,0,0,0,0);
 h_hid_GetFullKey(&state,&player);CHECK(state.buttons==(1ull<<6) && state.attributes==ATTR_CONNECTED);
 dm_pad_set(0,0,0,0,0);
 h_hid_SetStyles(STYLE_JOYDUAL);CHECK(h_hid_GetStyle(&player)==STYLE_JOYDUAL);
 h_hid_GetJoyDual(&state,&player);CHECK(state.attributes==0x15);
 h_hid_SetStyles(STYLE_FULLKEY|STYLE_JOYDUAL);CHECK(h_hid_GetStyle(&player)==STYLE_FULLKEY);
 h_hid_SetStyles(0);CHECK(h_hid_GetStyle(&player)==0);
 h_hid_GetJoyDual(&state,&player);CHECK(state.buttons==0 && state.attributes==0);
 uint32_t other=1;CHECK(h_hid_GetStyle(&other)==0);
 h_hid_SetStyles(STYLE_FULLKEY);CHECK(h_hid_GetStyle(&player)==STYLE_FULLKEY);
 CHECK(verify_concurrent_sample_ids() == 0);
 puts("Npad contract passed: ABI, handheld side connections, requested IDs/styles, docked-quality integrated Touch Play, full-key and paired-controller fallback, invalid-style/empty-ID isolation, short-tap latch and release");return 0;
}
