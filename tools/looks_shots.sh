#!/bin/bash
# Screenshots for judging the look, both renderers at 1920x1080 and 1280x720, under Xvfb:
#   tools/looks_shots.sh <out_dir> [look=open|owner] [maps=a,b] [only=forward_1080,...]
#       [scripts=looks_shots,shot_client]   (default: both)
# Writes <out_dir>/{forward,compat}_{1080,720}/*.png: shot_client.gd (the screens of a
# battle, the campaign) and looks_shots.gd (every table from the default camera and close
# in, fighters in every state side by side).
# Each run has its own X display (two runs on one display kill each other): the open look
# uses LOOKS_DISPLAY+0..3 (default 200-203), the owner's +10..13.
set -uo pipefail
cd "$(dirname "$0")/.."
export SKIRMISH_XDG="${SKIRMISH_XDG:-$HOME/.cache/skirmish-tracks/looks/xdg}"
OUT="${1:?usage: tools/looks_shots.sh <out_dir> [look=open|owner] [maps=...] [only=...]}"
shift
LOOK=open
ONLY=""
SCRIPTS="shot_client looks_shots"
EXTRA=()
for a in "$@"; do
	case "$a" in
		look=*) LOOK="${a#look=}" ;;
		only=*) ONLY="${a#only=}" ;;
		scripts=*) SCRIPTS="${a#scripts=}"; SCRIPTS="${SCRIPTS//,/ }" ;;
		*) EXTRA+=("$a") ;;
	esac
done
BASE="${LOOKS_DISPLAY:-200}"
[ "$LOOK" = "owner" ] && BASE=$((BASE + 10))
run() {
	local name=$1 w=$2 h=$3 disp=$4; shift 4
	if [ -n "$ONLY" ] && [[ ",$ONLY," != *",$name,"* ]]; then return; fi
	mkdir -p "$OUT/$name"
	rm -f "$OUT/$name"/*.png
	local codes="" s
	for s in $SCRIPTS; do
		local args=(out="$OUT/$name" look="$LOOK")
		args+=("${EXTRA[@]}")
		timeout 900 xvfb-run -n "$disp" -s "-screen 0 ${w}x${h}x24" tools/client_godot.sh --resolution "${w}x${h}" "$@" \
			-s "res://tools/$s.gd" -- "${args[@]}" >"$OUT/$name.$s.log" 2>&1
		codes+="$?/"
	done
	echo "$name: exit ${codes%/} $(cat "$OUT/$name".*.log | grep -c saved) shots $(cat "$OUT/$name".*.log | grep -c 'SCRIPT ERROR') script errors"
}
run forward_1080 1920 1080 $((BASE + 0)) --rendering-driver vulkan &
run compat_1080 1920 1080 $((BASE + 1)) --rendering-method gl_compatibility --rendering-driver opengl3 &
run forward_720 1280 720 $((BASE + 2)) --rendering-driver vulkan &
run compat_720 1280 720 $((BASE + 3)) --rendering-method gl_compatibility --rendering-driver opengl3 &
wait
