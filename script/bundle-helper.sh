#!/bin/bash
# Compile the Node helper to one module so launch does not open thousands of
# individual files on external drives. Keep optional native ws extensions optional.
set -euo pipefail
target="$1/src"
if [[ ! -d helper/node_modules ]]; then
  npm ci --prefix helper --ignore-scripts --no-audit --no-fund --prefer-offline
fi
mkdir -p "$target"
# Inline the public renderer grammar to avoid a second file open during startup.
grammar="$(node -p "JSON.stringify(require('node:fs').readFileSync('helper/src/drawing/language.txt','utf8'))")"
panel/node_modules/.bin/esbuild helper/src/main.ts --bundle --platform=node --format=esm --target=node22 \
  --define:MITRA_DRAWING_LANGUAGE="$grammar" \
  --external:bufferutil --external:utf-8-validate --legal-comments=eof \
  --banner:js='import {createRequire as mitraRequire} from "node:module";const require = mitraRequire(import.meta.url);' \
  --outfile="$target/main.mjs"
