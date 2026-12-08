#import <AppKit/AppKit.h>
#import <math.h>

// The target describes the unobscured content in physical panel pixels. In a
// scaled Retina mode the backing store and the panel can have different sizes.
static inline NSRect PJDVWindowFrame(NSRect visible, NSSize screenPoints, NSSize panelPixels,
                                     NSSize chrome, NSInteger targetHeight, NSPoint center) {
    if (screenPoints.width <= 0 || screenPoints.height <= 0 ||
        panelPixels.width <= 0 || panelPixels.height <= 0) return NSZeroRect;
    CGFloat sx = panelPixels.width / screenPoints.width, sy = panelPixels.height / screenPoints.height;
    CGFloat height = MIN(panelPixels.height, panelPixels.width * 9.0 / 16.0);
    if (targetHeight > 0) height = MIN(height, targetHeight);
    NSSize content = NSMakeSize(height * 16.0 / (9.0 * sx), height / sy);
    CGFloat fit = MIN(1, MIN((NSWidth(visible) - chrome.width) / content.width,
                             (NSHeight(visible) - chrome.height) / content.height));
    if (fit <= 0) return NSZeroRect;
    NSSize size = NSMakeSize(content.width * fit + chrome.width, content.height * fit + chrome.height);
    CGFloat x = MIN(MAX(round(center.x - size.width / 2), NSMinX(visible)), NSMaxX(visible) - size.width);
    CGFloat y = MIN(MAX(round(center.y - size.height / 2), NSMinY(visible)), NSMaxY(visible) - size.height);
    return NSMakeRect(x, y, size.width, size.height);
}
