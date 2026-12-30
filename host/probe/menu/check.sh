#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../../.."
out=build/test-menu
mkdir -p "$out"
xcrun --sdk macosx swiftc -module-cache-path "$out/mac-cache" \
    play/MenuTap.swift play/PlayOverlayModel.swift host/probe/menu/main.swift -o "$out/test-tap"
"$out/test-tap"
xcrun --sdk macosx clang -fobjc-arc -c host/ShackTouchPad.m -o "$out/pad.o"
xcrun --sdk macosx swiftc -module-cache-path "$out/mac-cache" \
    -import-objc-header host/ShackTouchPad.h "$out/pad.o" play/MenuTap.swift play/FloatingPad.swift \
    host/probe/menu/test_floating_pad.swift -o "$out/test-floating"
"$out/test-floating"
