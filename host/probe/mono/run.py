"""Offline macOS-only smoke test. Builds in a temporary directory and never launches the game."""
import argparse
import os
from pathlib import Path
import platform
import plistlib
import re
import resource
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parent
SRC = ROOT.parents[2]
OK = "PASS 4 workers, 200 generated delegates, 3200 worker calls, 2 explicit collections"


def build(tmp):
    cc = ["clang", "-O2", "-arch", "arm64", "-I", SRC / "host"]
    trap = tmp / "libtrap.dylib"
    subprocess.run(cc + ["-dynamiclib", ROOT / "telemetry.c", SRC / "host/vendor/fishhook.c",
                         "-install_name", trap, "-o", trap], check=True)
    subprocess.run(cc + ["-dynamiclib", SRC / "prep/unity-mono/trapjit/harness.c", trap,
                         "-o", tmp / "tj.dylib"], check=True)
    subprocess.run(cc + ["-Wall", "-Wextra", "-Werror", ROOT / "probe.c",
                         "-o", tmp / "probe"], check=True)


def test(tmp, contents, mode, harness):
    label = mode + (" + MacShack" if harness else " + macOS")
    env = dict(HOME=str(tmp), TMPDIR=str(tmp), PATH="/usr/bin:/bin")
    if harness:
        env.update(DYLD_INSERT_LIBRARIES=str(tmp / "tj.dylib"), TJ_POOL_MB="64")
    command = [tmp / "probe", contents / "Frameworks/libmonobdwgc-2.0.dylib",
               contents / "Resources/Data/Managed", tmp / "lib", contents / "MonoBleedingEdge/etc", mode]
    run = subprocess.run(command, env=env, cwd=tmp, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                         timeout=35, text=True, errors="replace")
    out = run.stdout
    counts = re.search(r"pool_bytes=(\d+) stores_replayed=(\d+)", out)
    active = "[ShackTrapJIT] stock Mono" in out
    ok = (run.returncode == 0 and OK in out and "PASS delegate retained after GC" in out
          and "PASS generated method 21 -> 42" in out and "prematurely finalized" not in out
          and "unhandled instruction" not in out and "exhausted" not in out)
    if harness:
        ok = ok and active and counts and all(int(x) > 0 for x in counts.groups())
    else:
        ok = ok and not active and not counts
    if not ok:
        raise SystemExit(f"FAIL {label} exit {run.returncode}\n{out[:1400]}")
    print(f"PASS {label:<21} {counts.group(0) if counts else ''}", flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--app", type=Path, required=True, help="Your installed Unity Mono .app")
    parser.add_argument("--repeat", type=int, choices=range(1, 11), default=1)
    args = parser.parse_args()
    if (platform.system(), platform.machine()) != ("Darwin", "arm64"):
        raise SystemExit("Requires Apple Silicon macOS")
    contents = args.app.resolve() / "Contents"
    meta = plistlib.loads((contents / "Info.plist").read_bytes())
    print(meta.get("CFBundleShortVersionString", ""), meta.get("CFBundleGetInfoString", "").split(" (")[0], flush=True)
    runtime = contents / "Frameworks/libmonobdwgc-2.0.dylib"
    marker = re.search(rb"explicit/([0-9a-f]{8})", subprocess.check_output(
        ["strings", "-a", "-arch", "arm64", runtime]))
    if not marker:
        raise SystemExit("No ARM64 Mono revision marker")
    print("Mono", marker[1].decode(), flush=True)
    resource.setrlimit(resource.RLIMIT_CORE, (0, 0))
    with tempfile.TemporaryDirectory(prefix="mono-probe-") as directory:
        tmp = Path(directory).resolve()
        (tmp / "lib").mkdir()
        (tmp / "lib/libmono-native.dylib").symlink_to(contents / "Frameworks/libmono-native.dylib")
        build(tmp)
        for trial in range(args.repeat):
            print(f"Trial {trial+1}", flush=True)
            for mode in ("default", "interp"):
                for harness in (False, True):
                    test(tmp, contents, mode, harness)


if __name__ == "__main__":
    main()
