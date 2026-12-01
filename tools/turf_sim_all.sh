#!/usr/bin/env bash
# Every pairing of the Turf base pack's gangs (each against itself too), computer against
# computer, at equal budgets, on every table, seats alternating:
#   tools/turf_sim_all.sh [games per table] [scenario] [budget] [jobs]
# TABLES=gen (or a list of names, or gen:<place>-<height>-<crowd>-<size>) plays generated
# tables instead of the hand-made ones (tools/turf_sim.gd says how).
# Fails on a script error, a refused action, an unfinished battle, a mirror match with a seat
# edge past 35-65, or a pairing past 35-65 (draws split). Godot runs through
# tools/client_godot.sh (SKIRMISH_XDG picks its data dir), each run under timeout.
set -u
cd "$(dirname "$0")/.."
games="${1:-10}"; scenario="${2:-scrap}"; budget="${3:-800}"; jobs="${4:-6}"
out="${TURF_SIM_OUT:-$HOME/.cache/skirmish-tracks/turf/sim}/$(date +%Y%m%d-%H%M%S)-$scenario"
mkdir -p "$out"
gangs=(bruisers swifts gunhands mob shades bulwarks)
pairs=()
for ((i=0; i<${#gangs[@]}; i++)); do for ((j=i; j<${#gangs[@]}; j++)); do pairs+=("${gangs[i]} ${gangs[j]}"); done; done
run() {
  set -- $1
  local log="$out/$1__$2.log"
timeout "${SIM_TIMEOUT:-1800}" tools/client_godot.sh --headless -s res://tools/turf_sim.gd -- a="$1" b="$2" games="$games" budget="$budget" scenario="$scenario" tables="${TABLES:-all}" seed="$(( $(printf '%s%s' "$1" "$2" | cksum | cut -d' ' -f1) % 100000 ))" > "$log" 2>&1
  echo "exit=$?" >> "$log"
}
export -f run; export out games budget scenario
start=$(date +%s)
printf '%s\n' "${pairs[@]}" | xargs -P "$jobs" -I{} bash -c 'run "{}"'
secs=$(( $(date +%s) - start ))
bad=0
printf '%-10s %-10s %6s %6s %6s %6s %5s %5s %6s\n' a b games a_won b_won draws share seat0 ms
for p in "${pairs[@]}"; do
  set -- $p
  log="$out/$1__$2.log"
  line="$(grep '^RESULT' "$log")"
  code="$(grep -o 'exit=[0-9]*' "$log" | tail -1)"
  if [ -z "$line" ] || [ "$code" != "exit=0" ] || grep -q 'SCRIPT ERROR' "$log"; then echo "BAD  $1 vs $2: no result, $code, or a script error: $log"; bad=$((bad+1)); continue; fi
  eval "$(echo "$line" | cut -d' ' -f4- | tr ' ' '\n' | sed 's/^/r_/')"
  share=$(awk -v a="$r_a" -v d="$r_draws" -v n="$r_games" 'BEGIN{printf "%.3f", (a + d / 2) / n}')
  seat=$(awk -v s="$r_seat0" -v d="$r_draws" -v n="$r_games" 'BEGIN{printf "%.3f", (s + d / 2) / n}')
  printf '%-10s %-10s %6d %6d %6d %6d %5s %5s %6d\n' "$1" "$2" "$r_games" "$r_a" "$r_b" "$r_draws" "$share" "$seat" "$r_ms"
  if [ "$r_refused" != 0 ] || [ "$r_unfinished" != 0 ]; then echo "BAD  $1 vs $2: refused $r_refused, unfinished $r_unfinished"; bad=$((bad+1)); fi
  if [ "$1" = "$2" ]; then
    awk -v s="$seat" 'BEGIN{exit !(s < 0.35 || s > 0.65)}' && { echo "BAD  $1 mirror: seat 0 takes $seat"; bad=$((bad+1)); }
  else
    awk -v s="$share" 'BEGIN{exit !(s < 0.35 || s > 0.65)}' && { echo "BAD  $1 vs $2: $share"; bad=$((bad+1)); }
  fi
done
echo "${#pairs[@]} pairings, $games games a table, $scenario, $budget budget, $secs s. Logs: $out"
[ $bad -eq 0 ] && echo "ALL PASS"
exit $((bad > 0))
