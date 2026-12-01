#!/bin/bash
# Runs the Flatpak Godot with a private XDG_DATA_HOME (the plain `godot` wrapper loses it:
# Flatpak sets its own). Default: ~/.cache/skirmish-tracks/client/xdg. Export templates are
# linked in from the Flatpak's data dir so exports still find them.
#   tools/client_godot.sh --headless -s res://tools/client_smoke.gd
set -euo pipefail
X="${SKIRMISH_XDG:-$HOME/.cache/skirmish-tracks/client/xdg}"
mkdir -p "$X/godot"
SRC="$HOME/.var/app/org.godotengine.Godot/data/godot/export_templates"
if [ -d "$SRC" ] && [ ! -e "$X/godot/export_templates" ]; then
	# Parallel first runs race here: losing the race is fine, the link is there either way.
	ln -sfn "$SRC" "$X/godot/export_templates" 2>/dev/null || true
fi
q=""
for a in "$@"; do q+=" $(printf '%q' "$a")"; done
cd "$(dirname "$0")/.."
exec flatpak run --command=sh org.godotengine.Godot -c "export XDG_DATA_HOME=$(printf '%q' "$X"); exec godot$q"
