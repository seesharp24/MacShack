// Run on an arm64 Mac from the fork root:
// clang -arch arm64 -Ihost host/probe/test_mono_image.c host/vendor/fishhook.c -o /tmp/mono-image && /tmp/mono-image
// Inspect a synthetic image without loading guest code or starting JIT.
#include "ShackTrapJIT.c"
#include <assert.h>

int main(void) {
    struct {
        struct mach_header_64 header;
        struct segment_command_64 text;
        struct section_64 strings;
        char data[128];
    } image = {
        .header = { .magic = MH_MAGIC_64, .cputype = CPU_TYPE_ARM64, .filetype = MH_DYLIB,
                    .ncmds = 1, .sizeofcmds = sizeof(image.text) + sizeof(image.strings) },
        .text = { .cmd = LC_SEGMENT_64, .cmdsize = sizeof(image.text) + sizeof(image.strings),
                  .segname = "__TEXT", .vmsize = sizeof(image), .filesize = sizeof(image), .nsects = 1 },
        .strings = { .sectname = "__cstring", .segname = "__TEXT", .size = sizeof(image.data) },
        .data = "mono_jit_init_version\0mono_runtime_invoke\0MONO_GC_PARAMS"
    };
    image.text.vmaddr = (uintptr_t)&image;
    image.strings.addr = (uintptr_t)image.data;
    image.strings.offset = (uint32_t)(image.strings.addr - image.text.vmaddr);
    const struct mach_header *mh = (const struct mach_header *)&image;
    const char *game = "/Prepared/Contents/MacOS/Game";
    assert(isMono(mh, game));
    assert(!isCoreCLR(mh, game));
    assert(!isMono(mh, "/Prepared/Contents/Resources/GodotSharp/Mono/lib/libmono-native.dylib"));
    image.header.flags = MH_DYLIB_IN_CACHE;
    assert(!isMono(mh, game));
    image.header.flags = 0;
    image.strings.size = sizeof("mono_jit_init_version\0mono_runtime_invoke");
    assert(!isMono(mh, game));
    image.strings.size = 0;
    assert(!isMono(mh, game));
    assert(isMono(mh, "/Prepared/Contents/MacOS/Game.bin.osx"));
    assert(isMono(mh, "/Prepared/Contents/Frameworks/libmonobdwgc-2.0.dylib"));
    puts("Mono image detection ok");
    return 0;
}
