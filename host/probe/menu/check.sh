#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
out=build/test-menu
mkdir -p "$out"
xcrun --sdk macosx swiftc -module-cache-path "$out/mac-cache" \
    play/MenuTap.swift play/PlayOverlayModel.swift host/probe/menu/main.swift -o "$out/test-tap"
"$out/test-tap"
