#!/bin/bash
# The client's pictures (tools/shot_client.gd) with both renderers at 1920x1080 and
# 1280x720 with a mouse, and at a phone's 915x412 by touch, under Xvfb:
#   tools/client_shots.sh [out_dir] [extra args for shot_client.gd, e.g. seed=5 map=docks]
#       [only=forward_1080,compat_phone]
# Writes <out_dir>/{forward,compat}_{1080,720,phone}/*.png and a log per run.
# Each run gets its own X display number (SHOTS_DISPLAY, default 310 and up): two runs on
# one display kill each other.
set -uo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-$HOME/.cache/skirmish-tracks/client/shots}"
shift || true
ONLY=""
EXTRA=()
for a in "$@"; do
	case "$a" in
		only=*) ONLY="${a#only=}" ;;
		*) EXTRA+=("$a") ;;
	esac
done
D="${SHOTS_DISPLAY:-310}"
run() {
	local name=$1 w=$2 h=$3 disp=$4; shift 4
	if [ -n "$ONLY" ] && [[ ",$ONLY," != *",$name,"* ]]; then return; fi
	mkdir -p "$OUT/$name"
	rm -f "$OUT/$name"/*.png
	local touch=()
	[[ "$name" == *phone ]] && touch=(touch=1 ui_dpi=160)
	timeout 1500 xvfb-run -n "$disp" -s "-screen 0 ${w}x${h}x24" tools/client_godot.sh --resolution "${w}x${h}" "$@" \
		-s res://tools/shot_client.gd -- out="$OUT/$name" "${touch[@]}" "${EXTRA[@]}" >"$OUT/$name.log" 2>&1
	local code=$?
	echo "$name: exit $code, $(grep -c saved "$OUT/$name.log") pictures, $(grep -c 'SCRIPT ERROR' "$OUT/$name.log") script errors"
}
run forward_1080 1920 1080 $((D)) --rendering-driver vulkan &
run compat_1080 1920 1080 $((D + 1)) --rendering-method gl_compatibility --rendering-driver opengl3 &
wait
run forward_720 1280 720 $((D + 2)) --rendering-driver vulkan &
run compat_720 1280 720 $((D + 3)) --rendering-method gl_compatibility --rendering-driver opengl3 &
wait
run forward_phone 915 412 $((D + 4)) --rendering-driver vulkan &
run compat_phone 915 412 $((D + 5)) --rendering-method gl_compatibility --rendering-driver opengl3 &
wait
