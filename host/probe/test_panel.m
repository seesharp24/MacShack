// clang -fobjc-arc -framework Foundation host/probe/test_panel.m -o /tmp/panel && /tmp/panel
#import <Foundation/Foundation.h>
#import <assert.h>
typedef NSUInteger NSWindowStyleMask, NSBackingStoreType;
@interface NSView : NSObject
@property NSRect frame;
@property BOOL needsDisplay;
@end
@implementation NSView
- (instancetype)initWithFrame:(NSRect)frame { if ((self = [super init])) _frame = frame; return self; }
@end
@interface NSWindow : NSObject
@property NSRect frame;
@property NSInteger windowNumber;
@property BOOL ordered;
@property (strong) NSView *contentView;
@end
@implementation NSWindow
- (instancetype)initWithContentRect:(NSRect)r styleMask:(NSWindowStyleMask)m backing:(NSBackingStoreType)b defer:(BOOL)d {
    if ((self = [super init])) _frame = r;
    return self;
}
- (BOOL)canBecomeMainWindow { return YES; }
- (BOOL)canBecomeKeyWindow { return YES; }
- (void)orderFront:(id)sender { self.ordered = YES; }
@end
#define SHACK_PANEL_TEST 1
#import "../../shims/AppKit/NSPanel.m"
#define SHACK_WINDOW_LIST_TEST 1
#import "../../shims/AppKit/NSWindowList.m"

static NSArray<NSWindow *> *front;
NSArray<NSWindow *> *ShackAppKitFrontWindows(void) { return front; }

@interface UtilityPanel : NSPanel @end
@implementation UtilityPanel
- (BOOL)canBecomeKeyWindow { abort(); }
@end
@interface GameWindow : UtilityPanel @end
@implementation GameWindow
- (BOOL)canBecomeMainWindow { abort(); }
@end

int main(void) {
    @autoreleasepool {
        NSRect frame = NSMakeRect(50, 40, 800, 600);
        assert(![[NSPanel alloc] initWithContentRect:frame styleMask:0 backing:2 defer:NO]);
        assert(![[UtilityPanel alloc] initWithContentRect:frame styleMask:0 backing:2 defer:NO]);
        GameWindow *w = [[GameWindow alloc] initWithContentRect:frame styleMask:0 backing:2 defer:NO];
        assert(w && NSEqualRects(w.frame, frame));
        assert(NSEqualRects(w.contentView.frame, NSMakeRect(0, 0, 800, 600)));
        assert(!w.isFloatingPanel && w.isAutodisplay);
        w.floatingPanel = YES;
        w.autodisplay = NO;
        assert(w.isFloatingPanel && !w.isAutodisplay);
        assert(!w.contentView.needsDisplay);
        [w orderFront:nil];
        assert(w.ordered && w.contentView.needsDisplay);
        NSMethodSignature *signature = [NSWindow methodSignatureForSelector:@selector(windowNumbersWithOptions:)];
        assert(signature && !strcmp([signature getArgumentTypeAtIndex:2], @encode(NSUInteger)));
        assert(!strcmp(signature.methodReturnType, @encode(id)));
        front = @[];
        assert([[NSWindow windowNumbersWithOptions:0x10] isEqual:@[]]);
        NSWindow *behind = [NSWindow new];
        behind.windowNumber = 1;
        w.windowNumber = 2;
        front = @[w, behind];
        NSArray *snapshot = [NSWindow windowNumbersWithOptions:0x10];
        assert(([snapshot isEqual:@[@2, @1]]));
        assert([[NSWindow windowNumbersWithOptions:0] isEqual:snapshot]);
        assert([[NSWindow windowNumbersWithOptions:0x11] isEqual:snapshot]);
        front = @[behind];
        assert([[NSWindow windowNumbersWithOptions:0x10] isEqual:@[@1]]);
        assert(([snapshot isEqual:@[@2, @1]]));
        puts("panel and window number list ok");
    }
}
