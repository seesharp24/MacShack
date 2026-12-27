#import <Foundation/Foundation.h>

// Unknown-selector safety net (ShackSafetyNet.m). Forwarding, not +resolveInstanceMethod:, so respondsToSelector:
// and KVC probes stay truthful (a resolver answers YES to every probe). An unknown message is logged once per
// class+selector and returns zero. ponytail: the return type is guessed as id, so a struct/float-returning
// selector gets garbage; implement those for real when they show in the log. Skips `_`/`shack_` selectors.
NSMethodSignature *ShackStubSignature(SEL sel);
void ShackStubInvoke(id self, NSInvocation *inv);
#define SHACK_SAFETY_NET \
- (NSMethodSignature *)methodSignatureForSelector:(SEL)s { return [super methodSignatureForSelector:s] ?: ShackStubSignature(s); } \
- (void)forwardInvocation:(NSInvocation *)i { ShackStubInvoke(self, i); } \
+ (NSMethodSignature *)methodSignatureForSelector:(SEL)s { return [super methodSignatureForSelector:s] ?: ShackStubSignature(s); } \
+ (void)forwardInvocation:(NSInvocation *)i { ShackStubInvoke(self, i); }
