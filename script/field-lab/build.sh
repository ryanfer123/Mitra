#!/bin/bash
# Build the local sample only. This does not open a window or grant access.
set -euo pipefail
cd "$(dirname "$0")/../.."
app="build/fixtures/Field Lab.app"
mkdir -p "$app/Contents/MacOS"
cp script/field-lab/Info.plist "$app/Contents/"
swiftc -swift-version 6 script/field-lab/main.swift -o "$app/Contents/MacOS/FieldLab"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
