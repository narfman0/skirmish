#!/bin/bash
# The web build in real browsers: Chromium and Firefox from Playwright (installed under the
# cache dir on first use), headless, software WebGL. Serves export/web/ (tools/web_serve.sh)
# and runs a game server, then tools/reach_web_check.cjs plays:
#   desktop  mouse and keys, a battle saved, the page reloaded, the battle continued (both engines)
#   touch    a phone-sized page (915x412 at 2.625x) placed and ordered by taps, a touch pan
#            and a pinch (Chromium; Firefox gets taps only)
#   online   Chromium hosts, Firefox joins by the code, a whole match against the game server,
#            whose record is then replayed (tools/reach_net_verify.gd)
#   tools/reach_web_check.sh [out_dir] [parts...]       (build first: tools/web_build.sh)
# Ports 47050 (pages) and 47051 (game server); Firefox is headed on Xvfb displays 261-270
# (headless Firefox has no WebGL2 without a GPU).
set -uo pipefail
cd "$(dirname "$0")/.."
OUT="${1:-$HOME/.cache/skirmish-tracks/reach/web}"
shift || true
PARTS=("$@")
[ ${#PARTS[@]} -eq 0 ] && PARTS=(desktop touch online)
PW="${PW_DIR:-$HOME/.cache/skirmish-tracks/reach/pw}"
export PW_DIR="$PW" PLAYWRIGHT_BROWSERS_PATH="$PW/browsers"
if [ ! -d "$PW/node_modules/playwright" ]; then
	mkdir -p "$PW" && (cd "$PW" && npm init -y >/dev/null && npm install --no-audit --no-fund playwright && npx playwright install chromium firefox) || exit 1
fi
[ -f export/web/index.html ] || { echo "no web build: run tools/web_build.sh" >&2; exit 1; }
mkdir -p "$OUT"
rm -rf "$OUT/records" "$OUT"/*.json
# A server left on a port from an earlier run would be used instead of this one: refuse.
for port in 47050 47051; do
	if ss -ltn | grep -q "127.0.0.1:$port "; then echo "port $port is taken: stop what holds it first" >&2; exit 1; fi
done
tools/web_serve.sh 47050 >"$OUT/web_serve.log" 2>&1 &
WEB=$!
tools/server_run.sh 47051 bind=127.0.0.1 "record=$OUT/records" >"$OUT/server.log" 2>&1 &
GAME=$!
# The game server runs inside the Flatpak sandbox, where killing the launcher does not reach
# it: it is stopped by the process id that holds its port.
port_pid() { ss -ltnp | grep "127.0.0.1:$1 " | sed -nE 's/.*pid=([0-9]+).*/\1/p' | head -1; }
stop() {
	local p
	p=$(port_pid 47051)
	kill $WEB $GAME 2>/dev/null
	[ -n "$p" ] && kill "$p" 2>/dev/null
}
trap stop EXIT
for i in $(seq 1 60); do grep -q listening "$OUT/server.log" 2>/dev/null && curl -s -o /dev/null http://127.0.0.1:47050/index.html && break; sleep 0.5; done
code=0
disp=260
for part in "${PARTS[@]}"; do
	engines=(chromium firefox)
	[ "$part" = online ] && engines=(chromium)
	for e in "${engines[@]}"; do
		# A display of its own per run: reusing one races the last run's shutdown.
		disp=$((disp + 1))
		timeout 2400 xvfb-run -n "$disp" -s "-screen 0 1920x1080x24" node tools/reach_web_check.cjs http://127.0.0.1:47050 "$OUT" "$part" "$e" 127.0.0.1:47051 >"$OUT/$part-$e.log" 2>&1
		c=$?
		[ $c -ne 0 ] && code=1
		echo "$part $e: exit $c"
		grep -E "^  |FAIL|CHECK" "$OUT/$part-$e.log"
	done
done
if [[ " ${PARTS[*]} " == *" online "* ]]; then
	timeout 300 tools/client_godot.sh --headless -s res://tools/reach_net_verify.gd -- "dir=$OUT" "record=$OUT/records" >"$OUT/verify.log" 2>&1
	c=$?
	[ $c -ne 0 ] && code=1
	echo "online record: exit $c"
	grep -vE "^Godot Engine|^\s*$" "$OUT/verify.log"
fi
exit $code
