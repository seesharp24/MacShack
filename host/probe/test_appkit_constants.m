// clang -fobjc-arc -framework Foundation host/probe/test_appkit_constants.m -o /tmp/appkit-constants && /tmp/appkit-constants
#import <assert.h>
#import <dlfcn.h>
#define SHACK_CONSTANTS_TEST 1
#import "../../shims/AppKit/Constants.m"

// Resolve the reference symbol from AppKit itself, independently of the shim.
static void check(void *appKit, const char *name, NSString *actual) {
    NSString * __unsafe_unretained *reference = (NSString * __unsafe_unretained *)dlsym(appKit, name);
    assert(reference && [actual isEqualToString:*reference]);
}

int main(void) {
    @autoreleasepool {
        void *appKit = dlopen("/System/Library/Frameworks/AppKit.framework/AppKit", RTLD_LAZY | RTLD_LOCAL | RTLD_FIRST);
        assert(appKit);
#define CHECK(name) check(appKit, #name, name)
        CHECK(NSHTMLPboardType);
        CHECK(NSRTFPboardType);
        CHECK(NSTIFFPboardType);
        CHECK(NSURLPboardType);
        CHECK(NSFilenamesPboardType);
        CHECK(NSPrintCopies);
        CHECK(NSWorkspaceRecycleOperation);
        CHECK(NSMenuDidSendActionNotification);
        CHECK(NSWorkspaceDidMountNotification);
        CHECK(NSWorkspaceDidUnmountNotification);
#undef CHECK
        // Match AIR's registration order. MacShack aliases the first type for GameMaker.
        NSMutableArray *types = [NSMutableArray array];
        [types addObject:NSStringPboardType];
        [types addObject:NSHTMLPboardType];
        [types addObject:NSRTFPboardType];
        [types addObject:NSTIFFPboardType];
        [types addObject:NSURLPboardType];
        [types addObject:NSFilenamesPboardType];
        assert([NSSet setWithArray:types].count == 6);
        assert([types.firstObject isEqualToString:NSPasteboardTypeString]);
        puts("AppKit data imports and six drag types ok");
    }
}
