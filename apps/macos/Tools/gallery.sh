#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
app=../../build/Nerina.app/Contents/MacOS/Nerina
mkdir -p ../../Gallery
"$app" --benchmark 2560 1440 1 ../../Gallery/Planted.png 0 2
"$app" --benchmark 1920 1080 1 ../../Gallery/Front.png 0 2 - 0 0 1
"$app" --benchmark 1920 1080 10 ../../Gallery/Stone.png 1 2
"$app" --benchmark 1920 1080 10 ../../Gallery/Reef.png 2 2
"$app" --benchmark 1920 1080 15 ../../Gallery/Twilight.png 3 2
"$app" --benchmark 1280 720 10 ../../Gallery/Empty.png 4 1
