#import <Foundation/Foundation.h>
#import <errno.h>
#import <sys/stat.h>
#import <unistd.h>

// Steam's App Group prefix can put a Unity audio plug-in beyond 255 bytes before FMOD
// even asks for its executable. Give the translated player a shorter spelling of the
// same app. Keep the directory structure so relative resources and dependencies work.
static inline NSString *ShackShortPluginRoot(NSString *app, NSString *tmp) {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSString *contents = [app stringByAppendingPathComponent:@"Contents"];
    if (![fm fileExistsAtPath:[contents stringByAppendingPathComponent:@"Resources/Data"]]) return nil;
    NSString *plugins = [contents stringByAppendingPathComponent:@"Plugins"];
    if (![fm fileExistsAtPath:[plugins stringByAppendingPathComponent:@"fmod.bundle"]])
        plugins = [contents stringByAppendingPathComponent:@"PlugIns"];
    if (![fm fileExistsAtPath:[plugins stringByAppendingPathComponent:@"fmod.bundle"]]) return nil;

    BOOL needsShortPath = NO;
    for (NSString *bundle in [fm contentsOfDirectoryAtPath:plugins error:NULL]) {
        if (![bundle.pathExtension isEqual:@"bundle"]) continue;
        NSString *path = [plugins stringByAppendingFormat:@"/%@/Contents/MacOS/%@", bundle, bundle.stringByDeletingPathExtension];
        if (strlen(path.fileSystemRepresentation) >= 256) { needsShortPath = YES; break; }
    }
    if (!needsShortPath || !tmp.isAbsolutePath) return nil;

    // One reusable link per install in Play's private tmp. Never replace a conflicting entry.
    struct stat st;
    char root[PATH_MAX], resolved[PATH_MAX];
    if (!realpath(app.fileSystemRepresentation, root) || stat(root, &st) || !S_ISDIR(st.st_mode)) return nil;
    NSString *link = [tmp stringByAppendingPathComponent:
                      [NSString stringWithFormat:@"Shack-%x-%llx.app", (unsigned)st.st_dev, (unsigned long long)st.st_ino]];
    const char *alias = link.fileSystemRepresentation;
    if (strlen(alias) >= strlen(app.fileSystemRepresentation)) return nil;
    if (symlink(root, alias) && errno != EEXIST) return nil;
    return realpath(alias, resolved) && !strcmp(root, resolved) ? link : nil;
}

// Called only after validating the desktop bundle's executable. Check the final target
// again so a stale link can never redirect a plug-in to a different file.
static inline NSString *ShackPluginAlias(NSString *alias, const char *root, const char *executable) {
    if (!alias.length || !root || !*root || !executable) return nil;
    size_t n = strlen(root);
    if (strncmp(root, executable, n) || executable[n] != '/') return nil;
    NSString *path = [alias stringByAppendingPathComponent:@(executable + n + 1)];
    char resolved[PATH_MAX];
    return realpath(path.fileSystemRepresentation, resolved) && !strcmp(resolved, executable) ? path : nil;
}
