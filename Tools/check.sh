#!/usr/bin/env bash
set -eu
cd "$(dirname "$0")/.."
build="${1:-$PWD/.host-build}"
mkdir -p "$build"
python3 Tools/host-build.py "$build"
g++ -std=c++23 -shared -fPIC -IVendor/Core/include Bridge/Archive.cpp -L"$build" -lanpi -lcrypto -o "$build/libarchivebridge.so"
swiftc -swift-version 5 -import-objc-header Bridge/AnPi.h -Xcc -IVendor/Core/include App/{Library,Interpreter,PadLayout}.swift Vendor/Apple/LCDUIState.swift Checks/host.swift -L"$build" -larchivebridge -lanpi -o "$build/check"
probe=$(mktemp -d "$build/run-XXXXXXXX")
python3 Checks/fixtures.py "$probe"
LD_LIBRARY_PATH="$build:${LD_LIBRARY_PATH:-}" "$build/check" "$probe/library" Diagnostic/KeyProbe.jar "$probe"
