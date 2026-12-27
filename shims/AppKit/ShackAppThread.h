#import <Foundation/Foundation.h>

// AIR tests +[NSThread isMainThread] and schedules work on Foundation's
// main thread, including synchronous callbacks. Keep its launch, timers,
// window operations and drawing on that same loop. Respect explicit settings.
static inline BOOL ShackUsesUIKitMain(id app, const char *model) {
    if (model) return !strcmp(model, "main");
    Class air = NSClassFromString(@"AIR_PlayerContentApplication");
    return air && [app isKindOfClass:air];
}

static inline void ShackScheduleMainLaunch(void (^launch)(void)) {
    CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, launch);
    CFRunLoopWakeUp(CFRunLoopGetMain());
}
