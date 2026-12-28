#import <Foundation/Foundation.h>
#import "ShackMask.h"

// Madeira appends to its own log. Keep the newest complete lines even if the
// engine never returned its report to Play. Access only Play's fixed log files.
static inline NSString *PlayWindowsLog(NSString *documents) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSMutableString *report = [NSMutableString string];
    for (NSString *name in @[@"Logs/play-run.txt", @"engine-status.txt", @"madeira-log.txt"]) {
        NSString *path = [documents stringByAppendingPathComponent:name];
        NSDictionary *info = [fm attributesOfItemAtPath:path error:NULL];
        if (![info.fileType isEqual:NSFileTypeRegular] || !info.fileSize) continue;
        NSFileHandle *file = [NSFileHandle fileHandleForReadingAtPath:path];
        if (!file) continue;
        NSUInteger limit = [name isEqual:@"madeira-log.txt"] ? 256 * 1024 : 32 * 1024;
        unsigned long long offset = info.fileSize > limit ? info.fileSize - limit : 0;
        BOOL seek = [file seekToOffset:offset error:NULL];
        NSData *bytes = seek ? [file readDataUpToLength:limit error:NULL] : nil;
        [file closeAndReturnError:NULL];
        if (!bytes.length) continue;
        if (offset) {
            // Do not start partway through a UTF-8 character or a masked argument.
            NSRange lf = [bytes rangeOfData:[@"\n" dataUsingEncoding:NSUTF8StringEncoding]
                                    options:0 range:NSMakeRange(0, bytes.length)];
            if (lf.location == NSNotFound) continue;
            bytes = [bytes subdataWithRange:NSMakeRange(NSMaxRange(lf), bytes.length - NSMaxRange(lf))];
        }
        NSString *text = [[NSString alloc] initWithData:bytes encoding:NSUTF8StringEncoding]
                      ?: [[NSString alloc] initWithData:bytes encoding:NSISOLatin1StringEncoding];
        if (text.length) [report appendFormat:@"--- %@ (%@%@)\n%@\n", name, info.fileModificationDate,
                          offset ? @", tail" : @"", ShackMaskSecrets(text)];
    }
    return report;
}
