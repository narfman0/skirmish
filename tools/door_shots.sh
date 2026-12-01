#!/bin/bash
# Pictures of doors (tools/door_shots.gd) on both renderers at 1920x1080 and at a phone's
# 915x412 by touch, each run on its own X display (SHOTS_DISPLAY, default 330 and up):
#   tools/door_shots.sh <out_dir> [tables=towers,foundry,...]
set -uo pipefail
cd "$(dirname "$0")/.."
OUT="${1:?usage: tools/door_shots.sh <out_dir> [tables=...]}"
shift
D="${SHOTS_DISPLAY:-330}"
run() {
	local name=$1 w=$2 h=$3 disp=$4; shift 4
	mkdir -p "$OUT/$name"
	rm -f "$OUT/$name"/*.png
	local touch=()
	[[ "$name" == *phone ]] && touch=(touch=1 ui_dpi=160)
	timeout 1500 xvfb-run -n "$disp" -s "-screen 0 ${w}x${h}x24" tools/client_godot.sh --resolution "${w}x${h}" "${@:1:$#}" \
		-s res://tools/door_shots.gd -- out="$OUT/$name" "${touch[@]}" "${EXTRA[@]}" >"$OUT/$name.log" 2>&1
	echo "$name: exit $?, $(grep -c saved "$OUT/$name.log") pictures, $(grep -c 'SCRIPT ERROR' "$OUT/$name.log") script errors"
}
EXTRA=("$@")
run forward_1080 1920 1080 $((D)) --rendering-driver vulkan &
run compat_1080 1920 1080 $((D + 1)) --rendering-method gl_compatibility --rendering-driver opengl3 &
wait
run forward_phone 915 412 $((D + 2)) --rendering-driver vulkan &
run compat_phone 915 412 $((D + 3)) --rendering-method gl_compatibility --rendering-driver opengl3 &
wait
