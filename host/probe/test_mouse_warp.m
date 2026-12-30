// The pointer across the CG and Carbon shims (shims/CG/ShackCG.m, shims/Carbon/ShackLegacy.m): a warp moves it, and
// HIGetMousePosition reads it back in CG's global space (top-left origin, points), as on a Mac. Mouse-look code warps to
// the window's middle every frame and takes the difference (Batman: Arkham Asylum); a read that misses the warp spins
// the camera. NSEvent and NSScreen here stand in for libShackAppKit's.
//   xcrun --sdk iphonesimulator clang -arch arm64 -mios-simulator-version-min=17.0 -fobjc-arc -framework UIKit -framework Metal \
//     -framework CoreGraphics -framework QuartzCore shims/CG/ShackCG.m shims/Carbon/ShackLegacy.m shims/Carbon/ShackCarbon.m \
//     host/probe/test_mouse_warp.m -o /tmp/t && xcrun simctl spawn booted /tmp/t
// Expect "mouse warp ok".
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>

OSStatus HIGetMousePosition(uint32_t space, void *object, CGPoint *out);
CGError CGWarpMouseCursorPosition(CGPoint p);   // macOS CoreGraphics; iOS has no pointer
CFTypeRef CGEventCreate(CFTypeRef source);
CGPoint CGEventGetLocation(CFTypeRef event);
CGPoint CGEventGetUnflippedLocation(CFTypeRef event);
bool CGEventSourceButtonState(int32_t stateID, uint32_t button);
CFTypeRef CGEventCreateKeyboardEvent(CFTypeRef source, uint16_t keycode, bool down);

static CGPoint gMouse;   // NSEvent's, bottom-left origin
static NSUInteger gButtons;
@interface NSEvent : NSObject @end
@implementation NSEvent
+ (CGPoint)mouseLocation { return gMouse; }
+ (void)shack_setMouseLocation:(CGPoint)p { gMouse = p; }
+ (NSUInteger)pressedMouseButtons { return gButtons; }
@end
@interface NSScreen : NSObject @end
@implementation NSScreen
+ (NSScreen *)mainScreen { static NSScreen *s; if (!s) s = [NSScreen new]; return s; }
- (CGRect)frame { return CGRectMake(0, 0, 956, 440); }
- (CGFloat)backingScaleFactor { return 3; }
@end

int main(void) { @autoreleasepool {
    CGPoint p = {0};
    assert(CGWarpMouseCursorPosition(CGPointMake(478, 220)) == kCGErrorSuccess);
    assert(HIGetMousePosition(1, NULL, &p) == 0 && p.x == 478 && p.y == 220);     // kHICoordSpaceScreenPixel
    assert(CGWarpMouseCursorPosition(CGPointMake(10, 30)) == kCGErrorSuccess);
    assert(gMouse.x == 10 && gMouse.y == 410);                                    // NSEvent: bottom-left origin
    assert(HIGetMousePosition(2, NULL, &p) == 0 && p.x == 10 && p.y == 30);       // kHICoordSpace72DPIGlobal
    gMouse = CGPointMake(100, 400);                                               // a touch moved the pointer
    assert(HIGetMousePosition(1, NULL, &p) == 0 && p.x == 100 && p.y == 40);
    // Unity 5 polls a new CGEvent each frame. The first event must keep its location
    // across subsequent moves. Display coordinates are in points even at 3x scale.
    CFTypeRef touch = CGEventCreate(NULL);
    assert(touch && CGPointEqualToPoint(CGEventGetLocation(touch), p));
    assert(CGPointEqualToPoint(CGEventGetUnflippedLocation(touch), gMouse));
    gButtons = 1;
    assert(CGEventSourceButtonState(0, 0) && !CGEventSourceButtonState(0, 1));
    gMouse = CGPointMake(751.5, 28.25);
    CFTypeRef hover = CGEventCreate(NULL);
    assert(hover && CGPointEqualToPoint(CGEventGetLocation(hover), CGPointMake(751.5, 411.75)));
    assert(CGPointEqualToPoint(CGEventGetUnflippedLocation(hover), gMouse));
    assert(CGPointEqualToPoint(CGEventGetLocation(touch), p));
    CFRelease(touch); CFRelease(hover);
    gButtons = 2;
    assert(!CGEventSourceButtonState(0, 0) && CGEventSourceButtonState(0, 1));
    gButtons = 0;
    assert(!CGEventSourceButtonState(0, 1) && !CGEventSourceButtonState(0, 32));
    assert(CGWarpMouseCursorPosition(CGPointMake(0, 440)) == kCGErrorSuccess);
    CFTypeRef warped = CGEventCreate(NULL);
    assert(warped && CGPointEqualToPoint(CGEventGetLocation(warped), CGPointMake(0, 440)));
    CFRelease(warped);
    CFTypeRef key = CGEventCreateKeyboardEvent(NULL, 36, true);
    assert(CGPointEqualToPoint(CGEventGetLocation(key), CGPointZero));
    assert(CGPointEqualToPoint(CGEventGetLocation(NULL), CGPointZero));
    CFRelease(key);
    puts("mouse warp ok");
}}
