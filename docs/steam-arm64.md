# Steam build for arm64 and optional Intel games

This configuration runs the Mac versions of **shapez 2** and **Slay the Spire 2** on iPad.
With the [Intel option](#enable-intel-mac-games-in-play), Play build 17 also runs
**[Cube Escape Collection](compat-status.md#cube-escape-collection)** through Steam on iPad.
It includes Steam, Local Games, the built-in JIT extension, support for Unity Mono, Godot Mono and Godot CoreCLR, and
the on-device signing self-test. By default the project generator omits AArchX, Heroic and its Python and Node
dependencies, metalgldrv, the optional Mono catalog and the other developer probes.
Use the [full project](../README.md#building) for those components.

## Generate a separate Xcode project

Start at the root of a clone of this fork. Use Xcode 26.4 or later, XcodeGen, Python 3,
Git and stable Rust. The first run downloads public dependencies. The commands below assume
fresh output directories under the ignored `build/` directory.

```sh
git submodule update --init vendor/zsign
rustup target add aarch64-apple-ios
prep/loopback.sh
git clone --depth 1 --branch 3.6.3000 https://github.com/krzyzanowskim/OpenSSL.git build/OpenSSL
python3 -I prep/steam-arm64.py build/steam/MacShack \
  build/OpenSSL/Frameworks/OpenSSL.xcframework/ios-arm64/OpenSSL.framework
```

The generator copies tracked source files and applies the two zsign patches to an isolated copy.
It leaves your working tree and local signing overrides alone. After editing the sources,
generate a new project in a fresh directory. Use the same directory throughout the build.

## Enable Intel Mac games in Play

For x86_64 support, initialize the translator and add `--intel` to the generation command above.
Use a fresh output directory. This option applies the pinned AArchX patch in the generated project
and builds a signed ARM64 `libOcerz.dylib` for Play. The parent launcher stays native.

```sh
git submodule update --init vendor/AArchX
python3 -I prep/steam-arm64.py --intel build/steam/MacShack \
  build/OpenSSL/Frameworks/OpenSSL.xcframework/ios-arm64/OpenSSL.framework
```

On the first Intel launch, Play downloads the [11 MB support archive](https://github.com/Jfishin/MacShack/releases/tag/prebuilt-deps)
over HTTPS. It checks the pinned archive digest and extracts only AArchX's macOS 27 APIs and x86_64 guest libraries.
A second digest covers all 186 extracted files. Later Intel launches use the verified private cache offline.
If the cache is cleared or damaged, launch with Internet access to restore it. A failed download returns
to the launcher with the reason in the Play report. Native games skip this step.

The translator reads guest libraries as Intel inputs. The iOS app contains the native translator
and its existing shims. The optional configuration covers 64-bit Intel Mac games only.
The active support archive comes from the upstream release identified in `play/PlayIntel.m`.
To update the pin, verify both the full archive and a manifest of relative paths, a space,
the lowercase SHA-256 of each file, and a newline, sorted by path.

## Compile and verify locally

These commands use the example bundle IDs and require no device, provisioning profile or signing identity.
The archive check signs temporary copies ad hoc, checks the binaries, libraries, entitlements and launch tips,
then extracts the archives and checks them again.

```sh
for scheme in MacShack MacShackPlay; do
  xcodebuild -project build/steam/MacShack/MacShack.xcodeproj -scheme "$scheme" \
    -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
    -derivedDataPath build/steam/DerivedData -jobs 2 -disableAutomaticPackageResolution -skipPackageUpdates \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= \
    ONLY_ACTIVE_ARCH=NO ARCHS=arm64 COMPILER_INDEX_STORE_ENABLE=NO \
    SWIFT_COMPILATION_MODE=incremental SWIFT_ENABLE_BATCH_MODE=YES build || break
done
python3 -I prep/steam-archive.py build/steam MacShack MacShackPlay
```

The resulting IPAs and verification summaries stay in `build/steam/archives/`.
Installing on a device requires development signing. For a direct Xcode build, follow the
[signing instructions](../README.md#build-and-install) in the generated project directory.
Use a consistent team and App Group for MacShack and Play.

## Test a game

Import the development certificate and RPPairing file in MacShack, connect WireGuard Loopback
and start the Mac version from Steam Big Picture. MacShack JIT runs Loopback Assist automatically.
Tap with four fingers in Play, then choose **Hide Controller**. The same gesture brings the menu back.
With Play 19 or later, check that tapping or holding the middle of either side reaches the game.
Rotate the device and try again. Only the four-finger tap should open the in-game menu.

For **Slay the Spire 2**, use Play build 7 or later. The [tested public beta](compat-status.md#fork-test-on-ipad)
used save format 27. If you already play on another device, match its Steam branch before opening a cloud save.

For [Brotato on Steam](compat-status.md#brotato-steam), use Play 26 or later. A full run on iPad
confirmed the fix for embedded Mono. To check JIT setup, look in `play-mac.txt` for the 128 MB request and `Brotato.log`
for `[ShackTrapJIT] stock Mono`.

The [Mac checks](../CONTRIBUTING.md#mac-side-checks) cover the session lifecycle and menu gesture.
To test Mono separately on Apple silicon, pass your own local copy of the Mac app.

```sh
python3 -I host/probe/mono/run.py --app "/path/to/shapez 2.app"
```

This runs generated delegates on four worker threads and checks that a delegate survives garbage collection.
It loads the game's Mono runtime and base libraries without starting Steam or the game.
