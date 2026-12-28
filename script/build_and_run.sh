#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
node_bin="$(node -p process.execPath)"
node -e 'const [major, minor] = process.versions.node.split(".").map(Number)
if (major < 22 || (major === 22 && minor < 18) || major === 23) throw Error("Use Node 24 or Node 22.18+")'
swift build --package-path app
bin_dir="$(swift build --package-path app --show-bin-path)"
if [[ ! -d panel/node_modules ]]; then
  npm ci --prefix panel --ignore-scripts --no-audit --no-fund
fi
npm run --prefix panel --silent build

mkdir -p build
stage="$(mktemp -d "$PWD/build/stage.XXXXXX")"
bundle="$stage/Mitra.app"
resources="$bundle/Contents/Resources"
mkdir -p "$bundle/Contents/MacOS" "$resources/helper"
cp "$bin_dir/Mitra" "$bundle/Contents/MacOS/"
cp app/Info.plist "$bundle/Contents/"
cp app/Assets/Mitra.icns "$resources/"
plutil -insert MitraNodePath -string "$node_bin" "$bundle/Contents/Info.plist"
# Only the path belongs in this development bundle. Never copy the private file.
if [[ -f "$PWD/.env" ]]; then
  plutil -insert MitraEnvFile -string "$PWD/.env" "$bundle/Contents/Info.plist"
fi
cp -R panel/dist "$resources/panel"
bash script/bundle-helper.sh "$resources/helper"
node script/lessons.mjs "$resources/lessons.json"
cp LICENSE "$resources/Fiever-LICENSE.txt"
cp panel/vendor/LICENSE "$resources/Renderer-LICENSE.txt"
codesign --force --sign "${MITRA_SIGN_IDENTITY:--}" "$bundle"
codesign --verify "$bundle"

app="$PWD/build/Mitra.app"
pkill -x -f "$PWD/.build/Mitra.app/Contents/MacOS/Mitra" || true
pkill -x -f "$app/Contents/MacOS/Mitra" || true
if [[ -d "$app" ]]; then mv "$app" "$stage/previous.app"; fi
if ! mv "$bundle" "$app"; then
  if [[ -d "$stage/previous.app" ]]; then mv "$stage/previous.app" "$app"; fi
  exit 1
fi
rm -rf "$stage"
timings="$HOME/Library/Logs/Mitra/timing.log"
offset=0
if [[ -f "$timings" ]]; then offset="$(stat -f %z "$timings")"; fi
open -n "$app"
if [[ ${1:-} == --verify ]]; then
  for attempt in {1..90}; do
    sleep 1
    if [[ ! -f "$timings" ]]; then continue; fi
    if (( $(stat -f %z "$timings") < offset )); then offset=0; fi
    if pid="$(pgrep -x -f "$app/Contents/MacOS/Mitra")" && pgrep -P "$pid" -f 'helper/src/main.mjs' >/dev/null &&
      tail -c "+$((offset + 1))" "$timings" | grep '^0 startup helper_ready '; then
      exit 0
    fi
  done
  echo "Mitra or its helper did not report ready within 90 seconds." >&2
  exit 1
fi
