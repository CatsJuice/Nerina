#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build apps/web/assets
swiftc -O -whole-module-optimization -swift-version 5 -module-cache-path "${TMPDIR:-/tmp}/NerinaMod" shared/Core/*.swift tools/Export.swift -o build/Export
build/Export
for item in fish tank-{0..4}; do
  gzip -n -9 -c "build/$item.bin" > "apps/web/assets/$item.pack"
done
for room in Rain Amber Garden; do
  cwebp -quiet -q 86 "shared/Rooms/$room.png" -o "apps/web/assets/$room.webp"
done
for scene in Planted Stone Reef Twilight Empty; do
  cwebp -quiet -resize 360 0 -q 84 "Gallery/$scene.png" -o "apps/web/assets/$scene.webp"
done
cwebp -quiet -resize 1600 0 -q 89 Gallery/Planted.png -o apps/web/assets/poster.webp
