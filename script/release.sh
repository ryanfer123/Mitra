#!/bin/bash
# Apple silicon distribution. Deliberately independent of the developer app's local configuration.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $(uname -m) == arm64 ]] || { echo 'Build on an Apple silicon Mac.' >&2; exit 1; }
export COPYFILE_DISABLE=1
version=$(plutil -extract CFBundleShortVersionString raw -o - app/Info.plist)
runtime=node-v24.24.0-darwin-arm64
archive=build/runtime/$runtime.tar.gz
mkdir -p build/runtime build/release
if [[ ! -f "$archive" ]]; then
  curl --fail --location --retry 3 "https://nodejs.org/dist/v24.24.0/$runtime.tar.gz" -o "$archive.part"
  mv "$archive.part" "$archive"
fi
echo "a729e07b7a04780eaf657544ab0a6d6c25a64a06f835cbc4caf50d9fe4126e14  $archive" | shasum -a 256 -c -
tar -xzf "$archive" -C build/runtime "$runtime/bin/node" "$runtime/LICENSE"
export PATH="$PWD/build/runtime/$runtime/bin:$PATH"
swift build -c release --package-path app -Xswiftc -file-prefix-map -Xswiftc "$PWD=."
bin=$(swift build -c release --package-path app --show-bin-path)
for package in helper panel; do
  if [[ ! -d "$package/node_modules" ]]; then
    npm ci --prefix "$package" --ignore-scripts --no-audit --no-fund
  fi
done
npm run --prefix panel --silent build
stage=$(mktemp -d "$PWD/build/release.stage.XXXXXX")
bundle="$stage/Mitra.app"
contents="$bundle/Contents"
resources="$contents/Resources"
mkdir -p "$contents/MacOS" "$contents/Helpers" "$resources/helper"
cp "$bin/Mitra" "$contents/MacOS/Mitra"
strip -x "$contents/MacOS/Mitra"
cp app/Info.plist "$contents/"
cp app/Assets/Mitra.icns "$resources/"
cp -R panel/dist "$resources/panel"
bash script/bundle-helper.sh "$resources/helper"
node script/lessons.mjs "$resources/lessons.json"
cp "build/runtime/$runtime/bin/node" "$contents/Helpers/node"
cp "build/runtime/$runtime/LICENSE" "$resources/Node-LICENSE.txt"
cp LICENSE "$resources/Fiever-LICENSE.txt"
cp panel/vendor/LICENSE "$resources/Renderer-LICENSE.txt"
node script/notices.mjs > "$resources/ThirdPartyNotices.txt"
plutil -lint "$contents/Info.plist"
if grep -qE 'MitraEnvFile|MitraNodePath' "$contents/Info.plist" ||
   find "$bundle" -name '.*' -print | grep -q . ||
   grep -aFrl "$PWD" "$contents"; then
  echo 'Unexpected development files or paths in the app.' >&2
  exit 1
fi
codesign --force --sign "${MITRA_SIGN_IDENTITY:--}" --identifier app.mitra.mac.node "$contents/Helpers/node"
codesign --force --sign "${MITRA_SIGN_IDENTITY:--}" "$bundle"
codesign --verify --deep --strict "$bundle"
if [[ -d build/release/Mitra.app ]]; then mv build/release/Mitra.app "$stage/previous.app"; fi
mv "$bundle" build/release/
if [[ ${1:-} == --app-only ]]; then exit 0; fi

if [[ ! -x build/dmg-tools/bin/dmgbuild ]]; then
  python3 -m venv build/dmg-tools
  build/dmg-tools/bin/python -m pip install dmgbuild==2.0.0
fi
swift script/installer-background.swift
tiffutil -cathidpicheck build/installer-1.tiff build/installer-2.tiff -out build/installer.tiff
name="Mitra-$version-macOS-arm64.dmg"
build/dmg-tools/bin/dmgbuild -s script/dmg-settings.py Mitra "$stage/$name"
hdiutil verify "$stage/$name"
mv "$stage/$name" build/
(cd build && shasum -a 256 "$name" > "$name.sha256")
