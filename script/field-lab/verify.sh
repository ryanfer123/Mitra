#!/bin/bash
# Alternate search glyph and populated AppKit field. No screen capture.
set -euo pipefail
cd "$(dirname "$0")/../.."
build=(swift build --package-path app -c release --target MitraCore "$@")
"${build[@]}"
bin=$("${build[@]}" --show-bin-path)
if [[ -f "$bin/MitraCore.o" ]]; then
  core=(-I "$bin" "$bin/MitraCore.o")
else
  core=(-I "$bin/Modules" "$bin"/MitraCore.build/*.o)
fi
swiftc -O -swift-version 6 -DVERIFY_FIELD "${core[@]}" script/field-lab/{main,verify}.swift -o "$bin/verify-field"
"$bin/verify-field"
