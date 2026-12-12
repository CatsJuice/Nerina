#!/bin/bash
set -eu
cd "$(dirname "$0")"
export MACOSX_DEPLOYMENT_TARGET=14.0
APP="../../build/Nerina.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -whole-module-optimization -swift-version 5 -module-cache-path "${TMPDIR:-/tmp}/NerinaMod" ../../shared/Core/*.swift Sources/*.swift -o "$APP/Contents/MacOS/Nerina"
cp Info.plist "$APP/Contents/"
cp Nerina.icns ../../shared/Rooms/*.png Shaders/*.metal "$APP/Contents/Resources/"
codesign --force -s - "$APP"
echo "$PWD/$APP"
