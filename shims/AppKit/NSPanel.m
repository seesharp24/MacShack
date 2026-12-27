#ifndef SHACK_PANEL_TEST
#import "ShackAppKit.h"
#endif
#import <objc/runtime.h>

// A utility panel would take the entire iPad display. Leave those unavailable
// (e.g. Crimson Desert's spinner), but support panels acting as a game window.
// AIR overrides both eligibility methods and reads the window and content
// frames immediately after calling super, before it installs its own view.
@interface NSPanel : NSWindow
@property (nonatomic, getter=isFloatingPanel) BOOL floatingPanel;
@property (nonatomic, getter=isAutodisplay) BOOL autodisplay;
@end

@implementation NSPanel
- (instancetype)initWithContentRect:(NSRect)r styleMask:(NSWindowStyleMask)m backing:(NSBackingStoreType)b defer:(BOOL)d {
    Class cls = object_getClass(self);
    // Do not invoke guest methods while their instance variables are uninitialized.
    if (class_getInstanceMethod(cls, @selector(canBecomeMainWindow)) == class_getInstanceMethod(NSPanel.class, @selector(canBecomeMainWindow)) ||
        class_getInstanceMethod(cls, @selector(canBecomeKeyWindow)) == class_getInstanceMethod(NSPanel.class, @selector(canBecomeKeyWindow))) return nil;
    if ((self = [super initWithContentRect:r styleMask:m backing:b defer:d])) {
        _autodisplay = YES;
        if (!self.contentView)
            self.contentView = [[NSView alloc] initWithFrame:(NSRect){NSZeroPoint, self.frame.size}];
        NSLog(@"[ShackAppKit] panel window %@ initialized", NSStringFromClass(cls));
    }
    return self;
}
- (void)orderFront:(id)sender {
    [super orderFront:sender];
    // The first bitmap may have been drawn before the panel was onscreen.
    // Request a frame at the actual size after the host attached the view.
    [self.contentView setNeedsDisplay:YES];
}
@end
