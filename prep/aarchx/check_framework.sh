#!/bin/bash
# Run with a patched, built AArchX and its x86_64 runtime.
set -euo pipefail
cd "$(dirname "$0")/../.."
a=$(cd "${1:-vendor/AArchX}" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fw="$work/Probe.framework"
mkdir -p "$fw/Resources"
cat > "$fw/Resources/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>org.example.IntelProbe</string>
<key>CFBundleExecutable</key><string>Probe</string>
<key>CFBundlePackageType</key><string>FMWK</string>
</dict></plist>
PLIST
cat > "$work/Probe.m" <<'OBJC'
#import <Foundation/Foundation.h>
@interface TranslatedProbe : NSObject @end
@implementation TranslatedProbe @end
OBJC
cat > "$work/main.m" <<'OBJC'
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <signal.h>
#import <errno.h>
int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 2 || !dlopen(argv[1], RTLD_LAZY)) return 1;
        Class cls = NSClassFromString(@"TranslatedProbe");
        NSBundle *bundle = [NSBundle bundleForClass:cls];
        if (!cls || ![bundle.bundlePath.lastPathComponent isEqual:@"Probe.framework"]) return 2;
        if ([bundle classNamed:@"TranslatedProbe"] != cls) return 3;
        if ([NSBundle bundleForClass:NSObject.class] == bundle) return 4;
        if (sigignore(SIGPIPE) || signal(SIGPIPE, SIG_DFL) != SIG_IGN) return 5;
        if (sigignore(-1) != -1 || errno != EINVAL) return 6;
        puts("x86 framework and sigignore passed");
    }
}
OBJC
clang -arch x86_64 -dynamiclib -framework Foundation "$work/Probe.m" -o "$fw/Probe"
clang -arch x86_64 -Wno-deprecated-declarations -framework Foundation "$work/main.m" -o "$work/main"
clang -arch x86_64 -O2 prep/aarchx/check_ordered.c -o "$work/ordered"
clang -arch x86_64 -O2 -fno-builtin-cabs prep/aarchx/check_cabs.c -o "$work/cabs"
# Build against synthetic libraries whose install names are unavailable to the guest.
# Keep the unused load commands, just as in the x86_64 AIR framework.
agl=/System/Library/Frameworks/AGL.framework/Versions/A/AGL
echo 'int aglProbe(void) { return 42; }' > "$work/dependency.c"
echo 'int unused(void) { return 1; }' > "$work/unused.c"
echo 'extern int aglProbe(void); int uses(void) { return aglProbe(); }' > "$work/uses.c"
clang -arch x86_64 -dynamiclib -install_name "$agl" "$work/dependency.c" -o "$work/agl.dylib"
clang -arch x86_64 -dynamiclib -install_name "$work/Absent.dylib" "$work/dependency.c" -o "$work/other.dylib"
clang -arch x86_64 -dynamiclib "$work/unused.c" -Wl,-needed_library,"$work/agl.dylib" -o "$work/unused.dylib"
clang -arch x86_64 -dynamiclib "$work/unused.c" -Wl,-needed_library,"$work/other.dylib" -o "$work/missing.dylib"
clang -arch x86_64 -dynamiclib "$work/uses.c" "$work/agl.dylib" -o "$work/uses.dylib"
cat > "$work/load.c" <<'C'
#include <dlfcn.h>
#include <stdio.h>
#include <string.h>
static int rejects(const char *path, const char *reason) {
    if (dlopen(path, RTLD_LAZY)) return 0;
    const char *error = dlerror();
    if (error && strstr(error, reason)) return 1;
    fprintf(stderr, "expected %s, got %s\n", reason, error ? error : "(no error)");
    return 0;
}
int main(int argc, char **argv) {
    if (argc == 2) return !rejects(argv[1], "Library not loaded: /System/Library/Frameworks/AGL.framework/");
    if (argc != 4) return 2;
    if (!rejects(argv[1], "Symbol not found: _aglProbe")) return 3;
    if (!rejects(argv[2], "Absent.dylib")) return 4;
    if (!dlopen(argv[3], RTLD_LAZY)) return 5;
    puts("unused AGL allowed, required AGL and unrelated missing library rejected");
    return 0;
}
C
clang -arch x86_64 "$work/load.c" -o "$work/load"
export OCERZ_APIDB="$a/runtime/apis" OCERZ_GUEST_ROOT="$a/runtime/guest"
export OCERZ_JIT_POOL_MB=512 OCERZ_ARENA_GB=16
run_checked() {
    perl -e 'alarm 15; exec @ARGV' "$a/ocerz" -native "$@"
}
run_checked "$work/main" "$fw/Probe"
run_checked "$work/cabs"
OCERZ_STUB_MISSING=1 run_checked "$work/load" "$work/uses.dylib" "$work/missing.dylib" "$work/unused.dylib"
OCERZ_NO_HOST_ONLY_DEP=1 run_checked "$work/load" "$work/unused.dylib"
export OCERZ_NO_PLAIN_MEM=1
run_checked "$work/ordered"
export OCERZ_ALIGN_TEST_ALL=1
run_checked "$work/ordered"
