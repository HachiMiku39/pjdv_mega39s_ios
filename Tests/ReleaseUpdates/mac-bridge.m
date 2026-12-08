#import <AppKit/AppKit.h>
#import <Sparkle/Sparkle.h>
#import <objc/runtime.h>

@interface NSObject (MacUpdateBridge)
+ (BOOL)startUpdaterWithInstallPermission:(BOOL (^)(void))permission;
+ (BOOL)checkForUpdates;
- (void)setPermission:(BOOL (^)(void))permission;
@end

int main(void) {
    @autoreleasepool {
        NSBundle *plugins = [NSBundle bundleWithURL:[NSBundle.mainBundle.builtInPlugInsURL
            URLByAppendingPathComponent:@"PJDVMacLifecycle.bundle"]];
        NSError *error = nil;
        if (![plugins loadAndReturnError:&error]) {
            NSLog(@"Cannot load native Catalyst plug-in: %@", error);
            return 1;
        }
        Class bridge = plugins.principalClass;
        Protocol *protocol = objc_getProtocol("PJDVMacUpdates");
        NSCAssert(protocol && [bridge conformsToProtocol:protocol], @"Missing Swift bridge contract");
        NSCAssert(![bridge checkForUpdates], @"Manual check was enabled before initialization");
        __block BOOL idle = NO;
        BOOL (^permission)(void) = ^{ return idle; };
        NSCAssert([bridge startUpdaterWithInstallPermission:permission], @"Sparkle rejected the release configuration");
        NSCAssert([bridge startUpdaterWithInstallPermission:permission], @"Launcher re-entry must be idempotent");
        NSCAssert([bridge checkForUpdates], @"Inactive launcher should keep ownership without checking");

        id session = [NSClassFromString(@"PJDVUpdateSession") new];
        [session setPermission:permission];
        id<SPUUpdaterDelegate> gate = session;
        for (NSNumber *state in @[@YES, @NO, @YES]) {
            idle = state.boolValue;
            NSCAssert([gate updater:nil mayPerformUpdateCheck:SPUUpdateCheckUpdates error:&error] == idle,
                      @"Checking ignores the current launcher state");
            NSCAssert([gate updater:nil shouldProceedWithUpdate:nil updateCheck:SPUUpdateCheckUpdates error:&error] == idle,
                      @"Offering the downloaded update ignores the launcher state");
            NSCAssert([gate updaterShouldRelaunchApplication:nil] == idle,
                      @"Install/relaunch must recheck the live state after download");
            if (!idle) NSCAssert(error.code == NSUserCancelledError, @"Busy checks must abort");
        }
        puts("Mac updater initialized, re-entry and all three busy/idle gates passed");
    }
    return 0;
}
