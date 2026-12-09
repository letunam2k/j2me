#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
build="${1:-$PWD/.host-build}"
test -f "$build/libarchivebridge.so" || { echo 'Run Tools/check.sh first.'; exit 1; }
probe=$(mktemp -d "$build/tetris-XXXXXXXX")
curl -fsSL 'https://raw.githubusercontent.com/MarkLagodych/j2me-tetris/d3eeaf5ce755d955a397b4f898d007054712eafd/Tetris.jar' -o "$probe/Tetris.jar"
echo "dd7eddda89a9038c08836013a83915f88ca2b38285c8407321871fc6ee9c7cfe  $probe/Tetris.jar" | sha256sum -c -
swiftc -swift-version 5 -import-objc-header Bridge/AnPi.h -Xcc -IVendor/Core/include App/{Library,Interpreter,PadLayout}.swift Vendor/Apple/LCDUIState.swift Checks/tetris.swift -L"$build" -larchivebridge -lanpi -o "$build/check-tetris"
LD_LIBRARY_PATH="$build:${LD_LIBRARY_PATH:-}" "$build/check-tetris" "$probe" "$probe/Tetris.jar"
