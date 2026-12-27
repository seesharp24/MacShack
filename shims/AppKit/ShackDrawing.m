#ifdef SHACK_DRAWING_TEST
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#define SHACK_SAFETY_NET
#else
#import "ShackAppKit.h"
#endif

// A software view (Adobe AIR) blits its own image into the current graphics port.
// Allocate a bitmap only if the guest asks for one, and scope it to this drawRect:.
@interface NSGraphicsContext : NSObject
@end

static __thread __unsafe_unretained NSGraphicsContext *current;
@implementation NSGraphicsContext {
    CGRect _bounds;
    CGFloat _scale;
    BOOL _flipped;
    CGContextRef _port;
}
SHACK_SAFETY_NET
+ (NSGraphicsContext *)currentContext { return current; }
- (BOOL)isFlipped { return _flipped; }
- (BOOL)isDrawingToScreen { return YES; }
- (CGContextRef)CGContext {
    if (_port) return _port;
    CGFloat w = ceil(_bounds.size.width * _scale), h = ceil(_bounds.size.height * _scale);
    // Cap the backing allocation at 16 megapixels, including Retina scaling.
    if (!(w > 0 && h > 0 && w * h <= 16777216) ||
        !isfinite(_bounds.origin.x) || !isfinite(_bounds.origin.y)) return NULL;
    CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
    _port = CGBitmapContextCreate(NULL, (size_t)w, (size_t)h, 8, 0, rgb,
                                  kCGBitmapByteOrder32Little | (CGBitmapInfo)kCGImageAlphaPremultipliedFirst);
    CGColorSpaceRelease(rgb);
    if (!_port) return NULL;
    if (_flipped) CGContextTranslateCTM(_port, 0, h);
    CGContextScaleCTM(_port, _scale, _flipped ? -_scale : _scale);
    CGContextTranslateCTM(_port, -_bounds.origin.x, -_bounds.origin.y);
    return _port;
}
- (void *)graphicsPort { return self.CGContext; }
- (void)dealloc { if (_port) CGContextRelease(_port); }

+ (CGImageRef)drawBounds:(CGRect)bounds scale:(CGFloat)scale flipped:(BOOL)flipped draw:(void (^)(void))draw CF_RETURNS_RETAINED {
    NSGraphicsContext *context = [self new];
    context->_bounds = bounds;
    context->_scale = scale;
    context->_flipped = flipped;
    NSGraphicsContext *previous = current;
    current = context;
    @try {
        draw();
        return context->_port ? CGBitmapContextCreateImage(context->_port) : NULL;
    } @finally {
        current = previous;
    }
}
@end

CGImageRef ShackDrawInContext(CGRect bounds, CGFloat scale, BOOL flipped, void (^draw)(void)) CF_RETURNS_RETAINED {
    return [NSGraphicsContext drawBounds:bounds scale:scale flipped:flipped draw:draw];
}

// The overlay and startup audio listen for the same signal from Metal and GL.
// Notify after publishing to the visible view, outside the drawing callback.
void ShackSoftwareFramePresented(CGImageRef image, Class viewClass) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSLog(@"[ShackAppKit] software frame %@ %zux%zu", NSStringFromClass(viewClass),
              CGImageGetWidth(image), CGImageGetHeight(image));
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSNotificationCenter.defaultCenter postNotificationName:@"ShackGameFirstFrame" object:nil];
        });
    });
}
