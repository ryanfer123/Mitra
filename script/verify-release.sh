#!/bin/bash
# Validate an installer without inheriting configuration or using any online model.
set -euo pipefail
cd "$(dirname "$0")/.."
version=$(plutil -extract CFBundleShortVersionString raw -o - app/Info.plist)
name="Mitra-$version-macOS-arm64.dmg"
(cd build && shasum -a 256 -c "$name.sha256")
hdiutil verify "build/$name"
work=$(mktemp -d /private/tmp/mitra-verify.XXXXXX)
mkdir "$work/mount" "$work/home"
hdiutil attach "build/$name" -readonly -nobrowse -noautoopen -mountpoint "$work/mount"
trap 'hdiutil detach "$work/mount"' EXIT
[[ $(readlink "$work/mount/Applications") == /Applications ]]
ditto "$work/mount/Mitra.app" "$work/Mitra.app"
app="$work/Mitra.app/Contents"
codesign --verify --deep --strict "$work/Mitra.app"
[[ $(plutil -extract CFBundleShortVersionString raw -o - "$app/Info.plist") == "$version" ]]
[[ $(lipo -archs "$app/MacOS/Mitra") == arm64 ]]
[[ $(lipo -archs "$app/Helpers/node") == arm64 ]]
[[ -f "$app/Resources/panel/page.js" ]]
python3 - "$app" "$work/home" <<'PY'
import json, os, statistics, subprocess, sys, time
from pathlib import Path

app = Path(sys.argv[1])
assert not any(f.name.startswith(".env") for f in app.rglob("*"))
lessons = json.loads((app / "Resources/lessons.json").read_text())
expected = {"Electric motor", "Water molecule", "Methane molecule", "Carbon dioxide molecule", "Earth and Moon", "Water cycle"}
assert len(lessons) == len(expected) and {lesson["title"] for lesson in lessons} == expected, "Unexpected lesson catalog"
for lesson in lessons:
    for language in ["hi", "en"]:
        scene = lesson[language]
        if lesson["title"] == "Water cycle":
            assert scene["lines"] == ["root = Stack([cycle])", f'cycle = RainCycle("{language}")'], language
        else:
            assert scene["lines"][0].startswith("root = Figure("), (lesson["title"], language)
        assert scene["speech"] and all(line.strip() for line in scene["speech"]), (lesson["title"], language)
times = []
for _ in range(5):
    start = time.monotonic()
    result = subprocess.run([app/"Helpers/node", app/"Resources/helper/src/main.mjs"],
        env={"PATH": "/usr/bin:/bin", "HOME": sys.argv[2]}, cwd=sys.argv[2],
        input=b"", capture_output=True, timeout=10, check=True)
    times.append(round(1000*(time.monotonic()-start)))
    assert json.loads(result.stdout.splitlines()[0])["type"] == "ready"
print("Bundled helper, launch through exit (ms)", times, "median",statistics.median(times))
PY
"$app/Helpers/node" script/verify-workspace.mjs "$work/Mitra.app"
MITRA_SNAPSHOTS="$work/previews" MITRA_LAUNCHER_ONLY=1 "$app/MacOS/Mitra" > "$work/render.log" 2>&1
for screen in home dictation welcome; do test -s "$work/previews/mitra-$screen.png"; done
echo "Verified $work/Mitra.app and rendered $work/previews"
