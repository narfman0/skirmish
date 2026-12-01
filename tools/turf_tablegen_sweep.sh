#!/bin/bash
# Every combination of the generator's choices over many seeds, in parallel shards:
#   tools/turf_tablegen_sweep.sh [seeds=500] [jobs=20] [more args for turf_tablegen_sweep.gd]
# Logs under $SWEEP_LOGS (default ~/.cache/skirmish-tracks/tablegen); prints the summary and
# exits non-zero if any table failed, differed or a shard did not finish cleanly.
set -uo pipefail
cd "$(dirname "$0")/.."
SEEDS=500
JOBS=20
EXTRA=()
for a in "$@"; do
	case "$a" in
		seeds=*) SEEDS="${a#seeds=}" ;;
		jobs=*) JOBS="${a#jobs=}" ;;
		*) EXTRA+=("$a") ;;
	esac
done
LOGS="${SWEEP_LOGS:-$HOME/.cache/skirmish-tracks/tablegen}"
mkdir -p "$LOGS"
rm -f "$LOGS"/shard_*.log
for ((i = 0; i < JOBS; i++)); do
	timeout 14400 tools/client_godot.sh --headless -s res://tools/turf_tablegen_sweep.gd -- seeds="$SEEDS" shard="$i/$JOBS" "${EXTRA[@]}" >"$LOGS/shard_$i.log" 2>&1 &
done
wait
bad=0
for ((i = 0; i < JOBS; i++)); do
	f="$LOGS/shard_$i.log"
	if ! grep -q "^RESULT" "$f" || grep -q "SCRIPT ERROR" "$f"; then
		echo "shard $i did not finish cleanly (see $f)"
		bad=1
	fi
done
cat "$LOGS"/shard_*.log | grep "^COMBO" | sort > "$LOGS/combos.txt"
cat "$LOGS"/shard_*.log | grep "^FAILED\|^DIFFERS" > "$LOGS/failures.txt"
awk '/^RESULT/ {m += $3; f += $5; d += $7; if ($10 > p) p = $10} END {printf "SWEEP made %d failed %d differ %d (worst shard p99 tries %d)\n", m, f, d, p}' "$LOGS"/shard_*.log
echo "$(wc -l < "$LOGS/combos.txt") combinations; failures in $LOGS/failures.txt"
grep -q "^SWEEP made" <(awk '/^RESULT/ {f += $5; d += $7} END {if (f == 0 && d == 0) print "SWEEP made"}' "$LOGS"/shard_*.log) || bad=1
exit $bad
