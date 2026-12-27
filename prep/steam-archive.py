"""Make and audit local, ad hoc ARM64 archives. No profiles, Keychain IDs or device access."""
from pathlib import Path
import argparse, hashlib, json, os, plistlib, shutil, struct, subprocess, tempfile, zipfile

FIXTURE = "signing-fixture.dylib"
SHIMS = set("SteamClient AppKit Carbon CG CV IOKit Security System OpenGL CoreAudio AudioToolbox AVFoundation SwiftUI GameKit".split())
PARENT = "com.example.macshack"


def require(ok, what):
    if not ok:
        raise SystemExit(what)


def plist(path):
    return plistlib.loads(path.read_bytes())


def execute(*args):
    p = subprocess.run(args, capture_output=True)
    if p.returncode:
        raise SystemExit(f"Failed {args[0]} on {Path(args[-1]).name}: {p.stderr.decode(errors='replace')[:400]}")
    return p.stdout


def check_binary(binary):
    # Require a thin arm64 iOS executable or dynamic library and a device platform.
    with binary.open("rb") as f:
        magic, cpu, subtype, kind, count, size, _, _ = struct.unpack("<8I", f.read(32))
        require((magic,cpu,subtype&255) == (0xfeedfacf,0x0100000c,0) and kind in (2,6), f"Wrong Mach-O type {binary.name}")
        data = f.read(size)
    cursor = 0
    platforms, loads = [], []
    for _ in range(count):
        command, length = struct.unpack_from("<2I",data,cursor)
        require(8 <= length <= size-cursor,"Malformed command")
        if command == 0x32:
            platforms.append(struct.unpack_from("<I",data,cursor+8)[0])
        if command in (0xc,0x80000018,0x8000001f,0x80000023,0x20):
            start = struct.unpack_from("<I",data,cursor+8)[0]
            loads.append(data[cursor+start:cursor+length].split(b'\0')[0].decode())
        cursor += length
    require(cursor == size and platforms == [2], f"Wrong platform {binary.name}")
    return loads


def sign(node, ent=None):
    cmd = ["codesign","--force","--sign","-","--timestamp=none"]
    if ent is not None:
        cmd += ["--generate-entitlement-der","--entitlements",ent]
    execute(*cmd,node)
    execute("codesign","--verify","--strict",node)
    if ent:
        actual = plistlib.loads(execute("codesign","-d","--entitlements",":-",node))
        require(actual == plist(ent), f"Entitlements changed on {node.name}")


def check_fixture(path):
    require(path.is_file(), "Missing certificate onboarding self-test")
    require(path.read_bytes().count(struct.pack("<I", 0x13572468)) == 1,
            "The signing self-test requires one marker to replace")
    symbols = execute("/usr/bin/nm", "-gjU", path).splitlines()
    require(b"_shack_probe" in symbols, "Signing self-test function missing")
    names = execute("/usr/bin/otool", "-D", path).splitlines()
    require(names[-1] == ("@rpath/"+FIXTURE).encode(), "Unexpected signing fixture install name")


def audit(app, host, project):
    require(not list(app.rglob("embedded.mobileprovision")), "Unexpected provisioning profile")
    require(not any(p.is_symlink() for p in app.rglob("*")), "Unexpected symlink")
    require(not any(p.suffix in (".p12",".p8",".pem") for p in app.rglob("*")), "Unexpected credential file")
    meta = plist(app / "Info.plist")
    bid = PARENT if host else PARENT+".play"
    require(meta["CFBundleIdentifier"] == bid,"Expected the upstream local-only example ID")
    require(meta["CFBundleURLTypes"][0]["CFBundleURLSchemes"] == [bid], "Unexpected URL scheme")
    require(set(meta.get("CFBundleSupportedPlatforms",[])) == {"iPhoneOS"}, "Device builds only")
    expected_version = plist(project / ("host" if host else "play") / "Info.plist")
    require(all(meta[k] == expected_version[k] for k in ("CFBundleVersion", "CFBundleShortVersionString")),
            "Project and binary versions differ")
    fw = app / "Frameworks"
    dylibs = sorted(fw.glob("*.dylib"))
    expected = {f"libShack{s}.dylib" for s in SHIMS}
    if host:
        expected.add(FIXTURE)
        check_fixture(fw / FIXTURE)
        require(FIXTURE.encode() in (app / meta["CFBundleExecutable"]).read_bytes(),
                "Missing host reference to signing self-test")
    if not host and 'SHACK_PLAY_INTEL=1' in (project / 'project.yml').read_text():
        expected.add('libOcerz.dylib')
        require(b'Intel runtime: verified x86_64' in (app / 'MacShackPlay').read_bytes(), 'Missing Intel setup')
        exports = execute('/usr/bin/nm', '-gjU', fw / 'libOcerz.dylib').splitlines()
        for sym in (b'_ocerz_main', b'_ocerz_bridge_set_host_open', b'_ocerz_bridge_set_host_symbol'):
            require(sym in exports, 'Translator missing ' + sym.decode())
    require(set(p.name for p in dylibs) == expected,"Check library list")
    frameworks = sorted(fw.glob("*.framework"))
    require({p.stem for p in frameworks} == ({"OpenSSL","StikJIT"} if host else set()),"Check framework list")
    children = list(app.glob("PlugIns/*.appex"))
    require(len(children)==int(host),"Check count of helpers")
    if host:
        require(meta.get("LSApplicationQueriesSchemes")==[PARENT+".play"],"Play scheme unavailable")
        child = plist(children[0]/"Info.plist")
        require(child["CFBundleIdentifier"]==PARENT+".jit" and child["NSExtension"]["NSExtensionPointIdentifier"]=="com.apple.share-services","Unexpected helper")
        require(all(child[k]==meta[k] for k in ("CFBundleVersion","CFBundleShortVersionString")),"Helper version differs")
        helper = (children[0]/child["CFBundleExecutable"]).read_bytes()
        require(b"Loopback Assist: " in helper and b"internal ready" in helper,
                "Missing JIT loopback support")
        require((children[0]/"macshack-jit.js").read_bytes()==(project/"host/probe/macshack-jit.js").read_bytes(),
                "JIT script mismatch")
    else:
        code = (app/"MacShackPlay").read_bytes()
        require(b"four-finger menu tap" in code, "Missing gesture in Play")
        require(b"Tap anywhere in the game with four fingers to open the MacShack menu." in code and
                b"Choose Hide Controller for a clear view of the game." in code and
                b"middle of the screen's side edge" not in code, "Incorrect Play splash tips")
    nodes = dylibs + frameworks + children + [app]
    binaries = [p if p.is_file() else p/plist(p/"Info.plist")["CFBundleExecutable"] for p in nodes]
    for binary in binaries:
        for link in check_binary(binary):
            if link.startswith(("/System/Library/", "/usr/lib/", "@rpath/libswift")):
                continue
            require(link.startswith("@rpath/") and (fw/link[7:]).is_file(),f"{binary.name} unresolved {link}")
        execute("codesign","--verify","--strict",binary if binary.suffix=='.dylib' else binary.parent)
    execute("codesign","--verify","--deep","--strict",app)
    return len(nodes)


def package(name, build, output):
    host = name == "MacShack"
    project = build / "MacShack"
    source = build / "DerivedData/Build/Products/Release-iphoneos" / (name + ".app")
    require((source/name).is_file(), f"Missing build {name}")
    with tempfile.TemporaryDirectory(dir=output) as tmp:
        work = Path(tmp)
        app = work/"Payload"/source.name
        shutil.copytree(source,app,symlinks=True)
        require(not any(p.is_symlink() for p in app.rglob("*")), "Unexpected symlink")
        for node in sorted((app/"Frameworks").iterdir()):
            require(node.suffix in (".framework",".dylib"), "Unknown embedded code")
            sign(node)
        for node in app.glob("PlugIns/*.appex"):
            helper_ent = work/"helper.plist"
            helper_ent.write_bytes(plistlib.dumps({"get-task-allow":True}))
            sign(node,helper_ent)
        entitlement = project / ("MacShack.entitlements" if host else "play/MacShackPlay.entitlements")
        claims = plist(entitlement)
        claims["com.apple.security.application-groups"] = ["group."+PARENT]
        require(claims.get("get-task-allow") is True and claims.get("com.apple.developer.kernel.increased-memory-limit") is True,"Expected memory and debug capabilities")
        ent = work/"app.plist"
        ent.write_bytes(plistlib.dumps(claims))
        sign(app,ent)
        signed = audit(app, host, project)
        ipa = work/(name+"-Steam-arm64-adhoc.ipa")
        with zipfile.ZipFile(ipa,"w",zipfile.ZIP_DEFLATED,compresslevel=6) as z:
            for path in sorted(app.rglob("*")):
                if path.is_file():
                    entry = zipfile.ZipInfo.from_file(path, path.relative_to(work).as_posix())
                    # The archive itself stays private. Inside Payload, use conventional iOS file modes.
                    entry.external_attr = (0o100755 if path.stat().st_mode & 0o111 else 0o100644) << 16
                    z.writestr(entry,path.read_bytes(),compress_type=zipfile.ZIP_DEFLATED,compresslevel=6)
        with zipfile.ZipFile(ipa) as z:
            require(z.testzip() is None,"ZIP test failed")
            items = z.infolist()
            total = sum(i.file_size for i in items)
            for i in items:
                target = work/"roundtrip"/i.filename
                target.parent.mkdir(parents=True,exist_ok=True)
                target.write_bytes(z.read(i))
                target.chmod((i.external_attr>>16)&0o777)
        require(audit(work/"roundtrip"/"Payload"/source.name, host, project) == signed,"Round-trip failed")
        result = dict(name=ipa.name,bytes=ipa.stat().st_size,expanded=total,entries=len(items),
                      verified_code_objects=signed,sha256=hashlib.sha256(ipa.read_bytes()).hexdigest())
        print(json.dumps(result,indent=2))
        os.replace(ipa,output/ipa.name)
        (output/(name+".json")).write_text(json.dumps(result, indent=2)+"\n")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("build", type=Path, help="Directory containing MacShack/ and DerivedData/")
    parser.add_argument("targets", nargs="+", choices=["MacShack", "MacShackPlay"])
    args = parser.parse_args()
    os.umask(0o077)
    build = args.build.resolve()
    output = build / "archives"
    output.mkdir(exist_ok=True)
    for name in args.targets:
        package(name, build, output)
