#import "../../Sources/MacLifecycle/PJDVWindowGeometry.h"
#import <assert.h>
static void closeTo(CGFloat measured, CGFloat expected) { assert(fabs(measured - expected) < 0.001); }
int main(void) {
    NSRect work = NSMakeRect(0, 40, 1920, 1120);
    NSSize screen = NSMakeSize(1920, 1200), panel = NSMakeSize(3840, 2400), chrome = NSMakeSize(0, 30);
    NSPoint center = NSMakePoint(960, 600);
    for (NSNumber *n in @[@720, @1080, @1440, @2160]) {
        CGFloat h = n.integerValue;
        NSRect r = PJDVWindowFrame(work,screen,panel,chrome,n.integerValue,center);
        closeTo(NSWidth(r)*2, h*16/9);
        closeTo((NSHeight(r)-30)*2, h);
        assert(NSContainsRect(work,r));
    }
    // The system backing for a "looks like 2304" desktop can exceed the panel.
    NSRect scaled = PJDVWindowFrame(NSMakeRect(0,0,2304,1400), NSMakeSize(2304,1440),panel,chrome,1080,center);
    closeTo(NSWidth(scaled),1152); closeTo(NSHeight(scaled)-30,648);
    NSRect small=NSMakeRect(-1366,-6,1366,700);
    NSRect limited=PJDVWindowFrame(small,NSMakeSize(1366,768),NSMakeSize(1366,768),chrome,2160,NSMakePoint(-1500,1500));
    assert(NSContainsRect(small,limited));closeTo((NSHeight(limited)-30)*16/9,NSWidth(limited));
    NSRect fit=PJDVWindowFrame(small,NSMakeSize(1366,768),NSMakeSize(1366,768),chrome,0,center);
    closeTo(NSHeight(fit),700);closeTo(NSWidth(fit),NSWidth(limited));assert(NSContainsRect(small,fit));
    // A 5K monitor can fit more than 2160p; screen mode should use that space.
    NSRect large=PJDVWindowFrame(NSMakeRect(0,0,2560,1400),NSMakeSize(2560,1440),NSMakeSize(5120,2880),chrome,0,center);
    closeTo((NSHeight(large)-30)*2,2740);
    assert(NSIsEmptyRect(PJDVWindowFrame(NSZeroRect,screen,panel,chrome,1080,center)));
    assert(NSIsEmptyRect(PJDVWindowFrame(work,screen,NSZeroSize,chrome,1080,center)));
    NSLog(@"Window geometry tests passed.");
}
