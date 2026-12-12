#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p ../../Gallery
app=../../build/Nerina.app/Contents/MacOS/Nerina
{
  "$app" --swim 1600 900 480 - 1 2 - -6 16 1.48
  "$app" --swim 1600 900 480 - 0 2 - 8 8 1.37
} | ffmpeg -nostdin -v error -f rawvideo -pixel_format bgra -video_size 1600x900 -framerate 60 -i pipe:0 \
    -an -vf 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p' \
    -c:v libx264 -crf 15 -preset fast -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
    -movflags +faststart -y ../../Gallery/Swim.mp4
