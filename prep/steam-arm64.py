"""Generate an isolated Steam and Local Games project for native arm64 games."""
import argparse
import os
import plistlib
from pathlib import Path
import re
import shutil
import subprocess

root = Path(__file__).resolve().parents[1]
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument('destination', type=Path, help='fresh project directory')
parser.add_argument('openssl', type=Path, help='OpenSSL 3.6.3000 ios-arm64/OpenSSL.framework')
parser.add_argument('--intel', action='store_true', help='Include AArchX and first-launch x86_64 runtime setup in Play')
args = parser.parse_args()
destination = args.destination.resolve()
if destination.exists():
    parser.error("Generate into a fresh build directory.")
if not (args.openssl / 'OpenSSL').is_file():
    parser.error("Pass the iOS arm64 OpenSSL.framework directory.")
info = plistlib.loads((args.openssl / 'Info.plist').read_bytes())
if info['CFBundleShortVersionString'] != '3.6.3000' or info['CFBundleSupportedPlatforms'] != ['iPhoneOS']:
    parser.error("Expected the OpenSSL 3.6.3000 device framework.")
if not (root / 'vendor/loopback/ios/deps/lib/libhenge_emproxy.a').is_file():
    parser.error("Run prep/loopback.sh first.")
if not (root / 'vendor/zsign/.git').exists():
    parser.error("Run git submodule update --init vendor/zsign first.")

# Copy only tracked project inputs. Leave local signing overrides, guest files
# and build outputs in the original checkout.
paths = subprocess.check_output([
    'git', 'ls-files', '-z', '--', 'host', 'jithelper', 'play', 'shims', 'vendor/StikJIT',
    'project.yml', 'Signing.xcconfig', 'MacShack.entitlements', 'prep/zsign-*.patch',
], cwd=root)
for name in os.fsdecode(paths).split('\0'):
    if not name:
        continue
    path = Path(name)
    if any(path.match(pattern) for pattern in
           ('ShackPython.*', 'ShackHeroic*', 'Heroic*.swift', 'ShackNode.*')):
        continue
    if name.startswith('host/probe/') and path.name not in ('signing_fixture.c', 'macshack-jit.js'):
        continue
    (destination / path).parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(root / path, destination / path)

for name in ('HengeJITHelper/HengeEMProxy.c', 'HengeJITHelper/HengeEMProxy.h', 'deps/lib/libhenge_emproxy.a'):
    path = Path('vendor/loopback/ios') / name
    (destination / path).parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(root / path, destination / path)
shutil.copytree(args.openssl, destination / 'vendor/OpenSSL.framework')

# Export the pristine pinned revision even if a full build applied patches in place.
zsign = destination / 'vendor/zsign'
zsign.mkdir()
rev = subprocess.check_output(['git', 'rev-parse', 'HEAD:vendor/zsign'], cwd=root, text=True).strip()
archive = subprocess.check_output(['git', 'archive', rev, 'src', 'LICENSE'], cwd=root / 'vendor/zsign')
subprocess.run(['tar', '-xf', '-'], input=archive, cwd=zsign, check=True)
for patch in ('zsign-library-entitlements.patch', 'zsign-ios-pages.patch'):
    subprocess.run(['git', 'apply', destination / 'prep' / patch], cwd=zsign, check=True,
                   env=dict(os.environ, GIT_CEILING_DIRECTORIES=str(destination)))


def remove(text, start, end, replacement=''):
    i = text.index(start)
    j = text.index(end, i + len(start))
    return text[:i] + replacement + text[j:]

if args.intel:
    # Pin the translator to the same submodule and patch as the full project.
    source = root / 'vendor/AArchX'
    if not (source / '.git').exists():
        parser.error('Run git submodule update --init vendor/AArchX first.')
    rev = subprocess.check_output(['git', 'rev-parse', 'HEAD:vendor/AArchX'], cwd=root, text=True).strip()
    target = destination / 'vendor/AArchX'
    target.mkdir()
    archive = subprocess.check_output(['git', 'archive', rev, 'src', 'include', 'LICENSE'], cwd=source)
    subprocess.run(['tar', '-xf', '-'], input=archive, cwd=target, check=True)
    subprocess.run(['git', 'apply', '--include=src/*', '--include=include/*', root / 'prep/aarchx/macshack.patch'],
                   cwd=target, check=True, env=dict(os.environ, GIT_CEILING_DIRECTORIES=str(destination)))

# Upstream uses a package for OpenSSL. Use the same version's iOS-device framework offline.
proj = destination / 'project.yml'
s = proj.read_text()
s = remove(s, 'packages:\n', '\nsettings:\n')
if not args.intel:
    s = remove(s, '  # Intel games:', '  ShackCarbon:')
s = remove(s, '      - path: prep/node/node-probe.js', '      - path: vendor/zsign/src')
s = remove(s, '      - package: OpenSSL', '      - target: MacShackJIT',
           '      - framework: vendor/OpenSSL.framework\n        embed: true\n')
# The native Steam launcher never needs to link the translator.
play, host = s.split('  MacShack:\n', 1)
def strip_ocerz(text):
    return re.sub(r'      - target: Ocerz[^\n]*\n        link: (?:true|false)\n        embed: false\n', '', text)
if args.intel:
    play = play.replace('      - path: play\n', '      - path: play\n      - path: host/ShackSteamSetup.m\n')
    play = play.replace('        OTHER_LDFLAGS: "-Wl,-U,_pthread_jit_write_protect_np"',
                        '        GCC_PREPROCESSOR_DEFINITIONS: "$(inherited) SHACK_PLAY_INTEL=1"\n'
                        '        OTHER_LDFLAGS: "-larchive -Wl,-U,_pthread_jit_write_protect_np"')
else:
    play = strip_ocerz(play)
s = play + '  MacShack:\n' + strip_ocerz(host)
# Keep the signing self-test used on first launch. The other probes require the
# optional Metal compiler or build macOS programs that the Steam build doesn't use.
s = remove(s, '    preBuildScripts:', '    postCompileScripts:')
s = remove(s, '      - name: Build probe fixtures', '    postCompileScripts:', '''      - name: Build on-device signing self-test
        script: |
          set -eu
          FW="$TARGET_BUILD_DIR/$FRAMEWORKS_FOLDER_PATH"
          mkdir -p "$FW"
          xcrun --sdk iphoneos clang -target arm64-apple-ios26.0 -dynamiclib -install_name @rpath/signing-fixture.dylib "$SRCROOT/host/probe/signing_fixture.c" -o "$FW/signing-fixture.dylib"
          codesign -f -s "${EXPANDED_CODE_SIGN_IDENTITY:--}" "$FW/signing-fixture.dylib"
        inputFiles: ["$(SRCROOT)/host/probe/signing_fixture.c"]
        outputFiles: ["$(TARGET_BUILD_DIR)/$(FRAMEWORKS_FOLDER_PATH)/signing-fixture.dylib"]
''')
s = remove(s, '          # metalgldrv (' if args.intel else '          cp -f "$BUILT_PRODUCTS_DIR/libOcerz.dylib"', '    settings:\n')
s = remove(s, '          # metalgldrv ', '        inputFiles:\n')
s = s.split('      - name: Install Python\n')[0]
s = s.replace(' "$BUILT_PRODUCTS_DIR"/libOcerz.dylib', '')
s = s.replace('codesign -f -s "$EXPANDED_CODE_SIGN_IDENTITY"', 'codesign -f -s "${EXPANDED_CODE_SIGN_IDENTITY:--}"')
if args.intel and not all(word in s for word in ('SHACK_PLAY_INTEL=1', 'ShackSteamSetup.m', '-larchive', 'target: Ocerz', 'libOcerz.dylib')):
    raise SystemExit('Incomplete Intel support in Play.')
if ('Ocerz' in s and not args.intel) or any(word in s for word in ['Python.xcframework', 'metalgldrv', 'prepare_catalog.py']):
    raise SystemExit('Review the project for new dependencies before generating the Steam build.')
proj.write_text(s)


def change(path, func):
    p = destination / 'host' / path
    p.write_text(func(p.read_text()))


def launcher(s):
    s = remove(s, '        capsule(heroicReady', '\n    }')
    return '\n'.join(line for line in s.split('\n') if not any(k in line for k in
        ('let heroicReady:', 'let heroic:', 'case .b: heroic()', 'static let heroicViolet')))

def launchview(s):
    s = s.replace(', heroic, heroicSetup }', ' }')
    s = s.replace('heroicReady: HeroicKit.installedDir != nil, ', '').replace('heroic: openHeroic, ', '')
    s = remove(s, '            // Heroic Games Launcher:', '\n            }\n        }')
    s = remove(s, '    // Set up: Heroic opens', '    // Set up and current:')
    return re.sub(r'        if ShackHeroic.shared\(\).everStarted.*\n', '', s)

def model(s):
    s = remove(s, '    // Heroic', '    static var heroicNode:')
    s = remove(s, '    static var heroicNode:', '\n')
    s = remove(s, '        // `--node-probe`', '        if let exe = value("--play-run")')
    return re.sub(r'error = HeroicKit.plainWords\(failure.localizedDescription\).*', 'error = failure.localizedDescription', s)

def loader(s):
    s = s.replace('#import "ShackHeroic.h"\n','')
    return remove(s, '    // Steam and Heroic never share', '    NSString *logs =',
                  '    atomic_store(&gSteamStarted, YES);\n')


def signing_fixture(s):
    # Install the fixture as ordinary nested code, for the same independent
    # signing/validation as every other iOS dynamic library.
    lookup = '[gHostBundle URLForResource:@"signing-fixture" withExtension:@"dylib"]'
    if s.count(lookup) != 1:
        raise SystemExit('Review the signing self-test path.')
    return s.replace(lookup, '[gHostBundle.privateFrameworksURL URLByAppendingPathComponent:@"signing-fixture.dylib"]')


change('Launcher.swift', launcher)
change('LauncherView.swift', launchview)
change('AppModel.swift', model)
change('ShackLoader.m', loader)
change('ShackSigner.mm', signing_fixture)
change('MacShack-Bridging-Header.h', lambda s: re.sub(r'#import "Shack(?:Heroic|Python|Node).h"\n','',s))
subprocess.run(['xcodegen', 'generate'], cwd=destination, check=True)
