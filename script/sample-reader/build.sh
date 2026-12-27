#!/bin/bash
# Build the local sample only. This does not open a window or grant access.
set -euo pipefail
cd "$(dirname "$0")/../.."
app="build/fixtures/Sample Reader.app"
mkdir -p "$app/Contents/MacOS"
cp script/sample-reader/Info.plist "$app/Contents/"
swiftc -swift-version 6 script/sample-reader/main.swift -o "$app/Contents/MacOS/SampleReader"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
