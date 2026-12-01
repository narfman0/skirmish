#!/bin/bash
# Builds a debug APK of the game (export preset "Android": arm64 for phones, x86_64 for
# an emulator; the prebuilt template, no Gradle). Everything it needs is set up under
# ~/.cache/skirmish-tracks/reach/android without touching system packages or the shared
# Godot settings:
#   - the JDK: the Flatpak's OpenJDK 17 extension (org.freedesktop.Sdk.Extension.openjdk17),
#     mounted in the Godot sandbox at /usr/lib/sdk/openjdk17;
#   - the Android SDK: ~/Android/Sdk (ANDROID_SDK to change it; build-tools 34+ needed);
#   - a debug keystore made with keytool on first use;
#   - editor settings naming those three, in a private XDG config dir.
#   tools/android_build.sh            -> export/android/skirmish-debug.apk
# Like a default web build, the APK has the default ruleset and the open look only (the
# presets leave out data/, assets/ and any other ruleset pack). It is debug-signed: for
# testing on your own device, not for publishing.
set -euo pipefail
cd "$(dirname "$0")/.."
C="${SKIRMISH_ANDROID:-$HOME/.cache/skirmish-tracks/reach/android}"
X="${SKIRMISH_XDG:-$HOME/.cache/skirmish-tracks/reach/xdg}"
SDK="${ANDROID_SDK:-$HOME/Android/Sdk}"
JDK=/usr/lib/sdk/openjdk17/jvm/openjdk-17
KS="$C/debug.keystore"
mkdir -p "$C" "$X/godot" "$X/config/godot" "$X/cache" export/android
[ -d "$SDK/build-tools" ] || { echo "no Android SDK at $SDK (set ANDROID_SDK)" >&2; exit 1; }
SRC="$HOME/.var/app/org.godotengine.Godot/data/godot/export_templates"
if [ -d "$SRC" ] && [ ! -e "$X/godot/export_templates" ]; then
	ln -s "$SRC" "$X/godot/export_templates"
fi
ls "$X"/godot/export_templates/*/android_debug.apk >/dev/null 2>&1 || { echo "no Android export templates installed for Godot" >&2; exit 1; }
run() {
	local q=""
	for a in "$@"; do q+=" $(printf '%q' "$a")"; done
	flatpak run --command=sh org.godotengine.Godot -c "export XDG_DATA_HOME=$(printf '%q' "$X") XDG_CONFIG_HOME=$(printf '%q' "$X/config") XDG_CACHE_HOME=$(printf '%q' "$X/cache") JAVA_HOME=$JDK PATH=\$PATH:$JDK/bin; cd $(printf '%q' "$PWD"); exec$q"
}
run test -x "$JDK/bin/java" || { echo "no JDK 17 in the Godot sandbox: flatpak install flathub org.freedesktop.Sdk.Extension.openjdk17//25.08" >&2; exit 1; }
if [ ! -f "$KS" ]; then
	run keytool -genkeypair -v -keystore "$KS" -storepass android -keypass android -alias androiddebugkey \
		-keyalg RSA -keysize 2048 -validity 10000 -dname "CN=Android Debug,O=Android,C=US" >"$C/keytool.log" 2>&1
fi
cat >"$X/config/godot/editor_settings-4.7.tres" <<TRES
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$SDK"
export/android/java_sdk_path = "$JDK"
export/android/debug_keystore = "$KS"
export/android/debug_keystore_user = "androiddebugkey"
export/android/debug_keystore_pass = "android"
TRES
# The export runs on a copy of the project under the cache, so its import (ETC2/ASTC
# textures, which project.godot asks for) and its editor settings never touch the tree's.
B="$C/tree"
mkdir -p "$B"
# Packs marked PRIVATE (not for distribution) are left out of the APK.
leave=()
for f in rulesets/*/PRIVATE; do
	[ -e "$f" ] && leave+=("--exclude" "/$(dirname "$f")/")
done
rsync -a --delete --exclude .git --exclude export --exclude .screenshots "${leave[@]}" ./ "$B/"
grep -q "import_etc2_astc=true" "$B/project.godot" || { echo "project.godot lacks textures/vram_compression/import_etc2_astc=true" >&2; exit 1; }
OUTDIR="$PWD/export/android"
cd "$B"
LOG="$C/export.log"
run godot --headless --import >"$C/import.log" 2>&1 || true
export_env="GODOT_ANDROID_KEYSTORE_DEBUG_PATH=$KS GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android"
run env $export_env godot --headless --export-debug Android "$OUTDIR/skirmish-debug.apk" >"$LOG" 2>&1 || {
	echo "export failed; see $LOG" >&2
	tail -30 "$LOG" >&2
	exit 1
}
if grep -E "SCRIPT ERROR|^ERROR" "$LOG" >/dev/null; then
	echo "export logged errors; see $LOG" >&2
	grep -E "SCRIPT ERROR|^ERROR" -A2 "$LOG" | head -30 >&2
	exit 1
fi
APKSIGNER=$(ls -d "$SDK"/build-tools/*/ | sort -V | tail -1)apksigner
run "$APKSIGNER" verify --verbose "$OUTDIR/skirmish-debug.apk" >"$C/verify.log" 2>&1 && echo "signature verified: $(grep 'Verified using' "$C/verify.log" | grep true | sed -E 's/.*\((.*)\).*/\1/' | paste -sd, -)" || { echo "apksigner verify failed; see $C/verify.log" >&2; exit 1; }
ls -la "$OUTDIR/skirmish-debug.apk"
echo "debug APK in export/android/ (untested on a device unless you say so)"
