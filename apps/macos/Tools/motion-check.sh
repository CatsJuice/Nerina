#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mkdir -p ../../build
swiftc -O -whole-module-optimization -swift-version 5 -module-cache-path "${TMPDIR:-/tmp}/NerinaMod" \
 ../../shared/Core/*.swift Tools/MotionCheck.swift -o ../../build/MotionCheck
../../build/MotionCheck
