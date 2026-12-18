#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
mkdir -p study
make falcon >&2
W=${1:-768}
FPS=${2:-30}
SAMPLES=${3:-4}
NAME=${4:-flight}
MESH=${5:-.90}
H=$(( W * 9 / 16 ))
./falcon -mesh "$MESH" -w "$W" -fps "$FPS" -shutter .36 -s "$SAMPLES" -frames 0 $((37 * FPS)) -pipe 2> "study/$NAME-render.log" | \
ffmpeg -hide_banner -loglevel error -f rawvideo -pixel_format rgba -video_size "${W}x${H}" -framerate "$FPS" -i - -an \
-vf 'scale=out_color_matrix=bt709:out_range=limited,format=yuv420p' -c:v libx264 -preset fast -crf 15 -colorspace bt709 -color_trc bt709 -color_primaries bt709 -movflags +faststart -y "study/$NAME.mp4"
ffprobe -v error -select_streams v:0 -show_entries stream=width,height,nb_frames,duration,r_frame_rate -of default=nw=1 "study/$NAME.mp4"
