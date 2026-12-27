#import "PlayIntel.h"
#if SHACK_PLAY_INTEL
#import "ShackSteamSetup.h"
#import <CommonCrypto/CommonDigest.h>

// Jfishin/MacShack prebuilt-deps. Only AArchX's x86_64 guest files go into
// the private cache. libOcerz is native iOS code and ships signed in Play.
static NSString *const releaseURL = @"https://github.com/Jfishin/MacShack/releases/download/prebuilt-deps/macshack-prebuilt-deps.tar.gz";
static NSString *const archiveSHA = @"1a25c130e82d0f6ab071aac85357e7855e3041da14b3d9987e73b8a12ca4899d";
static NSString *const runtimeSHA = @"5e698adcf57e276ba00018f3d241008e4a5fa757df7f883bca7b610707f18bdd";

static NSString *sha256(NSData *data) {
    if (!data || data.length > UINT32_MAX) return nil;
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, digest);
    char hex[2 * CC_SHA256_DIGEST_LENGTH + 1];
    for (NSUInteger i = 0; i < sizeof digest; ++i) snprintf(hex + 2*i, 3, "%02x", digest[i]);
    return @(hex);
}

// Sorted relative paths and hashes detect incomplete installs and changed
// files on later launches, including when the phone is offline.
static BOOL verifiedRuntime(NSString *root) {
    NSFileManager *fm = NSFileManager.defaultManager;
    if (![[fm attributesOfItemAtPath:root error:nil].fileType isEqual:NSFileTypeDirectory]) return NO;
    NSArray *files = [fm subpathsOfDirectoryAtPath:root error:nil];
    NSMutableString *manifest = [NSMutableString string];
    for (NSString *rel in [files sortedArrayUsingSelector:@selector(compare:)]) {
        NSString *file = [root stringByAppendingPathComponent:rel];
        NSDictionary *attrs = [fm attributesOfItemAtPath:file error:nil];
        if ([attrs.fileType isEqual:NSFileTypeDirectory]) continue;
        if (![attrs.fileType isEqual:NSFileTypeRegular] || attrs.fileSize > 4*1024*1024) return NO;
        @autoreleasepool {
            NSString *hash = sha256([NSData dataWithContentsOfFile:file]);
            if (!hash) return NO;
            [manifest appendFormat:@"%@ %@\n", rel, hash];
        }
    }
    return [sha256([manifest dataUsingEncoding:NSUTF8StringEncoding]) isEqual:runtimeSHA];
}

static NSString *fetchArchive(NSString *dest) {
    NSURLSessionConfiguration *cfg = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    cfg.timeoutIntervalForRequest = 25;
    cfg.timeoutIntervalForResource = 60;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:cfg];
    dispatch_semaphore_t done = dispatch_semaphore_create(0);
    __block NSString *failure;
    NSURLSessionDownloadTask *task = [session downloadTaskWithURL:[NSURL URLWithString:releaseURL]
        completionHandler:^(NSURL *url, NSURLResponse *response, NSError *error) {
            NSInteger status = [(NSHTTPURLResponse *)response statusCode];
            if (error) failure = error.localizedDescription;
            else if (!url || status != 200 || ![response.URL.scheme isEqual:@"https"])
                failure = [NSString stringWithFormat:@"Intel runtime download failed (HTTP %ld)", (long)status];
            else if (![NSFileManager.defaultManager moveItemAtPath:url.path toPath:dest error:&error])
                failure = error.localizedDescription;
            dispatch_semaphore_signal(done);
        }];
    [task resume];
    dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER); // bounded by session resource timeout, off main
    [session finishTasksAndInvalidate];
    return failure;
}

static NSString *installArchive(NSString *archive, NSString *stage, NSString *root) {
    NSFileManager *fm = NSFileManager.defaultManager;
    if ([fm attributesOfItemAtPath:archive error:nil].fileSize != 11360201 ||
        ![sha256([NSData dataWithContentsOfFile:archive]) isEqual:archiveSHA])
        return @"Intel runtime archive verification failed";
    NSString *failure = ShackUnpackIntelRuntime(archive, stage);
    if (failure) return failure;
    if (!verifiedRuntime(stage)) return @"Intel runtime file verification failed";
    NSError *error = nil;
    if ([fm fileExistsAtPath:root]) {
        if (![fm replaceItemAtURL:[NSURL fileURLWithPath:root] withItemAtURL:[NSURL fileURLWithPath:stage]
                   backupItemName:nil options:0 resultingItemURL:nil error:&error]) return error.localizedDescription;
    } else if (![fm moveItemAtPath:stage toPath:root error:&error]) return error.localizedDescription;
    return nil;
}

NSString *PlayPrepareIntel(NSString *root, void (^downloading)(void)) {
    if (verifiedRuntime(root)) return nil;
    downloading();
    NSString *temp = [root.stringByDeletingLastPathComponent stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSString *archive = [temp stringByAppendingPathComponent:@"prebuilt.tar.gz"];
    NSFileManager *fm = NSFileManager.defaultManager;
    NSError *error = nil;
    if (![fm createDirectoryAtPath:temp withIntermediateDirectories:YES attributes:nil error:&error])
        return error.localizedDescription;
    NSString *failure = fetchArchive(archive);
    if (!failure) failure = installArchive(archive, [temp stringByAppendingPathComponent:@"runtime"], root);
    [fm removeItemAtPath:temp error:nil];
    return failure;
}
#endif
