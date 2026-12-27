#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
# Build only Henge's public EMProxy component. Keep all generated files local.
set -euo pipefail
cd "$(dirname "$0")/.."
rev=a0bef52e79d04967485c762d911fcc58ea4d191a
dest="$PWD/vendor/loopback"
repo="$dest/source.git"
mkdir -p "$dest"
if [[ ! -d "$repo" ]]; then
    git init --bare -q "$repo"
    git -C "$repo" remote add origin https://github.com/seesharp24/Henge.git
fi
if ! git -C "$repo" cat-file -e "$rev^{commit}" 2>/dev/null; then
    git -C "$repo" fetch --no-tags --depth=1 --filter=blob:none origin "$rev"
fi
git -C "$repo" archive "$rev" LICENSE ios/emproxy ios/scripts/build_emproxy.sh \
    ios/HengeJITHelper/HengeEMProxy.{c,h} | tar -xf - -C "$dest"
bash "$dest/ios/scripts/build_emproxy.sh"
