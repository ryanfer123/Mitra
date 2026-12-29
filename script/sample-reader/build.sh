#!/bin/bash
# Build the local sample only. This does not open a window or grant access.
set -euo pipefail
cd "$(dirname "$0")/../.."
app="build/fixtures/Sample Reader.app"
flags=()
if [[ ${1:-} == --delayed ]]; then
  app="build/fixtures/Delayed Reader.app"
  flags=(-DDELAYED_READER)
fi
mkdir -p "$app/Contents/MacOS"
cp script/sample-reader/Info.plist "$app/Contents/"
if [[ ${1:-} == --delayed ]]; then
  plutil -replace CFBundleIdentifier -string local.mitraqa.delayedreader "$app/Contents/Info.plist"
  plutil -replace CFBundleName -string 'Delayed Reader' "$app/Contents/Info.plist"
fi
swiftc -swift-version 6 ${flags[@]+"${flags[@]}"} script/sample-reader/main.swift -o "$app/Contents/MacOS/SampleReader"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf '%s\n' "$app"
