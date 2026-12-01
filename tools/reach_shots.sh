#!/bin/bash
# Pictures for judging the touch HUD and screen sizes, both renderers, under Xvfb:
#   tools/reach_shots.sh [out_dir] [sets...]
# Each touch set plays a battle by touch (tools/reach_touch_smoke.gd, which also checks the
# layout) and saves its pictures; the mouse set runs the client's own shot script at
# 1920x1080 without touch. Sets (default: all):
#   phone_web    915x412 at 160 dpi (a phone's browser page)      touch
#   phone_apk    2340x1080 at 400 dpi (the phone itself)          touch
#   tablet_desk  1920x1080 at 141 dpi (15.6" touchscreen)          touch
#   desk_mouse   1920x1080, mouse and keys
# Writes <out_dir>/<set>_<renderer>/*.png and a log per run. Displays REACH_DISPLAY..+7
# (default 250-257).
set -uo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-$HOME/.cache/skirmish-tracks/reach/shots}"
shift || true
SETS=("$@")
[ ${#SETS[@]} -eq 0 ] && SETS=(phone_web phone_apk tablet_desk desk_mouse)
declare -A SIZE=([phone_web]=915x412 [phone_apk]=2340x1080 [tablet_desk]=1920x1080 [desk_mouse]=1920x1080)
declare -A DPI=([phone_web]=160 [phone_apk]=400 [tablet_desk]=141 [desk_mouse]=0)
run() {
	local set=$1 rend=$2 disp=$3
	local dir="$OUT/${set}_$rend" size=${SIZE[$set]}
	local args=(--rendering-driver vulkan)
	[ "$rend" = compat ] && args=(--rendering-method gl_compatibility --rendering-driver opengl3)
	rm -rf "$dir"
	mkdir -p "$dir"
	if [ "$set" = desk_mouse ]; then
		timeout 1500 xvfb-run -n "$disp" -s "-screen 0 ${size}x24" tools/client_godot.sh --resolution "$size" "${args[@]}" \
			-s res://tools/shot_client.gd -- out="$dir" >"$dir.log" 2>&1
	else
		timeout 2400 xvfb-run -n "$disp" -s "-screen 0 ${size}x24" tools/client_godot.sh --resolution "$size" "${args[@]}" \
			-s res://tools/reach_touch_smoke.gd -- touch=1 "ui_dpi=${DPI[$set]}" out="$dir" >"$dir.log" 2>&1
	fi
	local code=$?
	echo "$set $rend $size: exit $code, $(ls "$dir"/*.png 2>/dev/null | wc -l) pictures, $(grep -c 'SCRIPT ERROR' "$dir.log") script errors $(grep -E '^(ALL PASS|FAILED)' "$dir.log")"
	grep -E "^FAIL" "$dir.log" | head -5
}
d="${REACH_DISPLAY:-250}"
for set in "${SETS[@]}"; do
	run "$set" forward $d &
	run "$set" compat $((d + 1)) &
	wait
	d=$((d + 2))
done
