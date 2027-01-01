# Intel (x86_64) Mac games: AArchX

`vendor/AArchX` is [mont127/AArchX](https://github.com/mont127/AArchX) (LGPL-2.1, binary `ocerz`),
an x86_64 Mach-O -> arm64 translator with its own loader, mini-dyld, JIT, Darwin syscalls and
Objective-C bridge. Only its **native mode** is usable on iOS: it synthesizes x86 stub images for
system libraries and bridges each call to the arm64 framework, so no Rosetta x86 shared cache is
needed. Cache mode maps Rosetta's cache and exists only on a Mac.

The pinned commit is 4722b7b8 of mont127/AArchX (its main at version 0.7.3), which carries MacShack's earlier fixes
and m32. `macshack.patch` (a diff against 4722b7b8, without test binaries) holds what iOS needs, the m32 fixes Batman:
Arkham Asylum needs from the MW3 and L4D2 series (upstream after 0.7.3), and the phone-proven fixes not upstream; the
iOS changes are marked `MacShack:` in the source:

- from mont127/AArchX#13 and #14 (MW3, L4D2), the m32 fixes for calls Batman makes: `dispatch_once` with i386's 4-byte
  predicate; Objective-C `...Objects:count:` arrays; `execv`/`execve`; double and float variables
  (`kCFAbsoluteTimeIntervalSince1970`); `mmap` `MAP_FIXED` on 4 KB pages; 16-bit File Manager fork numbers
  (`FSOpenResourceFile`); `CFStringCreateWithFormat` and `ioctl` arguments; AudioQueue output; `gethostbyname`; CFUUID
  byte constructors; `IOCreatePlugInInterfaceForService` answering unsupported; CFNumber's 4-byte types; run loop
  source and SystemConfiguration callback contexts; `pipe`; QuickTime and QuickDraw failing as on a Mac without them;
  mapped GL buffers mirrored in guest memory; a `FILE` that holds its descriptor; `SetFrontProcess` activating the
  app. The rest of the two series serves only MW3 and L4D2 and is left to those PRs
- iOS declarations: `include/ocerz/mach_vm_compat.h` (the iOS SDK's `mach_vm.h` is a bare `#error`, though
  libsystem_kernel exports every function; `pthread_jit_write_protect_np` becomes a no-op there) and
  `bootstrap_look_up`/`bootstrap_check_in` prototypes (no `servers/bootstrap.h` on iOS)
- dual-mapped JIT arena, as iOS requires: code runs from an executable mapping that is never writable, and every
  store into it goes through `a64_w`/`JW()` to a writable alias at a fixed offset. `OCERZ_JIT_POOL="<rx>,<rw>,<size>"`
  (hex) takes the host's pool (MacShack's `ShackJITPoolSetup`); `OCERZ_JIT_POOL_MB=<n>` builds one on the Mac, where a
  store that misses the alias faults exactly as it would on the phone
- native-mode memory that fits iOS: `OCERZ_ARENA_GB` sizes the identity arena (256 GB by default), and a non-PIE main
  is always slid into the arena on iOS (its low addresses are the host's, so the low shadow is never needed there)
- fixed Mach allocations claim just the requested guest pages. AIR releases part of a heap mapping with
  `vm_deallocate` and reserves it again with `vm_map`. Requiring a fresh trailing guard there refused the reservation
  whenever the next page was occupied. Allocations placed by the translator still get guards. Fixed requests
  overlapping existing data or guards still fail.
- `src/keymgr.c`: libkeymgr for hosts without one (old GCC C++ runtimes: FMOD Ex, Shovel Knight)
- an offline libcurl (iOS has none): every request on a multi handle ends at once with
  `CURLE_COULDNT_RESOLVE_HOST` (Feral's HTTP thread)
- `pthread_attr_setstacksize` rounds a guest's 4 KB-page size up to the host page (FMOD Studio's 72 KB mixer
  thread, refused by iOS)
- a fault recovery releases a JIT lock its thread still holds (`JITLOCK-RECOVER`; Akane)
- LAHF, the BCD ops, LOOP, PUSHA and POPA count as writers of the registers they change (diff32 seed 0x99)
- an `ldr`/`str` offset that does not encode aborts instead of corrupting the opcode
- i386 crash and abort reports print the guest's stack words and EBP chain
- the x87 TOP check after a slow run reads `ftop` through the control word (a byte `ldr` cannot reach its offset)
- `OCERZ_WILDDUMP=1` names the host function a wild fault hit (`dladdr` of pc and lr) and its argument registers
- m32 OpenGL: a pointer argument that is an offset into a bound buffer reaches GL as the offset
  (`tests/m32/glbufferoffset`), and buffer bindings are kept per context instead of asked of GL on every draw
- m32 JIT coverage (Batman's renderer ran millions of instructions a second in the interpreter): a shift by cl whose
  flags nothing reads no longer keeps the earlier flags live (shld/shrd); shifts, rotates, adc, sbb, setcc and
  mul/div with a memory operand run as load, register form, store; pushf, popf, movs, stos, shifts of ah-bh, haddps,
  rsqrtss and rcpss run translated (`docs/m32.md` lists their switches; diff32 covers each). Meant for upstream.
- a dylib without an export trie is indexed from LC_DYSYMTAB's iextdefsym and nextdefsym, which the symbol-table index
  read one field late (nextdefsym and iundefsym): with a local symbol first, Titan Souls' 2014 SDL2_image gave 1 of its
  44 exports and IMG_Load was stubbed (no textures). Meant for upstream.
- In native mode, unresolved C++ allocation imports through libc++ and weak lookups use the guest libc++abi
  operators before looking through unrelated libraries. This keeps a plug-in's string buffers compatible with
  libc++ when an engine exports its own allocator. Direct engine calls and already resolved definitions stay intact.

Not carried over from the old patch (no failing test on this base): the side-gap fusion check (`check_sidegap.c`
passes without it), the low-shadow fallback (it broke cache mode on the Mac; unreachable on iOS) and the bridged-call
page commit (Subnautica's GL upload; a host read of untouched guest memory works without it on the Mac). If a game
on the phone shows one of them, it comes back with that game as its test.

## Build (Mac)

`make apis` generates the API databases from the macOS SDK and reads its version with `xcrun --show-sdk-version`, which
the Command Line Tools SDK does not answer: point `DEVELOPER_DIR` at a full Xcode. MacShack's databases come from the
macOS 27 SDK (Xcode 27, a beta at the time of writing). The `prebuilt-deps` download in the main README carries them
ready-made.

```sh
git submodule update --init vendor/AArchX
cd vendor/AArchX && git apply ../../prep/aarchx/macshack.patch
export DEVELOPER_DIR=<path to Xcode 27>.app/Contents/Developer
make -j && make apis && bash tools/build_guest_cxx.sh   # guest x86 libc++ in runtime/guest
# make apis stops at DVDPlayback (gone from the macOS 27 SDK): run tools/sdkgen.sh --no-baseline <library> for the
# rest of tools/sdkgen/libraries (and --guest i386 <library> runtime/apis32 for APIS32_LIBS), then touch the stamps
bash tools/fetch_guest32_cxx.sh   # i386 libstdc++ and libgcc in runtime/guest32 (m32)
# (MacPorts has replaced the GCC 15.2 i386 archive it pins with 15.3: the prebuilt-deps download has the libraries)
bash ../../prep/aarchx/guest_libstdcxx.sh   # GNU libstdc++.6 (old Unity, Aragami, Blasphemous, Gungeon)
echo 'int ocerz_libstdcxx_shim;' > /tmp/stdcxx.c && G=runtime/guest/usr/lib
# libgcc_s.1 stand-in (FMOD links it, imports nothing): re-exports the guest libunwind
clang -arch x86_64 -dynamiclib -install_name /usr/lib/libgcc_s.1.dylib -nostdlib \
  -Wl,-reexport_library,$G/libunwind.1.dylib /tmp/stdcxx.c -o $G/libgcc_s.1.dylib
bash tests/run_dynamic_tests.sh && bash tests/run_native_tests.sh   # 134/134, 87/87
# Refill an interior slot, a full host page and the last slot before an existing guard.
clang -arch x86_64 -mmacosx-version-min=10.13 ../../prep/aarchx/check_vm_refill.c -o /tmp/check_vm_refill.x
OCERZ_NO_MMAP_HINT=1 OCERZ_ARENA_GB=16 ./ocerz -native /tmp/check_vm_refill.x   # vm refill ok
# MacShack checks: pthread_exit runs guest cleanup handlers; a non-PIE executable slides (scan rebase)
for t in check_cleanup.c check_nopie.m check_packmul.c check_l0loop.c check_builtins.c check_ssemisc.c check_dlsym_deps.c check_dlsym_ondemand.c check_cabs.c check_cfuuid.c check_printf_l.c check_mmx.c check_shiftcl.c check_stacksize.c check_sidegap.c; do clang -arch x86_64 -mmacosx-version-min=10.9 -framework Foundation -framework IOKit \
  -framework CoreFoundation -msse4.1 -Wl,-no_pie ../../prep/aarchx/$t -o /tmp/$t.x && ./ocerz -native /tmp/$t.x; done   # ran=11, nopie ok, packmul ok 48000, l0loop ok, builtins ok, ssemisc ok 90000, dlsym deps ok, dlsym ondemand ok, cabs ok 5.0, cfuuid ok, printf_l ok, mmx ok 2dab7468d93168e0 (same as -no-jit), shiftcl ok ea85a0352a21c4f6, stacksize ok, sidegap ok 3300000
clang -arch x86_64 -mmacosx-version-min=10.9 ../../prep/aarchx/check_curl.c -lcurl -o /tmp/curl.x && ./ocerz -native /tmp/curl.x   # curl offline ok
# the same with OCERZ_JIT_POOL_MB=1024 (and the test suites above): the dual-mapped arena the phone uses
```

After editing `vendor/AArchX`, regenerate the committed patch (it must stay byte-identical to a fresh build's diff):

```sh
cd vendor/AArchX && git add -N . && git diff -- . ':!runtime' ':!tests/unit/bin' ':!ocerz' > ../../prep/aarchx/macshack.patch; git reset -q
```

For x86_64 guest frameworks, the patch resolves a translated class to its owning framework,
so Adobe AIR finds its localized nibs. The guest implementation of `sigignore` also handles
the published API database's older stub. Alignment recovery uses the access width, including
on hosts that fault within a 16-byte region. Run `prep/aarchx/check_framework.sh` from the repo
root with a built translator and its runtime. An optional argument names a separate AArchX directory.
This test uses a generated framework, guest signal checks, five complex magnitudes and 192 memory
operations in each of two modes.

### Complex math on x86_64

The SDK generator maps C complex floats and doubles to `{ff}` and `{dd}` for the existing
aggregate bridge. This keeps a pair together when registers run out and lets the bridge move
the two components of a float between one Intel register and two ARM registers. It also
handles complex results and fields inside structures. The i386 path is unchanged.

The published 27.0 tables contain only the name and reason for a stub. For those downloads,
`ad_complex_sig` in `src/apidb.c` supplies the generated signatures of 44 libSystem functions
and 22 Accelerate sparse BLAS functions when the library, symbol and `complex` reason match.
The loader leaves full declarations intact. Long double and the two `_SparseSpMV_Complex_*`
functions that also need bitfield layout support remain unsupported.

On an Apple silicon Mac with the complex sparse BLAS APIs, run this from the fork root with
a patched AArchX build and the published runtime. To test the existing runtime alone, omit
the two generation steps and both table arguments.

```sh
tables=$(mktemp -d)
(cd vendor/AArchX && tools/sdkgen.sh --no-baseline libSystem "$tables" &&
  tools/sdkgen.sh --no-baseline Accelerate "$tables")
python3 -I prep/aarchx/check_complex.py vendor/AArchX vendor/AArchX/runtime/apis "$tables"
```

The probe checks that all 66 guest imports survived compilation and compares 388 results
per run against native arm64 in JIT and interpreter modes. The inputs include signed zero,
infinity and NaN. When the SDK changes, check the compatibility table against the newly
generated declarations before extending it.

### CoreVideo and Metal

CoreVideo exposes the Metal texture and buffer declarations only in Objective-C.
The SDK generator now reads the framework in that language. For the published 27.0
tables, the reader supplies the ten missing signatures only for the corresponding
CoreVideo `no-declaration` stubs. Existing function records and overrides keep
their original meaning. An installed Intel runtime can use this fix without a new download.

Run the following from MacShack on a Mac with Metal and macOS 15 or later.
The probe creates a two-plane video frame, wraps both planes as Metal textures,
checks the texture sizes and coordinates, and maps a BGRA pixel buffer to a Metal buffer.

```sh
(
  set -eu
  work=$(mktemp -d)
  for arch in arm64 x86_64; do
    clang -arch "$arch" -mmacosx-version-min=15.0 -O1 -fobjc-arc -framework CoreVideo \
      -framework Metal -framework Foundation prep/aarchx/check_cvmetal.m -o "$work/$arch"
  done
  "$work/arm64" > "$work/expected"
  export OCERZ_TCACHE=off OCERZ_JIT_POOL_MB=512 OCERZ_ARENA_GB=16
  vendor/AArchX/ocerz -native "$work/x86_64" > "$work/jit"
  vendor/AArchX/ocerz -native -no-jit "$work/x86_64" > "$work/interpreter"
  cmp "$work/expected" "$work/jit"
  cmp "$work/expected" "$work/interpreter"
  cat "$work/expected"
)
```

### C++ allocator check

From the MacShack repository, run the following with a built translator and its guest C++ libraries.

```sh
OCERZ_JIT_POOL_MB=512 python3 -I prep/aarchx/check_cxx_allocator.py vendor/AArchX
```

The test loads an engine with its own allocation functions, then opens a plug-in that allocates scalars
and arrays and grows a heap-backed string. The engine counts calls so the check can detect a mismatched
allocator without making an invalid free. It exercises classic and chained fixups with JIT and interpreter.

### Framework loading

Adobe AIR links the legacy macOS AGL framework without using its symbols. On iOS the shared cache
has no entry for AGL. During native-mode `dlopen`, the patch allows the exact versioned system AGL
load command to proceed to binding. A required AGL import still fails, even with
`OCERZ_STUB_MISSING=1`. The framework probe checks this, an unrelated missing library and the
`OCERZ_NO_HOST_ONLY_DEP=1` opt-out. Use `--shack-env=OCERZ_DLPATH=1` to trace dependency errors.

Other MacShack tools here:

- `check_steam_api.c`: an Intel game's own Steam API under AArchX, compared with Rosetta (Steam running; steps in its
  header, expect `steam api ok` and Rosetta's hash).
- `gaps.py "Game.app"`: the Intel counterpart of `shackprep.py gaps2`. It sorts every import of a game's x86_64 Mach-Os
  by what native mode would do with it (bridged, missing on the host, stub, not in the database); usage in its header.
- `smoke.sh [game...]`: runs the Intel games in its own list (Shovel Knight, Cyber Shadow, Gravity Circuit, Akane,
  Blasphemous, Hades) for 30 s each in native mode, from the Mac's Steam library (`STEAM_LIBRARY` names a second
  library's `steamapps/common`); logs in `build/aarchx-smoke/`. `SECS` changes the time; `DIAG=1` dumps guest threads
  and native stacks near the end.

What runs, Mac and device: [docs/compat-status.md](../../docs/compat-status.md).

## iOS port

AArchX builds and links for `arm64-apple-ios26.0` with no undefined symbols
(`include/ocerz/mach_vm_compat.h`: the iOS SDK's `mach_vm.h` is a bare `#error`, though
libsystem_kernel exports every function; `pthread_jit_write_protect_np` is a no-op there because the
arena is always the host's dual-mapped pool). `OCERZ_ARENA_GB=<n>` shrinks native mode's 256 GB
identity arena (tested at 4 and 16 GB). API databases and the guest C++ runtime are found through
`OCERZ_APIDB` and `OCERZ_GUEST_ROOT`, so they can live in the app bundle.

On iOS, AArchX also relies on: bundle identity through MacShack's hooks (`ocerz_bridge_set_host_symbol` ->
`ShackHookForGuestSymbol`), textual framework-path matching (no macOS framework exists on iOS to follow symlinks
through), guest `gl*` through `ShackGLGetProcAddress`, and `shims/AppKit/ShackGLLegacy.m` (fixed-function client
arrays, ARB shader objects, GLSL 1.x, desktop extension names).

Device test: copy the `.app` to `Documents/Staging`, write an `.args` with `--shack-env=SHACK_OPENGL=1` (GL games) and
`--shack-env=OCERZ_FPS=1` (frame counter), launch with `--prepare "<Name>"`, then `--launch "<Name>"`; the log is
`Documents/Logs/<exe>.log`, and `pymobiledevice3 developer dvt screenshot` takes a picture.

MacShack integration:

- `project.yml` target `Ocerz` builds `vendor/AArchX/src` as `libOcerz.dylib` (a separate dylib keeps the
  LGPL library replaceable), `main.c`'s `main` renamed `ocerz_main`; the embed phase copies
  `runtime/apis` and `runtime/guest` (and `apis32`/`guest32` for m32) to `MacShack.app/AArchX/` when they exist.
- `ShackInstaller`: an x86_64-only (or i386-only) main executable installs as `translate: x86_64` (or `i386`) with
  `requiresJIT`; nothing is prepared or signed, since AArchX reads the original Mach-Os as data and only runs code it
  generates into the pool. Its code root is its `Documents/Games` folder. (`test_installer.py` checks it.)
- `ShackLoader`: after `ShackJITPoolSetup`, a translated game runs `ocerz_main -native <exe> <args>` on
  the 64 MB `guest-main` thread with `OCERZ_JIT_POOL` (from `SHACK_JIT_POOL`), `OCERZ_ARENA_GB` (the largest of 16, 8
  or 4 GB that leaves 4 GB of address space free beside it), `OCERZ_STUB_MISSING=1` (an import no bridge covers becomes
  a logged stub), `OCERZ_APIDB`/`OCERZ_GUEST_ROOT` in the bundle, and `ocerz_bridge_set_host_open` answering each macOS
  install name with the library `+[ShackPrep hostLibraryForInstallName:]` maps it to (the same shim or
  iOS framework an arm64 game's load command is rewritten to).
- The pool is `--shack-jit-mb` (Intel games default to 512 MB, MonoKickstart games to 1 GB); raise it if AArchX logs
  "JIT code arena full". A full pool is rewound and reused (AArchX retranslates).

## Tips

- `OCERZ_BRIDGELOG_MATCH=open|stat` (words separated by `|`) prints each matching call's first argument as a string.
- Mono's `MONO_LOG_LEVEL=debug MONO_LOG_MASK=dll` (devicectl `--environment-variables`, or `--shack-env=`) shows each
  P/Invoke that fails to resolve.
- A slow Intel game: `--shack-env=OCERZ_PERFSTAT=1` names the ops left to the interpreter.
- Unity games on GL log compute and geometry shader errors (Subnautica's Waterscape) that can be harmless: on GL the
  game falls back to what it baked.
- More debugging variables and the bisection method: [docs/compat-playbook.md](../../docs/compat-playbook.md).

## 32-bit (i386) Mac games: m32 (experimental)

m32 runs i386-only Mac programs. No i386 game is confirmed playable on a device yet; Batman: Arkham Asylum (Feral)
launches. The code is `src/m32*.c` and `include/ocerz/m32*.h` in AArchX (upstream since mont127/AArchX#8), plus two hooks:
`main.c` routes an i386-only program to `m32_run`, and `ocerz_dyldapi_dispatch` hands a 32-bit cpu's trap to
`m32_trap`.

- The guest runs as i386 in a flat 4 GB window (`ocerz_mem_init(0, 4 GB)`); it never holds a host address. Host
  objects reach it as 8-byte handle cells at 0xE0000000-0xF0000000, guest objects with a host twin (CFSTR literals,
  CF-typed data it only takes the address of) as aliases (`m32_handle.c`).
- Imports from system libraries are addresses in the DYLDAPI trap window (`m32_bridge.c`); each export's two notations
  come from `runtime/apis32` (`make apis32`: `tools/sdkgen.sh --guest i386`, the SDK headers parsed as i386 10.14 beside
  arm64; read by `m32_db.c`). Guest-only classes: `s` C string, `P` one pointer written back, `W`/`V` one long written
  back, `Q` data whose layouts differ (needs a special). The generic crossing is `m32_cross.c`; hand-written ones are
  `m32_libsystem.c` (layouts, mmap, setjmp, signals, compiler-rt), `m32_stdio.c` (printf/scanf, heap, malloc zones,
  errno), `m32_thread.c` (pthreads with host twins, TLV), `m32_cf.c`, `m32_dyld.c` (dlopen, dyld APIs, images),
  `m32_gl.c` (mapped GL buffers, CGL), `m32_audio.c` (CoreAudio render callbacks: FMOD's output), `m32_zlib.c` (zlib
  and bzip2 streams). `m32_callback.c` lets host code call guest function pointers; `m32_leaf.c` serves hot small libc
  calls straight from the JIT, with no crossing.
- Objective-C 1 runtime for i386 guests: `m32_objc.c` (guest classes, proxies and paired host classes),
  `m32_objc_types.c` (type encodings), `m32_objc_exc.c` and `m32_catch.m` (setjmp-based `@try`, host NSExceptions
  rethrown into the guest), `m32_blocks.c` (blocks in both directions).
- C++ exceptions: `m32_unwind.c` is the Itanium two-phase unwinder over the guest images' `__eh_frame`, calling each
  frame's own personality routine in the guest.
- Guest dylibs load from `@executable_path`/`@loader_path`/`@rpath` and `runtime/guest32` (`OCERZ_GUEST32_ROOT`), with
  dyld-info or classic relocations (libgcc_s from MacPorts has no dyld info). Weak symbols coalesce to the first
  definition in load order, as dyld does.
- Heap: a dlmalloc mspace in the window (first segment `OCERZ_M32_HEAP_MB`, default 16 MB; more come as needed) until
  the program registers its own malloc zone (tcmalloc in Batman); then malloc and friends run the guest zone through
  generated i386 thunks and free goes by who owns the pointer.
- Guest GNU libstdc++: `prep/aarchx/guest32_libstdcxx.sh` (MacPorts GCC 15.2 i386 runtime, SHA-256 pinned).
- Diagnostics: `OCERZ_M32LOG=imports,calls,images` (also `keys`, `monitors`); `OCERZ_M32_KEEP_GOING=1` runs with
  unresolved imports.

Checks (Mac): `make apis32 && bash tests/m32/dbcheck.sh && make check-m32` (76 programs in `tests/m32`, prebuilt in `tests/m32/bin`, each with an
`.expected` output, built with `clang -arch i386 -Wl,-ld_classic` against generated stub `.tbd`s; `tests/m32/build.sh`
uses Xcode 26 from `/Applications/Xcode.app`, whose linker still links i386), also with `OCERZ_NOJIT=1`.
