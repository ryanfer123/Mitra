#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
swift build
bin_dir="$(swift build --show-bin-path)"
app="$PWD/.build/Mitra.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/"
binary="$app/Contents/MacOS/Mitra"
pkill -x -f "$binary" || true
cp "$bin_dir/Mitra" "$binary"
codesign --force --sign - "$app"
open -n "$app"
if [[ ${1:-} == --verify ]]; then
  sleep 2
  pgrep -x -f "$binary"
fi
