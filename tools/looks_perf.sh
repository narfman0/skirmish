#!/bin/bash
# Frame rate of the largest table with two full gangs at 1920x1080 on both renderers, on the
# machine's real GPU: gamescope's headless backend gives Godot a GPU-backed display (Xvfb
# only has software rendering, whose frame rate means nothing).
#   tools/looks_perf.sh [look=open|owner] [map=towers] [budget=800]
# Prints a PERF line per renderer (tools/looks_perf.gd).
set -uo pipefail
cd "$(dirname "$0")/.."
export SKIRMISH_XDG="${SKIRMISH_XDG:-$HOME/.cache/skirmish-tracks/looks/xdg}"
LOG="${LOOKS_LOG:-$HOME/.cache/skirmish-tracks/looks/perf}"
mkdir -p "$LOG"
for r in forward compat; do
	args=(--rendering-driver vulkan)
	[ "$r" = compat ] && args=(--rendering-method gl_compatibility --rendering-driver opengl3)
	timeout 600 gamescope --backend headless -W 1920 -H 1080 -w 1920 -h 1080 -- \
		tools/client_godot.sh --resolution 1920x1080 "${args[@]}" -s res://tools/looks_perf.gd -- "$@" >"$LOG/$r.log" 2>&1
	echo "$r: exit $? $(grep -h '^PERF' "$LOG/$r.log") $(grep -c 'SCRIPT ERROR' "$LOG/$r.log") script errors"
done
