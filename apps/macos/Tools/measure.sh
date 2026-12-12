#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app=../../build/Nerina.app/Contents/MacOS/Nerina
out=$(mktemp -d "${TMPDIR:-/tmp}/Nerina.XXXXXX")
echo "Frames in $out"
"$app" --benchmark 1440 900 180 "$out/eco.png" 0 0
"$app" --benchmark 1920 1080 180 "$out/fullhd.png" 0 1
"$app" --benchmark 2304 1296 180 "$out/balanced.png" 0 1
"$app" --benchmark 3840 2160 180 "$out/4k.png" 0 3
"$app" --benchmark 3840 2160 180 "$out/4k-dense.png" 0 3 16
