// clang -fobjc-arc -framework Foundation -framework CoreGraphics host/probe/test_drawing.m -o /tmp/drawing && /tmp/drawing
#import <assert.h>
#define SHACK_DRAWING_TEST 1
#import "../../shims/AppKit/ShackDrawing.m"
#import "../../shims/AppKit/ShackAppThread.h"

@interface AIR_PlayerContentApplication : NSObject @end
@implementation AIR_PlayerContentApplication @end

static void checkLaunch(void) {
    NSObject *air = [AIR_PlayerContentApplication new], *other = [NSObject new];
    assert(ShackUsesUIKitMain(air, NULL));
    assert(!ShackUsesUIKitMain(other, NULL));
    assert(!ShackUsesUIKitMain(air, "guest"));
    assert(ShackUsesUIKitMain(other, "main"));
    __block int notifications = 0;
    __block BOOL completed = NO;
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    id token = [center addObserverForName:@"ShackGameFirstFrame" object:nil queue:nil usingBlock:^(NSNotification *n) {
        assert(NSThread.isMainThread);
        notifications++;
    }];
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        assert(!NSThread.isMainThread);
        ShackScheduleMainLaunch(^{
            assert(NSThread.isMainThread);
            CGImageRef frame = ShackDrawInContext(CGRectMake(0, 0, 2, 2), 1, NO, ^{
                CGContextFillRect(NSGraphicsContext.currentContext.CGContext, CGRectMake(0, 0, 2, 2));
            });
            assert(frame && notifications == 0);
            ShackSoftwareFramePresented(frame, air.class);
            ShackSoftwareFramePresented(frame, air.class);
            assert(notifications == 0); // leave the drawing callback first
            CGImageRelease(frame);
            dispatch_async(dispatch_get_main_queue(), ^{ completed = YES; });
        });
    });
    NSTimeInterval limit = NSDate.timeIntervalSinceReferenceDate + 5;
    while (!completed && NSDate.timeIntervalSinceReferenceDate < limit)
        CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.05, true);
    [center removeObserver:token];
    assert(completed && notifications == 1);
}

static void checkFrame(BOOL flipped) {
    CGRect bounds = CGRectMake(5, 7, 2, 2);
    CGImageRef image = ShackDrawInContext(bounds, 2, flipped, ^{
        NSGraphicsContext *outer = NSGraphicsContext.currentContext;
        assert(outer && outer.isFlipped == flipped && outer.isDrawingToScreen);
        CGContextRef port = outer.graphicsPort;
        assert(port && port == outer.CGContext);
        CGImageRef nested = ShackDrawInContext(bounds, 1, NO, ^{
            assert(NSGraphicsContext.currentContext != outer);
        });
        assert(!nested && NSGraphicsContext.currentContext == outer);
        CGContextSetRGBFillColor(port, 0, 0, 1, 1);
        CGContextFillRect(port, bounds);
        CGContextSetRGBFillColor(port, 1, 0, 0, 1);
        CGContextFillRect(port, CGRectMake(5, 7, 1, 1));
    });
    assert(!NSGraphicsContext.currentContext);
    assert(image && CGImageGetWidth(image) == 4 && CGImageGetHeight(image) == 4);
    CFDataRef data = CGDataProviderCopyData(CGImageGetDataProvider(image));
    const uint8_t *bytes = CFDataGetBytePtr(data);
    for (int y = 0; y < 4; y++) for (int x = 0; x < 4; x++) {
        const uint8_t *p = bytes + y * CGImageGetBytesPerRow(image) + x * 4;
        BOOL red = x < 2 && (flipped ? y < 2 : y >= 2);
        assert(p[0] == (red ? 0 : 255) && p[1] == 0 && p[2] == (red ? 255 : 0) && p[3] == 255);
    }
    CFRelease(data);
    CGImageRelease(image);
}

int main(void) {
    @autoreleasepool {
        checkFrame(YES);
        checkFrame(NO);
        for (NSNumber *width in @[@0, @(-1), @(NAN), @(INFINITY), @65536]) {
            CGImageRef image = ShackDrawInContext(CGRectMake(0, 0, width.doubleValue, 1024), 1, NO, ^{
                assert(!NSGraphicsContext.currentContext.graphicsPort);
            });
            assert(!image);
        }
        @try {
            ShackDrawInContext(CGRectZero, 1, NO, ^{ [NSException raise:@"probe" format:@"stop drawing"]; });
            abort();
        } @catch (NSException *exception) {
            assert([exception.name isEqual:@"probe"] && !NSGraphicsContext.currentContext);
        }
        checkLaunch();
        puts("software drawing, main loop launch and first frame ok");
    }
}
