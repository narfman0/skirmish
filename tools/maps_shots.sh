#!/bin/bash
# Pictures of tall and generated tables on both renderers at 1920x1080, 1280x720 and a phone
# size (915x412), each run on its own X display (MAPS_DISPLAY, default 240-245):
#   tools/maps_shots.sh <out_dir> [tables=gen:...,highrise]
# Writes <out_dir>/<renderer>_<size>/: tools/table_shots.gd (each table from the default
# camera and from above, the setup screen with the generator) and tools/storey_shots.gd
# (fighters on every storey of Highrise's tower, the cut-away at each level, a move up
# through the floors).
set -uo pipefail
cd "$(dirname "$0")/.."
export SKIRMISH_XDG="${SKIRMISH_XDG:-$HOME/.cache/skirmish-tracks/maps/xdg}"
OUT="${1:?usage: tools/maps_shots.sh <out_dir> [tables=...]}"
shift
TABLES="gen:yard-tall-normal-36-11,gen:streets-tall-dense-36-12,gen:works-tall-normal-36-13,gen:ruins-tall-normal-36-14,gen:yard-low-normal-36-15,gen:streets-low-sparse-36-16,gen:works-low-dense-36-17,gen:ruins-low-normal-36-18,gen:yard-flat-normal-36-19,gen:streets-flat-normal-36-20,gen:works-flat-dense-36-21,gen:ruins-flat-sparse-36-22,highrise,stacks"
for a in "$@"; do
	case "$a" in tables=*) TABLES="${a#tables=}" ;; esac
done
BASE="${MAPS_DISPLAY:-240}"
run() {
	local name=$1 w=$2 h=$3 disp=$4; shift 4
	mkdir -p "$OUT/$name"
	rm -f "$OUT/$name"/*.png
	timeout 1500 xvfb-run -n "$disp" -s "-screen 0 ${w}x${h}x24" tools/client_godot.sh --resolution "${w}x${h}" "$@" \
		-s res://tools/table_shots.gd -- out="$OUT/$name" tables="$TABLES" >"$OUT/$name.tables.log" 2>&1
	local c1=$?
	timeout 900 xvfb-run -n "$disp" -s "-screen 0 ${w}x${h}x24" tools/client_godot.sh --resolution "${w}x${h}" "$@" \
		-s res://tools/storey_shots.gd -- out="$OUT/$name" prefix=storey_ >"$OUT/$name.storeys.log" 2>&1
	local c2=$?
	echo "$name: exit $c1/$c2, $(cat "$OUT/$name".*.log | grep -c saved) shots, $(cat "$OUT/$name".*.log | grep -c 'SCRIPT ERROR') script errors"
}
run forward_1080 1920 1080 $((BASE + 0)) --rendering-driver vulkan &
run compat_1080 1920 1080 $((BASE + 1)) --rendering-method gl_compatibility --rendering-driver opengl3 &
run forward_720 1280 720 $((BASE + 2)) --rendering-driver vulkan &
run compat_720 1280 720 $((BASE + 3)) --rendering-method gl_compatibility --rendering-driver opengl3 &
run forward_phone 915 412 $((BASE + 4)) --rendering-driver vulkan &
run compat_phone 915 412 $((BASE + 5)) --rendering-method gl_compatibility --rendering-driver opengl3 &
wait
