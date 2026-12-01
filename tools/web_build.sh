#!/bin/bash
# Exports the web build (Compatibility renderer, no-threads template) to export/web/.
#   tools/web_build.sh [--debug] [--owner-look] [--private-packs]
# A default build has the open look and the ruleset packs that may be published: it leaves
# out the fetched models (assets/), every fetched file (data/), and every pack whose
# directory holds a file named PRIVATE (a pack that is not for distribution).
# --owner-look packs the owner's fetched models and their list (assets/owner/), for the
# owner's own testing: such a build carries licensed models and is not for publishing.
# --private-packs packs the PRIVATE packs and their fetched data too, for private testing
# only: never publish such a build.
# When a build must differ from the presets, it is exported from a copy of the project
# under the cache, so export_presets.cfg in the tree is never edited.
set -euo pipefail
cd "$(dirname "$0")/.."
mode="--export-release"
owner=0
private=0
for a in "$@"; do
	case "$a" in
		--debug) mode="--export-debug" ;;
		--owner-look) owner=1 ;;
		--private-packs) private=1 ;;
		*) echo "unknown option $a" >&2; exit 2 ;;
	esac
done
OUT="$PWD/export/web"
mkdir -p "$OUT"
LOGDIR="${SKIRMISH_LOGS:-$HOME/.cache/skirmish-tracks/reach/logs}"
mkdir -p "$LOGDIR"
leave=()
for f in rulesets/*/PRIVATE; do
	[ -e "$f" ] && [ "$private" = 0 ] && leave+=("--exclude" "/$(dirname "$f")/")
done
SRC="$PWD"
if [ "$owner" = 1 ] || [ "$private" = 1 ] || [ "${#leave[@]}" -gt 0 ]; then
	[ "$owner" = 0 ] || [ -f assets/owner/look.json ] || { echo "no assets/owner/look.json: the owner's model files are not there" >&2; exit 1; }
	B="${SKIRMISH_BUILD_TREE:-$HOME/.cache/skirmish-tracks/build-tree}/web"
	mkdir -p "$B"
	rsync -a --delete --exclude .git --exclude export --exclude .screenshots --exclude .godot "${leave[@]}" ./ "$B/"
	python3 -I - "$B/export_presets.cfg" "$owner" "$private" <<'PY'
import re, sys
p, owner, private = sys.argv[1], sys.argv[2] == "1", sys.argv[3] == "1"
s = open(p).read()
extra = []
if owner:
    s = s.replace(", assets/*", "")
    extra.append("assets/owner/look.json")
if private:
    s = s.replace(", data/*", "")
    extra += ["rulesets/*/terrain/*.json", "data/*/*.json"]
if extra:
    s = re.sub(r'include_filter="([^"]*)"', lambda m: 'include_filter="%s"' % ", ".join([m.group(1)] + extra), s)
open(p, "w").write(s)
PY
	SRC="$B"
fi
cd "$SRC"
tools/client_godot.sh --headless --import >"$LOGDIR/web_import.log" 2>&1
tools/client_godot.sh --headless "$mode" "Web" "$OUT/index.html" >"$LOGDIR/web_export.log" 2>&1 || {
	echo "export failed; see $LOGDIR/web_export.log" >&2
	tail -20 "$LOGDIR/web_export.log" >&2
	exit 1
}
if grep -E "SCRIPT ERROR|^ERROR" "$LOGDIR/web_import.log" "$LOGDIR/web_export.log" >/dev/null; then
	echo "import or export logged errors; see $LOGDIR/web_import.log and web_export.log" >&2
	grep -hE "SCRIPT ERROR|^ERROR" "$LOGDIR/web_import.log" "$LOGDIR/web_export.log" | head -20 >&2
	exit 1
fi
ls -la "$OUT"
echo "web build in export/web/ (packs: $(cd "$SRC" && ls -d rulesets/*/ | xargs -n1 basename | tr '\n' ' ')) — serve it with tools/web_serve.sh"
