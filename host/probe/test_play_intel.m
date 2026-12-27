// From the root of the fork:
// clang -fobjc-arc -DSHACK_PLAY_INTEL=1 -Ihost -framework Foundation -larchive host/probe/test_play_intel.m host/ShackSteamSetup.m -o /tmp/test-kit
// /tmp/test-kit macshack-prebuilt-deps.tar.gz
#import "../../play/PlayIntel.m"

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 2) return 2;
        NSString *base = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        NSString *root = [base stringByAppendingPathComponent:@"AArchX"];
        NSFileManager *fm = NSFileManager.defaultManager;
        NSString *archive = @(argv[1]);
        NSString *failure = installArchive(archive, [base stringByAppendingPathComponent:@"stage"], root);
        if (failure || !verifiedRuntime(root)) { NSLog(@"Install failed %@", failure); return 1; }
        if (PlayPrepareIntel(root, ^{ abort(); })) return 1; // verified cache never downloads
        if ([fm fileExistsAtPath:[root stringByAppendingPathComponent:@"guest32"]] ||
            [fm fileExistsAtPath:[root stringByAppendingPathComponent:@"apis32"]]) return 1;
        NSString *broken = [base stringByAppendingPathComponent:@"bad.tar.gz"];
        NSMutableData *bytes = [[NSData dataWithContentsOfFile:archive] mutableCopy];
        ((uint8_t *)bytes.mutableBytes)[42] ^= 1;
        if (![bytes writeToFile:broken atomically:YES] ||
            !installArchive(broken, [base stringByAppendingPathComponent:@"bad"], root) ||
            !verifiedRuntime(root)) return 1;
        NSString *lib = [root stringByAppendingPathComponent:@"guest/usr/lib/libstdc++.6.dylib"];
        if (![[NSData data] writeToFile:lib atomically:YES] || verifiedRuntime(root)) return 1;
        failure = installArchive(archive, [base stringByAppendingPathComponent:@"repair"], root);
        if (failure || !verifiedRuntime(root)) { NSLog(@"Repair failed %@", failure); return 1; }
        [fm removeItemAtPath:base error:NULL];
        puts("Intel kit install, offline reuse, archive rejection, cache damage and repair passed");
        return 0;
    }
}
