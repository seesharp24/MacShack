"""Check a late-loaded Intel plug-in's C++ allocator with an engine override present."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile


# Count calls instead of using an incompatible heap. A mismatched bind can
# then be reported even if the resulting string would normally abort in free.
ENGINE = r"""
#include <stdlib.h>
static int calls;
void *_Znwm(size_t n) { calls++; return malloc(n); }
void *_Znam(size_t n) { calls++; return malloc(n); }
void _ZdlPv(void *p) { calls++; free(p); }
void _ZdaPv(void *p) { calls++; free(p); }
int engine_calls(void) { return calls; }
void engine_test(void) { _ZdlPv(_Znwm(64)); }
"""

MAIN = r"""
#include <dlfcn.h>
#include <stdio.h>
extern int engine_calls(void);
extern void engine_test(void);
int main(int argc, char **argv) {
    if (argc != 2) return 1;
    void *plugin = dlopen(argv[1], RTLD_NOW | RTLD_LOCAL);
    int (*check)(void) = plugin ? dlsym(plugin, "check") : NULL;
    if (!check) { fprintf(stderr, "plug-in load failed: %s\n", dlerror()); return 2; }
    int before = engine_calls();
    engine_test();
    if (engine_calls() - before != 2) return 3;
    before = engine_calls();
    int ok = check();
    int extra = engine_calls() - before;
    if (extra) fprintf(stderr, "unexpected engine allocator calls: %d\n", extra);
    return !ok || extra;
}
"""

PLUGIN = r"""
#include <new>
#include <string>
extern "C" int check() {
    ::operator delete(::operator new(63));
    ::operator delete[](::operator new[](65));
    std::string s(32, 'v');
    s.append("abcdefghijklmnopqrstuvwxyz0123456789");
    return s.size() == 68 && s[31] == 'v' && s[32] == 'a' && s.back() == '9';
}
"""


def run(root, work):
    env = dict(os.environ, OCERZ_TCACHE='off',
               OCERZ_APIDB=str((root / 'runtime/apis').resolve()),
               OCERZ_GUEST_ROOT=str((root / 'runtime/guest').resolve()))
    for file, source in [('engine.c', ENGINE), ('main.c', MAIN), ('plugin.cpp', PLUGIN)]:
        (work / file).write_text(source)
    cc = ['xcrun', 'clang', '-arch', 'x86_64', '-mmacosx-version-min=11.0']
    subprocess.run([*cc, '-dynamiclib', '-install_name', '@executable_path/engine.dylib',
                    'engine.c', '-o', 'engine.dylib'], cwd=work, check=True)
    subprocess.run([*cc, 'main.c', 'engine.dylib', '-o', 'main'], cwd=work, check=True)
    for mode, target, flag in [('classic', '11.0', '-no_fixup_chains'), ('chained', '12.0', '-fixup_chains')]:
        plugin = work / (mode + '.dylib')
        subprocess.run(['xcrun', 'clang++', '-arch', 'x86_64', '-mmacosx-version-min=' + target,
                        '-std=c++17', '-O1', '-fno-assume-sane-operator-new', '-Wl,' + flag,
                        '-dynamiclib', 'plugin.cpp', '-o', plugin], cwd=work, check=True)
        symbols = subprocess.check_output(['xcrun', 'nm', '-uj', plugin], text=True).splitlines()
        if not {'__Znwm', '__Znam', '__ZdlPv', '__ZdaPv'}.issubset(symbols):
            raise RuntimeError('fixture must import the replaceable operators')
        for args in ([], ['-no-jit']):
            subprocess.run([root / 'ocerz', '-native', *args, work / 'main', plugin],
                           cwd=work, env=env, check=True, timeout=30)
        print(mode, 'C++ allocator ok (JIT and interpreter)')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('translator', type=Path)
    with tempfile.TemporaryDirectory() as tmp:
        run(parser.parse_args().translator.resolve(), Path(tmp))
