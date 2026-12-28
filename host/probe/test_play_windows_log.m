// clang -fobjc-arc -Ihost -Iplay host/probe/test_play_windows_log.m -framework Foundation -o /tmp/t && /tmp/t
#import "PlayWindowsLog.h"
#import <assert.h>

int main(void) {
    @autoreleasepool {
        NSFileManager *fm = NSFileManager.defaultManager;
        NSString *root = [NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
        assert([fm createDirectoryAtPath:[root stringByAppendingPathComponent:@"Logs"]
             withIntermediateDirectories:YES attributes:nil error:NULL]);
        assert(!PlayWindowsLog(root).length);
        NSString *run = [root stringByAppendingPathComponent:@"Logs/play-run.txt"];
        NSString *status = [root stringByAppendingPathComponent:@"engine-status.txt"];
        NSString *log = [root stringByAppendingPathComponent:@"madeira-log.txt"];
        assert([@"Windows: pool ready\n" writeToFile:run atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        assert([PlayWindowsLog(root) containsString:@"pool ready"]);
        assert([@"footprint 421 MB\n" writeToFile:status atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        NSMutableString *large = [NSMutableString stringWithString:@"first line\n"];
        [large appendString:[@"A" stringByPaddingToLength:300000 withString:@"B" startingAtIndex:0]];
        [large appendString:@"\nWine code=c0000005\n-AUTH_PASSWORD=fake-secret\nlast line Ω\n"];
        assert([large writeToFile:log atomically:YES encoding:NSUTF8StringEncoding error:NULL]);
        NSString *text = PlayWindowsLog(root);
        assert([text containsString:@"pool ready"] && [text containsString:@"footprint 421 MB"]);
        assert([text containsString:@"code=c0000005"] && [text containsString:@"last line Ω"]);
        assert([text containsString:@"<masked>"] && ![text containsString:@"fake-secret"]);
        assert(text.length < 1024 && ![text containsString:@"first line"]);
        assert([large isEqualToString:[NSString stringWithContentsOfFile:log encoding:NSUTF8StringEncoding error:NULL]]);
        assert([@"café" writeToFile:log atomically:YES encoding:NSISOLatin1StringEncoding error:NULL]);
        assert([PlayWindowsLog(root) containsString:@"café"]);
        assert([fm removeItemAtPath:log error:NULL]);
        assert([fm createSymbolicLinkAtPath:log withDestinationPath:run error:NULL]);
        assert(![PlayWindowsLog(root) containsString:@"madeira-log.txt"]);
        assert([fm removeItemAtPath:root error:NULL]);
        puts("Windows log export, size bounds, missing files, encoding and masking passed");
    }
}
