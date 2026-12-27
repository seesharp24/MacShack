#import <Foundation/Foundation.h>

#if SHACK_PLAY_INTEL
// Run on Play's launch queue, before installing guest hooks or requesting JIT.
// A nil return means the verified x86_64 runtime is available at root.
NSString *PlayPrepareIntel(NSString *root, void (^downloading)(void));
#endif
