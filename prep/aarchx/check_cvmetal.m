// Run the same CoreVideo calls on arm64 and with the Intel translator.
// See prep/aarchx/README.md for the build and run commands.
#import <Foundation/Foundation.h>
#import <CoreVideo/CoreVideo.h>
#import <Metal/Metal.h>
#include <math.h>
#include <stdio.h>

#define CHECK(expr) do { if (!(expr)) { fprintf(stderr, "failed: %s\n", #expr); return 1; } } while (0)

int main(void) {
    @autoreleasepool {
        id<MTLDevice> device = MTLCreateSystemDefaultDevice();
        CHECK(device);
        CVMetalTextureCacheRef cache = NULL;
        CHECK(CVMetalTextureCacheCreate(NULL, NULL, device, NULL, &cache) == kCVReturnSuccess);
        CHECK(cache && CFGetTypeID(cache) == CVMetalTextureCacheGetTypeID());
        NSDictionary *attrs = @{(__bridge NSString *)kCVPixelBufferIOSurfacePropertiesKey: @{},
                                (__bridge NSString *)kCVPixelBufferMetalCompatibilityKey: @YES};
        CVPixelBufferRef pixels = NULL;
        CHECK(CVPixelBufferCreate(NULL, 64, 32, kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange,
                                  (__bridge CFDictionaryRef)attrs, &pixels) == kCVReturnSuccess);
        // Plane 1 exercises the nonzero plane index and the ninth (stack) output argument.
        for (size_t plane = 0; plane < 2; ++plane) {
            size_t w = CVPixelBufferGetWidthOfPlane(pixels, plane);
            size_t h = CVPixelBufferGetHeightOfPlane(pixels, plane);
            MTLPixelFormat format = plane ? MTLPixelFormatRG8Unorm : MTLPixelFormatR8Unorm;
            CVMetalTextureRef image = NULL;
            CHECK(CVMetalTextureCacheCreateTextureFromImage(NULL, cache, pixels, NULL, format,
                                                            w, h, plane, &image) == kCVReturnSuccess);
            CHECK(image && CFGetTypeID(image) == CVMetalTextureGetTypeID());
            id<MTLTexture> texture = CVMetalTextureGetTexture(image);
            CHECK(texture && texture.width == w && texture.height == h && texture.pixelFormat == format);
            float coords[8] = {0};
            CVMetalTextureGetCleanTexCoords(image, coords, coords + 2, coords + 4, coords + 6);
            for (int i = 0; i < 8; ++i) CHECK(isfinite(coords[i]));
            CHECK(coords[0] != coords[2] && coords[3] != coords[5]);
            printf("plane %zu %zux%zu flipped %d\n", plane, w, h, CVMetalTextureIsFlipped(image));
            CFRelease(image);
        }
        CVMetalTextureCacheFlush(cache, 0);
        CFRelease(cache);
        CVPixelBufferRelease(pixels);

        CVMetalBufferCacheRef buffers = NULL;
        CHECK(CVMetalBufferCacheCreate(NULL, NULL, device, &buffers) == kCVReturnSuccess);
        CHECK(CVPixelBufferCreate(NULL, 64, 32, kCVPixelFormatType_32BGRA,
                                  (__bridge CFDictionaryRef)attrs, &pixels) == kCVReturnSuccess);
        CVMetalBufferRef buffer = NULL;
        CHECK(CVMetalBufferCacheCreateBufferFromImage(NULL, buffers, pixels, &buffer) == kCVReturnSuccess);
        CHECK(buffer && CVMetalBufferGetBuffer(buffer).length >= 64 * 32 * 4);
        CFRelease(buffer);
        CVPixelBufferRelease(pixels);
        CVMetalBufferCacheFlush(buffers, 0);
        CFRelease(buffers);
        puts("CoreVideo Metal ok");
    }
    return 0;
}
