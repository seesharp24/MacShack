#ifndef SHACK_WINDOW_LIST_TEST
#import "ShackAppKit.h"
#endif

NSArray<NSWindow *> *ShackAppKitFrontWindows(void);   // NSWindow.m, front to back

@implementation NSWindow (ShackWindowList)
// Play has one space and sees only its own windows, so all option combinations
// share the same ordered list. The integer argument matters: AIR passes 0x10
// (all spaces), which the fallback signature would treat as an object pointer.
+ (NSArray<NSNumber *> *)windowNumbersWithOptions:(NSUInteger)options {
    NSArray<NSWindow *> *windows = ShackAppKitFrontWindows();
    NSMutableArray<NSNumber *> *numbers = [NSMutableArray arrayWithCapacity:windows.count];
    for (NSWindow *window in windows) [numbers addObject:@(window.windowNumber)];
    return [numbers copy];
}
@end
