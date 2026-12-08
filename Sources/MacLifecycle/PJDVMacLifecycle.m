#import <AppKit/AppKit.h>
#import "PJDVWindowGeometry.h"
#import <Sparkle/Sparkle.h>
#import <CoreGraphics/CoreGraphics.h>
#import <IOKit/IOKitLib.h>
#import <IOKit/graphics/IOGraphicsTypes.h>
@protocol PJDVMacHardware
+ (NSDictionary *)hardwareSnapshot;
@end
@protocol PJDVMacDisplay
+ (NSDictionary *)displaySnapshot;
+ (NSDictionary *)displaySnapshotForSystemFrame:(CGRect)frame;
+ (void)configureLaunchWindow;
+ (BOOL)isGameForegroundForSystemFrame:(CGRect)frame;
+ (NSString *)windowSizePreset;
+ (void)selectWindowSizePreset:(NSString *)preset;
@end
@protocol PJDVMacTermination
+ (void)terminateApplication;
@end
@protocol PJDVMacUpdates
+ (BOOL)startUpdaterWithInstallPermission:(BOOL (^)(void))permission;
+ (BOOL)checkForUpdates;
@end
@protocol PJDVMacFileSelection
+ (void)chooseLocalItemWithTitle:(NSString *)title directory:(BOOL)directory
                     completion:(void (^)(NSURL * _Nullable))completion;
@end
@interface PJDVMacLifecycle : NSObject <PJDVMacTermination, PJDVMacFileSelection, PJDVMacHardware, PJDVMacDisplay, PJDVMacUpdates>
+ (void)terminateApplication;
@end

// All callbacks from SPUUpdater and the launcher are on the main thread.
@interface PJDVUpdateSession : NSObject <SPUUpdaterDelegate>
@property (copy) BOOL (^permission)(void);
@property (strong) SPUStandardUpdaterController *controller;
@end

@implementation PJDVUpdateSession
- (BOOL)allowUpdateWithError:(NSError **)error {
    if (self.permission && self.permission()) return YES;
    if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:NSUserCancelledError userInfo:nil];
    return NO;
}
- (BOOL)updater:(SPUUpdater *)updater mayPerformUpdateCheck:(SPUUpdateCheck)check error:(NSError **)error {
    return [self allowUpdateWithError:error];
}
- (BOOL)updater:(SPUUpdater *)updater shouldProceedWithUpdate:(SUAppcastItem *)item
    updateCheck:(SPUUpdateCheck)check error:(NSError **)error {
    return [self allowUpdateWithError:error];
}
- (BOOL)updaterShouldRelaunchApplication:(SPUUpdater *)updater {
    // Sparkle rechecks this immediately before it instructs its installer to quit the app.
    return [self allowUpdateWithError:NULL];
}
@end
static PJDVUpdateSession *updateSession;

static BOOL PJDVIsDocumentWindow(NSWindow *window) {
    return window && window.screen && ![window isKindOfClass:NSPanel.class] &&
        !window.parentWindow && !window.sheetParent && window.level == NSNormalWindowLevel &&
        (window.styleMask & NSWindowStyleMaskResizable);
}

static NSSize PJDVCommonLimit(NSSize a, NSSize b) {
    return NSMakeSize(MIN(a.width, b.width), MIN(a.height, b.height));
}

static NSSize PJDVUnknownDisplayLimit(NSSize desktop) {
    NSSize conservative = desktop.height > desktop.width ? NSMakeSize(720, 1280) : NSMakeSize(1280, 720);
    return desktop.width > 0 && desktop.height > 0 ? PJDVCommonLimit(conservative, desktop) : conservative;
}

static NSSize PJDVPanelLimit(CGDirectDisplayID display, NSSize logicalSize, BOOL *hasNative) {
    if (hasNative) *hasNative = NO;
    // Other Retina modes can render *above* the physical panel (supersampling).
    // Only modes identified as native by the display driver describe the panel.
    NSDictionary *options = @{(__bridge NSString *)kCGDisplayShowDuplicateLowResolutionModes: @YES};
    NSArray *modes = CFBridgingRelease(CGDisplayCopyAllDisplayModes(display, (__bridge CFDictionaryRef)options));
    BOOL quarterTurn = lround(CGDisplayRotation(display) / 90.0) % 2 != 0;
    NSSize limit = NSZeroSize;
    NSSize smallestMode = NSZeroSize;
    for (id object in modes) {
        CGDisplayModeRef mode = (__bridge CGDisplayModeRef)object;
        uint32_t flags = CGDisplayModeGetIOFlags(mode);
        if (!(flags & (kDisplayModeNativeFlag | kDisplayModeValidFlag))) continue;
        NSSize size = NSMakeSize(CGDisplayModeGetPixelWidth(mode), CGDisplayModeGetPixelHeight(mode));
        if (size.width <= 0 || size.height <= 0) continue;
        // Some drivers expose already-rotated modes. Orient the output once.
        if (quarterTurn && (logicalSize.width == logicalSize.height ||
            ((logicalSize.height > logicalSize.width) != (size.height > size.width)))) {
            size = NSMakeSize(size.height, size.width);
        }
        if (flags & kDisplayModeNativeFlag) {
            limit = limit.width > 0 ? PJDVCommonLimit(limit, size) : size;
        }
        smallestMode = smallestMode.width > 0 ? PJDVCommonLimit(smallestMode, size) : size;
    }
    if (limit.width > 0) { if (hasNative) *hasNative = YES; return limit; }
    if (smallestMode.width > 0) return PJDVCommonLimit(smallestMode, PJDVUnknownDisplayLimit(logicalSize));
    return NSMakeSize(1, 1);
}

static CGDirectDisplayID PJDVMirrorPrimary(CGDirectDisplayID display) {
    CGDirectDisplayID primary = CGDisplayMirrorsDisplay(display);
    return primary ?: CGDisplayPrimaryDisplay(display);
}

static NSSize PJDVDisplayPixelLimit(CGDirectDisplayID display, NSSize desktop) {
    if (!display) return NSMakeSize(1, 1);
    NSSize limit = PJDVPanelLimit(display, desktop, NULL);
    if (!CGDisplayIsInMirrorSet(display) && !CGDisplayIsInHWMirrorSet(display)) return limit;
    // Mirrored followers may be online yet inactive and absent from NSScreen.screens.
    uint32_t count = 0, actual = 0;
    if (CGGetOnlineDisplayList(0, NULL, &count) != kCGErrorSuccess || !count) {
        return NSMakeSize(1, 1);
    }
    NSMutableData *storage = [NSMutableData dataWithLength:(count + 1ULL) * sizeof(CGDirectDisplayID)];
    CGDirectDisplayID *online = storage.mutableBytes;
    CGDirectDisplayID primary = PJDVMirrorPrimary(display);
    BOOL foundPeer = NO;
    if (CGGetOnlineDisplayList(count + 1, online, &actual) == kCGErrorSuccess && actual <= count) {
        for (uint32_t i = 0; i < actual; i++) {
            if (online[i] == display || PJDVMirrorPrimary(online[i]) != primary) continue;
            NSSize logical = CGDisplayBounds(online[i]).size;
            if (logical.width <= 0 || logical.height <= 0) logical = desktop;
            limit = PJDVCommonLimit(limit, PJDVPanelLimit(online[i], logical, NULL));
            foundPeer = YES;
        }
    }
    return foundPeer ? limit : NSMakeSize(1, 1);
}

// UIWindowScene.systemFrame and Quartz both use a top-left origin on the main
// display. Preserve ties for a window spanning screens exactly equally.
static NSArray<NSScreen *> *PJDVScreensForFrame(CGRect frame) {
    NSMutableArray<NSScreen *> *screens = [NSMutableArray array];
    CGFloat largest = 0;
    for (NSScreen *screen in NSScreen.screens) {
        CGDirectDisplayID display = [screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
        CGRect intersection = CGRectIntersection(frame, CGDisplayBounds(display));
        if (CGRectIsEmpty(intersection)) continue;
        CGFloat area = intersection.size.width * intersection.size.height;
        if (area < largest) continue;
        if (area > largest) [screens removeAllObjects];
        [screens addObject:screen];
        largest = area;
    }
    return screens;
}

static BOOL PJDVWindowMatchesSystemFrame(NSWindow *window, CGRect systemFrame) {
    NSRect f = window.frame;
    CGFloat y = CGRectGetMaxY(CGDisplayBounds(CGMainDisplayID())) - NSMaxY(f);
    return fabs(NSMinX(f) - CGRectGetMinX(systemFrame)) < 1 && fabs(y - CGRectGetMinY(systemFrame)) < 1 &&
           fabs(NSWidth(f) - CGRectGetWidth(systemFrame)) < 1 && fabs(NSHeight(f) - CGRectGetHeight(systemFrame)) < 1;
}

// The host preference is independent of the game's render and output settings.
static NSInteger PJDVWindowHeight(NSString *preset) {
    if ([preset isEqualToString:@"screen"]) return 0;
    if ([preset isEqualToString:@"720p"]) return 720;
    if ([preset isEqualToString:@"1440p"]) return 1440;
    if ([preset isEqualToString:@"2160p"]) return 2160;
    return 1080;
}

static void PJDVSizeDocumentWindow(NSWindow *window, BOOL centerOnScreen) {
    if (!PJDVIsDocumentWindow(window) || window.inLiveResize ||
        (window.styleMask & NSWindowStyleMaskFullScreen)) return;
    NSScreen *screen = window.screen;
    NSRect available = screen.visibleFrame, previous = window.frame;
    NSRect layout = window.contentLayoutRect;
    NSSize chrome = NSMakeSize(NSWidth(previous) - NSWidth(layout), NSHeight(previous) - NSHeight(layout));
    CGDirectDisplayID display = [screen.deviceDescription[@"NSScreenNumber"] unsignedIntValue];
    BOOL native = NO;
    NSSize panel = PJDVPanelLimit(display, screen.frame.size, &native);
    // A display that does not advertise its native panel size can still be
    // sized consistently in its current backing pixels (e.g. virtual monitors).
    if (!native) panel = [screen convertRectToBacking:screen.frame].size;
    NSRect anchor = centerOnScreen ? available : previous;
    NSRect frame = PJDVWindowFrame(available, screen.frame.size, panel, chrome,
                                  PJDVWindowHeight([PJDVMacLifecycle windowSizePreset]),
                                  NSMakePoint(NSMidX(anchor), NSMidY(anchor)));
    if (!NSIsEmptyRect(frame) && !NSEqualRects(frame, previous)) [window setFrame:frame display:YES];
}

@implementation PJDVMacLifecycle
+ (BOOL)startUpdaterWithInstallPermission:(BOOL (^)(void))permission {
    if (!NSThread.isMainThread || !permission) return NO;
    if (updateSession) {
        updateSession.permission = permission;
        return YES;
    }
    PJDVUpdateSession *session = [PJDVUpdateSession new];
    session.permission = permission;
    session.controller = [[SPUStandardUpdaterController alloc] initWithStartingUpdater:NO
                                                                       updaterDelegate:session
                                                                    userDriverDelegate:nil];
    SPUUpdater *updater = session.controller.updater;
    NSError *error = nil;
    if (![updater startUpdater:&error]) {
        NSLog(@"PJDV update service unavailable: %@", error.localizedDescription);
        return NO;
    }
    updateSession = session;
    if (updater.automaticallyChecksForUpdates && permission()) [updater checkForUpdatesInBackground];
    return YES;
}

+ (BOOL)checkForUpdates {
    if (!NSThread.isMainThread || !updateSession) return NO;
    SPUUpdater *updater = updateSession.controller.updater;
    if (updater.canCheckForUpdates && [updateSession allowUpdateWithError:NULL]) [updater checkForUpdates];
    return YES;
}
+ (NSString *)windowSizePreset {
    NSString *preset = [NSUserDefaults.standardUserDefaults stringForKey:@"macWindowPhysicalSize"];
    return [@[@"720p", @"1080p", @"1440p", @"screen", @"2160p"] containsObject:preset ?: @""] ? preset : @"1080p";
}
+ (void)selectWindowSizePreset:(NSString *)preset {
    NSAssert(NSThread.isMainThread, @"Window sizing must run on the main thread");
    if (![@[@"720p", @"1080p", @"1440p", @"screen", @"2160p"] containsObject:preset]) return;
    [NSUserDefaults.standardUserDefaults setObject:preset forKey:@"macWindowPhysicalSize"];
    NSWindow *window = NSApp.keyWindow;
    if (!PJDVIsDocumentWindow(window)) window = NSApp.mainWindow;
    if (!PJDVIsDocumentWindow(window)) {
        for (NSWindow *candidate in NSApp.orderedWindows) {
            if (PJDVIsDocumentWindow(candidate)) { window = candidate; break; }
        }
    }
    PJDVSizeDocumentWindow(window, NO);
    [NSNotificationCenter.defaultCenter postNotificationName:@"PJDVWindowSizePresetDidChange" object:nil];
}
+ (void)configureLaunchWindow {
    NSAssert(NSThread.isMainThread, @"Window sizing must run on the main thread");
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
        NSHashTable<NSWindow *> *sized = [NSHashTable weakObjectsHashTable];
        NSHashTable<NSWindow *> *pending = [NSHashTable weakObjectsHashTable];
        __block BOOL restored = NO;
        void (^onMain)(NSWindow *) = ^(NSWindow *window) {
            if (!restored || !PJDVIsDocumentWindow(window) || [sized containsObject:window]) return;
            [sized addObject:window];
            PJDVSizeDocumentWindow(window, YES);
        };
        [center addObserverForName:NSWindowDidBecomeMainNotification object:nil queue:nil
                        usingBlock:^(NSNotification *note) { onMain(note.object); }];
        [center addObserverForName:NSApplicationDidFinishRestoringWindowsNotification object:nil queue:nil
                        usingBlock:^(NSNotification *note) {
            restored = YES;
            dispatch_async(dispatch_get_main_queue(), ^{ for (NSWindow *w in NSApp.orderedWindows) onMain(w); });
        }];
        // Coalesce notifications for the same move. Do not resize sheets or
        // replace an ordinary drag-resize with the saved preset.
        void (^reflow)(NSWindow *) = ^(NSWindow *window) {
            if (![sized containsObject:window] || [pending containsObject:window]) return;
            [pending addObject:window];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!window.inLiveResize) { [pending removeObject:window]; PJDVSizeDocumentWindow(window, NO); }
            });
        };
        for (NSNotificationName name in @[NSWindowDidChangeScreenNotification, NSWindowDidChangeBackingPropertiesNotification, NSWindowDidExitFullScreenNotification])
            [center addObserverForName:name object:nil queue:nil usingBlock:^(NSNotification *n) { reflow(n.object); }];
        [center addObserverForName:NSWindowDidEndLiveResizeNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
            if ([pending containsObject:n.object]) { [pending removeObject:n.object]; PJDVSizeDocumentWindow(n.object, NO); }
        }];
        [center addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:nil usingBlock:^(NSNotification *n) {
            for (NSWindow *w in NSApp.windows) reflow(w);
        }];
    });
}

+ (BOOL)isGameForegroundForSystemFrame:(CGRect)frame {
    if (!NSApp.isActive || NSApp.isHidden) return NO;
    BOOL knownFrame = !CGRectIsEmpty(frame) && !CGRectIsInfinite(frame);
    NSWindow *matched = nil;
    for (NSWindow *window in NSApp.windows) {
        if (!PJDVIsDocumentWindow(window)) continue;
        if (knownFrame && !PJDVWindowMatchesSystemFrame(window, frame)) continue;
        if (matched) return NO;
        matched = window;
    }
    return matched && matched.isVisible && !matched.isMiniaturized &&
        matched.isOnActiveSpace && (matched.occlusionState & NSWindowOcclusionStateVisible) != 0;
}

+ (NSDictionary *)displaySnapshot {
    return [self displaySnapshotForSystemFrame:CGRectZero];
}

+ (NSDictionary *)displaySnapshotForSystemFrame:(CGRect)frame {
    NSAssert(NSThread.isMainThread, @"Display queries must run on the main thread");
    static dispatch_once_t once;
    static NSMutableArray *observers;
    static NSMutableDictionary<NSNumber *, NSValue *> *displayLimits;
    dispatch_once(&once, ^{
        observers = [NSMutableArray array];
        displayLimits = [NSMutableDictionary dictionary];
        for (NSNotificationName name in @[NSWindowDidChangeScreenNotification, NSWindowDidChangeBackingPropertiesNotification, NSApplicationDidChangeScreenParametersNotification]) {
            [observers addObject:[NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue usingBlock:^(NSNotification *note) {
                [displayLimits removeAllObjects];
                [NSNotificationCenter.defaultCenter postNotificationName:@"PJDVHostDisplayDidChange" object:nil];
            }]];
        }
    });
    BOOL hasFrame = !CGRectIsEmpty(frame) && !CGRectIsInfinite(frame) &&
        isfinite(frame.origin.x) && isfinite(frame.origin.y) && isfinite(frame.size.width) && isfinite(frame.size.height);
    NSMutableOrderedSet<NSScreen *> *screens = [NSMutableOrderedSet orderedSet];
    if (hasFrame) [screens addObjectsFromArray:PJDVScreensForFrame(frame)];
    NSWindow *onlyWindow = nil;
    NSUInteger matches = 0;
    for (NSWindow *window in NSApp.windows) {
        if (!PJDVIsDocumentWindow(window)) continue;
        if (hasFrame) {
            if (!PJDVWindowMatchesSystemFrame(window, frame)) continue;
        } else {
            [screens addObject:window.screen];
        }
        onlyWindow = window;
        matches++;
    }
    // Older Catalyst versions cannot identify the game's scene in AppKit.
    // Bound the drawable by every possible screen regardless of keyboard focus.
    if (!hasFrame && !screens.count) [screens addObjectsFromArray:NSScreen.screens];
    if (!screens.count) return @{};
    NSSize desktop = NSZeroSize, panel = NSZeroSize;
    NSInteger refresh = NSIntegerMax;
    for (NSScreen *screen in screens) {
        if (@available(macOS 12.0, *)) refresh = MIN(refresh, screen.maximumFramesPerSecond);
        NSNumber *displayID = screen.deviceDescription[@"NSScreenNumber"] ?: @0;
        NSValue *limit = displayLimits[displayID];
        if (!limit) {
            limit = [NSValue valueWithSize:PJDVDisplayPixelLimit(displayID.unsignedIntValue, screen.frame.size)];
            displayLimits[displayID] = limit;
        }
        NSSize backing = [screen convertRectToBacking:screen.frame].size;
        desktop = desktop.width > 0 ? PJDVCommonLimit(desktop, backing) : backing;
        panel = panel.width > 0 ? PJDVCommonLimit(panel, limit.sizeValue) : limit.sizeValue;
    }
    NSSize content = NSZeroSize;
    if (matches == 1 && [screens containsObject:onlyWindow.screen]) {
        content = [onlyWindow convertRectToBacking:onlyWindow.contentLayoutRect].size;
    } else if (hasFrame && screens.count == 1) {
        content.width = NSWidth([screens.firstObject convertRectToBacking:frame]);
    }
    return @{@"maximumRefresh":@(refresh == NSIntegerMax ? 0 : refresh),
             @"desktopWidth":@(desktop.width), @"desktopHeight":@(desktop.height),
             @"physicalWidth":@(panel.width), @"physicalHeight":@(panel.height),
             @"contentWidth":@(content.width), @"contentHeight":@(content.height)};
}
+ (NSDictionary *)hardwareSnapshot {
    NSMutableDictionary *result = [NSMutableDictionary dictionary];
    NSScreen *screen = NSApplication.sharedApplication.keyWindow.screen ?: NSScreen.mainScreen;
    if (@available(macOS 12.0, *)) result[@"maximumRefresh"] = @(screen.maximumFramesPerSecond);
    // Read the actual enabled GPU core count; SoC names alone do not identify
    // Mac GPU bins. No private Metal selectors or external command execution.
    io_iterator_t iterator = IO_OBJECT_NULL;
    if (IOServiceGetMatchingServices(kIOMasterPortDefault, IOServiceMatching("AGXAccelerator"), &iterator) == KERN_SUCCESS) {
        io_object_t service; unsigned total = 0;
        while ((service = IOIteratorNext(iterator))) {
            CFTypeRef value = IORegistryEntryCreateCFProperty(service, CFSTR("gpu-core-count"), kCFAllocatorDefault, 0);
            if (value && CFGetTypeID(value) == CFNumberGetTypeID()) { int cores = 0; if (CFNumberGetValue(value, kCFNumberIntType, &cores) && cores > 0) total += cores; }
            if (value) CFRelease(value); IOObjectRelease(service);
        }
        IOObjectRelease(iterator); if (total) result[@"gpuCores"] = @(total);
    }
    return result;
}
static NSOpenPanel *activeFilePanel;
+ (void)chooseLocalItemWithTitle:(NSString *)title directory:(BOOL)directory
                     completion:(void (^)(NSURL * _Nullable))completion {
    NSAssert(NSThread.isMainThread, @"File panels must run on the main thread");
    if (activeFilePanel) { completion(nil); return; }
    NSOpenPanel *panel = NSOpenPanel.openPanel;
    activeFilePanel = panel;
    panel.title = title;
    panel.canChooseFiles = !directory;
    panel.canChooseDirectories = directory;
    panel.canCreateDirectories = directory;
    panel.allowsMultipleSelection = NO;
    panel.resolvesAliases = YES;
    // XCI / .keys may have no registered UTType on another Mac. Let the
    // importer validate the selected file instead of silently filtering it.
    panel.allowedContentTypes = @[];
    panel.allowsOtherFileTypes = YES;
    [panel beginWithCompletionHandler:^(NSModalResponse result) {
        NSURL *url = result == NSModalResponseOK ? panel.URL : nil;
        [panel orderOut:nil];
        activeFilePanel = nil;
        // The next panel (XCI -> destination) starts after this one closes.
        dispatch_async(dispatch_get_main_queue(), ^{ completion(url); });
    }];
}
+ (void)terminateApplication {
    dispatch_async(dispatch_get_main_queue(), ^{ [NSApplication.sharedApplication terminate:nil]; });
}
@end
