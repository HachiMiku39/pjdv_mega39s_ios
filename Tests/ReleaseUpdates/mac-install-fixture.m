#import <AppKit/AppKit.h>

@interface NSObject (QAUpdateBridge)
+ (BOOL)startUpdaterWithInstallPermission:(BOOL (^)(void))permission;
+ (BOOL)checkForUpdates;
@end

static NSString *root, *version;
static void record(NSString *message) {
    NSString *file = [root stringByAppendingPathComponent:@"lifecycle.txt"];
    FILE *out = fopen(file.fileSystemRepresentation, "a");
    if (!out) exit(2);
    fprintf(out, "%s %d %s\n", version.UTF8String, getpid(), message.UTF8String);
    fclose(out);
}

static void clickInstaller(NSView *view) {
    if ([view isKindOfClass:NSButton.class]) {
        NSButton *button = (NSButton *)view;
        if (button.enabled && !button.hidden && button.title.length) {
            NSString *action = NSStringFromSelector(button.action) ?: @"";
            NSString *info = [NSString stringWithFormat:@"button %@ %@", button.title, action];
            static NSMutableSet *seen;
            if (!seen) seen = NSMutableSet.set;
            if (![seen containsObject:info]) { [seen addObject:info]; record(info); }
            if ([action isEqualToString:@"installUpdate:"] || [action isEqualToString:@"installAndRestart:"]) {
                record([@"click " stringByAppendingString:button.title]);
                [button performClick:nil];
            }
        }
    }
    for (NSView *child in view.subviews.copy) clickInstaller(child);
}
@interface QA : NSObject <NSApplicationDelegate>
@end
@implementation QA
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    NSDictionary *info = NSBundle.mainBundle.infoDictionary;
    root = info[@"FixtureRoot"];
    version = info[@"CFBundleVersion"];
    NSString *save = [root stringByAppendingPathComponent:@"user-data"];
    record(@"launch");
    if ([version isEqualToString:@"200"]) {
        NSString *marker = [NSString stringWithContentsOfFile:save encoding:NSUTF8StringEncoding error:NULL];
        record([marker isEqualToString:@"test-save"] ? @"data preserved" : @"missing data");
        [NSApp terminate:nil];
        return;
    }
    [@"test-save" writeToFile:save atomically:YES encoding:NSUTF8StringEncoding error:NULL];
    NSBundle *bundle = [NSBundle bundleWithURL:[NSBundle.mainBundle.builtInPlugInsURL
        URLByAppendingPathComponent:@"PJDVMacLifecycle.bundle"]];
    if (![bundle loadAndReturnError:NULL] ||
        ![bundle.principalClass startUpdaterWithInstallPermission:^BOOL { return YES; }]) {
        record(@"bridge failed"); [NSApp terminate:nil]; return;
    }
    [bundle.principalClass checkForUpdates];
    [NSTimer scheduledTimerWithTimeInterval:0.5 repeats:YES block:^(NSTimer *timer) {
        for (NSWindow *window in NSApp.windows.copy) {
            if (window.isVisible) clickInstaller(window.contentView);
        }
    }];
    [NSTimer scheduledTimerWithTimeInterval:78 repeats:NO block:^(NSTimer *timer) {
        record(@"test timeout"); [NSApp terminate:nil];
    }];
}
@end
int main(void) {
    @autoreleasepool {
        [NSApplication sharedApplication];
        __attribute__((objc_precise_lifetime)) QA *delegate = QA.new;
        NSApp.delegate = delegate;
        [NSApp run];
    }
    return 0;
}
