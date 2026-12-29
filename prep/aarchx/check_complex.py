"""Compare x86_64 complex calls with native arm64 on a Mac with the sparse BLAS API."""
import argparse
import os
from pathlib import Path
import subprocess
import tempfile


def compare(root, tables, work):
    source = Path(__file__).with_suffix('.c')
    for arch in ('arm64', 'x86_64'):
        subprocess.run(['xcrun', '--sdk', 'macosx', 'clang', '-arch', arch, '-O1', '-fno-builtin',
                        '-Wall', '-Werror', '-framework', 'Accelerate', source, '-o', work / arch], check=True)
    # Detect a compiler folding a call into the guest, bypassing the bridge entirely.
    imports = subprocess.check_output(['xcrun', 'nm', '-u', '-j', work / 'x86_64'], text=True).splitlines()
    math = {n for n in imports if n.startswith('_c')}
    sparse = {n for n in imports if n.startswith('_sparse_') and n.endswith('_complex')
              and not n.startswith('_sparse_matrix_create_')}
    if len(math) != 44 or len(sparse) != 22:
        raise SystemExit(f'Expected 44 math and 22 sparse imports, got {len(math)} and {len(sparse)}')

    reference = subprocess.check_output([work / 'arm64'], timeout=30)
    # Each precision returns 22 math results per input and 18 sparse results.
    if len(reference) != 2 * (22 * 8 + 18) * 16:
        raise SystemExit(f'Unexpected native output size {len(reference)}')
    for table in tables:
        env = dict(os.environ, OCERZ_APIDB=str(table), OCERZ_GUEST_ROOT=str(root / 'runtime/guest'),
                   OCERZ_TCACHE='off', OCERZ_ARENA_GB='16', OCERZ_JIT_POOL_MB='128')
        for mode, flags in [('JIT', []), ('interpreter', ['-no-jit'])]:
            result = subprocess.check_output([root / 'ocerz', *flags, '-native', work / 'x86_64'],
                                             env=env, timeout=30)
            if len(result) != len(reference):
                raise SystemExit(f'{table} {mode} returned {len(result)} bytes, expected {len(reference)}')
            for i in range(0, len(result), 16):
                if result[i:i+16] != reference[i:i+16]:
                    raise SystemExit(f'{table} {mode} differs at result {i // 16 + 1} '
                                     f'({result[i:i+16].hex()} vs {reference[i:i+16].hex()})')
            print(f'{table} {mode} matched all {len(reference) // 16} native complex results')


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('translator', type=Path, help='Patched AArchX build directory')
    parser.add_argument('apis', type=Path, nargs='*', help='API roots, each containing macos/<version>/')
    args = parser.parse_args()
    root = args.translator.resolve()
    with tempfile.TemporaryDirectory() as work:
        compare(root, [p.resolve() for p in args.apis] or [root / 'runtime/apis'], Path(work))
