#!/bin/bash
# Pass --scratch-path to use a separate build directory during development.
set -euo pipefail
cd "$(dirname "$0")/.."
build=(swift build --package-path app -c release --target MitraCore "$@")
"${build[@]}"
bin=$("${build[@]}" --show-bin-path)
# Xcode and the classic SwiftPM build system lay out the module differently.
if [[ -f "$bin/MitraCore.o" ]]; then
  core=(-I "$bin" "$bin/MitraCore.o")
else
  core=(-I "$bin/Modules" "$bin"/MitraCore.build/*.o)
fi
swiftc -O -parse-as-library "${core[@]}" script/native-performance.swift -o "$bin/native-performance"
"$bin/native-performance"
swiftc -O -swift-version 6 -parse-as-library "${core[@]}" \
  app/Sources/Mitra/KeychainStore.swift app/Sources/Mitra/Settings/{SettingsStore,KeyChecker,MitraCloud}.swift \
  script/verify-hosted.swift -o "$bin/verify-hosted"
"$bin/verify-hosted"
