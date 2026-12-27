// clang -fobjc-arc -framework Foundation host/probe/test_appkit_forwarding.m shims/AppKit/ShackSafetyNet.m -o /tmp/forward && /tmp/forward
// With SHACK_X86_GUEST, link the probe alone against AppKit and run it under
// a test host that supplies the shim's NSWorkspace and forwarding methods.
#import <Foundation/Foundation.h>
#import <assert.h>

@interface NSWorkspace : NSObject
+ (instancetype)sharedWorkspace;
@end
#ifndef SHACK_X86_GUEST
#import "../../shims/AppKit/ShackSafetyNet.h"
@implementation NSWorkspace
SHACK_SAFETY_NET
+ (instancetype)sharedWorkspace { return [self new]; }
@end
#endif

@interface NSWorkspace (Probe)
- (id)unknownFlags:(NSUInteger)flags length:(NSUInteger)length object:(id)obj;
+ (id)unknownOptions:(NSUInteger)options;
- (BOOL)launchAppWithBundleIdentifier:(NSString *)bundleID options:(NSUInteger)options
       additionalEventParamDescriptor:(id)descriptor launchIdentifier:(NSNumber **)identifier;
@end

int main(void) {
    @autoreleasepool {
        NSWorkspace *ws = [NSWorkspace sharedWorkspace];
        SEL sel = @selector(unknownFlags:length:object:);
        assert(![ws respondsToSelector:sel]);
        NSMethodSignature *sig = [ws methodSignatureForSelector:sel];
        assert(sig.numberOfArguments == 5 && !strcmp(sig.methodReturnType, @encode(id)));
        for (NSUInteger i = 2; i < sig.numberOfArguments; i++)
            assert(!strcmp([sig getArgumentTypeAtIndex:i], @encode(NSUInteger)));
        assert(![ws unknownFlags:0x10 length:0x10000 object:@"unused"]);
        assert(![NSWorkspace unknownOptions:0x10000]);
        assert(![ws respondsToSelector:sel]);
        assert(![ws methodSignatureForSelector:NSSelectorFromString(@"_privateProbe:")]);
        assert(![ws methodSignatureForSelector:NSSelectorFromString(@"shack_probe:")]);
#ifdef SHACK_X86_GUEST
        NSNumber *identifier = @42;
        assert(![ws launchAppWithBundleIdentifier:@"com.example.MissingApplication" options:0x10000
                  additionalEventParamDescriptor:nil launchIdentifier:&identifier]);
        assert(!identifier);
#endif
        puts("AppKit forwarding ok");
    }
}
