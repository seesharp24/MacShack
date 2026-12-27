#!/bin/bash
# SPDX-License-Identifier: GPL-2.0-or-later
set -euo pipefail
cd "$(dirname "$0")/../../.."
headers=vendor/loopback/ios/HengeJITHelper
out=build/test-loopback
mkdir -p "$out"
xcrun --sdk macosx clang -Wall -Wextra -Werror -I "$headers" \
    -c host/probe/loopback/FakeSession.c -o "$out/fake.o"
xcrun --sdk macosx swiftc -module-cache-path "$out/mac-cache" -import-objc-header "$headers/HengeEMProxy.h" \
    jithelper/JITLoopback.swift host/probe/loopback/main.swift "$out/fake.o" -o "$out/session-test"
"$out/session-test"
