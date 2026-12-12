#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p ../../Gallery
app=../../build/Nerina.app/Contents/MacOS/Nerina
{
  "$app" --frames 1920 1080 180 - 0 2
  "$app" --frames 1920 1080 150 - 1 2
  "$app" --frames 1920 1080 150 - 2 2
  "$app" --frames 1920 1080 150 - 3 2
} | ffmpeg -nostdin -v error -f rawvideo -pixel_format bgra -video_size 1920x1080 -framerate 30 -i pipe:0 \
    -an -vf 'scale=in_range=full:out_range=tv:out_color_matrix=bt709,format=yuv420p' \
    -c:v libx264 -crf 15 -preset fast -colorspace bt709 -color_primaries bt709 -color_trc bt709 \
    -movflags +faststart -y ../../Gallery/Nerina.mp4
