#!/bin/sh
# Garage trailer: render the scripted shots (garage_trailer.gd) and mux them with a song.
#   tools/trailer/make_trailer.sh <song.mp3> [bpm] [downbeat_s] [out.mp4]
# The Godot window stays small and always on top while rendering (macOS does not draw
# covered windows); frames land in build/trailer/frames. Use music you own.
set -e
SONG="$1"; BPM="${2:-97.04}"; DOWN="${3:-1.797}"; OUT="${4:-build/trailer/neon_run_garage_trailer.mp4}"
[ -f "$SONG" ] || { echo "usage: $0 <song> [bpm] [downbeat] [out.mp4]"; exit 1; }
FR=build/trailer/frames
rm -rf "$FR"; mkdir -p "$FR"
godot --path . -t --audio-driver Dummy --resolution 480x270 --position 20,60 --fixed-fps 30 \
	--write-movie "$FR/f.png" -s tools/trailer/garage_trailer.gd -- --bpm "$BPM" --downbeat "$DOWN"
N=$(ls "$FR" | grep -c '\.png$')
D=$(echo "$N/30" | bc -l)
ffmpeg -v error -y -framerate 30 -i "$FR/f%08d.png" -t "$D" -i "$SONG" -map 0:v -map 1:a \
	-vf "scale=1920:1080:flags=lanczos,format=yuv420p" -c:v libx264 -preset slow -crf 16 -movflags +faststart \
	-af "afade=t=in:d=0.05,afade=t=out:st=$(echo "$D-2.2" | bc -l):d=2.2" -c:a aac -b:a 256k -shortest "$OUT"
echo "$OUT"
