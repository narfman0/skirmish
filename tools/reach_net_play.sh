#!/bin/bash
# An online match the way people play one: the server (tools/server_run.sh) and two client
# windows under Xvfb, each going through the menu's online screen and ordered through the
# play screen's own code (tools/reach_net_client.gd); then the server's record is replayed
# and compared with what each window was shown (tools/reach_net_verify.gd).
#   tools/reach_net_play.sh [out_dir] [port] [map]
# Defaults: ~/.cache/skirmish-tracks/reach/netplay, port 47040, towers. Displays 240
# and 241. Screenshots of both windows go to <out_dir>/shots.
set -uo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-$HOME/.cache/skirmish-tracks/reach/netplay}"
PORT="${2:-47040}"
MAP="${3:-towers}"
if ss -ltn | grep -q "127.0.0.1:$PORT "; then echo "port $PORT is taken: stop what holds it first" >&2; exit 1; fi
rm -rf "$OUT"
mkdir -p "$OUT/shots" "$OUT/records"
tools/server_run.sh "$PORT" bind=127.0.0.1 "record=$OUT/records" quit_after=1 >"$OUT/server.log" 2>&1 &
SERVER=$!
for i in $(seq 1 60); do grep -q listening "$OUT/server.log" && break; sleep 0.5; done
grep -q listening "$OUT/server.log" || { echo "the server did not start"; cat "$OUT/server.log"; kill "$SERVER" 2>/dev/null; exit 1; }
client() {
	local role=$1 disp=$2
	timeout 1200 xvfb-run -n "$disp" -s "-screen 0 1280x720x24" tools/client_godot.sh --resolution 1280x720 \
		--rendering-method gl_compatibility --rendering-driver opengl3 \
		-s res://tools/reach_net_client.gd -- "role=$role" "server=127.0.0.1:$PORT" "dir=$OUT" "map=$MAP" "shots=$OUT/shots" \
		>"$OUT/$role.log" 2>&1
	echo "$role: exit $? $(grep -E 'CLIENT (PASS|FAIL)' "$OUT/$role.log") $(grep -c 'SCRIPT ERROR' "$OUT/$role.log") script errors"
}
client host 240 &
H=$!
client join 241 &
J=$!
wait "$H" "$J"
# The server stops by itself after the game; if not, stop the one this script started.
for i in $(seq 1 20); do kill -0 "$SERVER" 2>/dev/null || break; sleep 0.5; done
# The server is inside the Flatpak sandbox: if it is still there, stop it by its port's pid.
p=$(ss -ltnp | grep "127.0.0.1:$PORT " | sed -nE 's/.*pid=([0-9]+).*/\1/p' | head -1)
[ -n "$p" ] && kill "$p" 2>/dev/null
kill "$SERVER" 2>/dev/null
wait "$SERVER" 2>/dev/null
timeout 300 tools/client_godot.sh --headless -s res://tools/reach_net_verify.gd -- "dir=$OUT" "record=$OUT/records" >"$OUT/verify.log" 2>&1
echo "verify: exit $?"
grep -vE "^Godot Engine|^\s*$" "$OUT/verify.log"
grep -c "SCRIPT ERROR" "$OUT"/*.log | grep -v ":0$" || true
