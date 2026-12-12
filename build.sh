#!/bin/bash
set -eu
cd "$(dirname "$0")"
exec ./apps/macos/build.sh
