#import <QuartzCore/CAMetalLayer.h>
#import <TargetConditionals.h>
static CAMetalLayer *gameLayer;
void pjdv_attach_metal_layer(void *layer){gameLayer=(__bridge CAMetalLayer *)layer;}
void *front_metal_layer(void){return (__bridge void *)gameLayer;}

#include <stdatomic.h>
static _Atomic int graphicsActive;
static _Atomic int nativeFPS = 60;
int pjdv_native_fps_target(void){ return atomic_load(&nativeFPS); }
void pjdv_set_native_fps(int value){ atomic_store(&nativeFPS, value==30 || value==120 ? value : 60); }
extern void pjdv_monitor_reset(void);
void pjdv_begin_game_graphics(void){if(!atomic_exchange(&graphicsActive,1))pjdv_monitor_reset();}
int pjdv_game_graphics_active(void){return atomic_load(&graphicsActive);}

void pjdv_end_game_graphics(void){atomic_store(&graphicsActive,0);gameLayer=nil;}

// Older renderers can open the same launcher. Offer the chart experiment only
// when the backend supplies both an independent sprite image and the chart clock.
extern int pjdv_note_ui_supported(void) __attribute__((weak_import));
extern void pjdv_set_note_ui_active(int) __attribute__((weak_import));
int pjdv_has_note_ui_backend(void) {
#if TARGET_OS_SIMULATOR
    return 0;
#else
    return pjdv_note_ui_supported && pjdv_set_note_ui_active && pjdv_note_ui_supported();
#endif
}
void pjdv_request_note_ui(int enabled) {
    if (pjdv_set_note_ui_active) pjdv_set_note_ui_active(enabled);
}
