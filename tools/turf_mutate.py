#!/usr/bin/env python3
"""Breaks one Turf rule at a time (a one-line change in the code), runs the test file that
should notice, and puts the code back: every break must fail at least one check.
   tools/turf_mutate.py                 every break
   ONLY='name|name' tools/turf_mutate.py   just those
Runs Godot through tools/client_godot.sh (SKIRMISH_XDG as set, else the turf track's).
Do not run anything else on the tree while it works: it edits the files it breaks."""
import subprocess, os, re, sys, json
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
R = "rulesets/turf/turf_rules.gd"
M = [
 ("tests never better than 2+", R, "return clampi(base - bonus, 2, 6)", "return clampi(base - bonus, 1, 6)", "test_turf_shooting"),
 ("short and long accuracy swapped", R, 'mods["range"] = int(w.short_acc) if short else int(w.long_acc)', 'mods["range"] = int(w.long_acc) if short else int(w.short_acc)', "test_turf_shooting"),
 ("no cover penalty", R, 'mods["cover"] = -1', 'mods["cover"] = 0', "test_turf_shooting"),
 ("high ground at 4\"", R, "const HIGH_GROUND := 3.0", "const HIGH_GROUND := 4.0", "test_turf_shooting"),
 ("hurt 3 + Body - Punch", R, "var hn := need(4 + t.body - punch, 0)", "var hn := need(3 + t.body - punch, 0)", "test_turf_shooting"),
 ("Pierce ignored", R, 'var an := maxi(2, base - plus + int(w.get("pierce", 0)))', "var an := maxi(2, base - plus)", "test_turf_shooting"),
 ("one injury die only", R, "count = 1 + (n - t.health)", "count = 1", "test_turf_injury"),
 ("Battered twice stays Battered", R, 'if res == "battered" and t.battered:\n\t\tres = "down"', 'if false:\n\t\tres = "down"', "test_turf_injury"),
 ("Down fighters +1", R, '(2 if t.is_down() else 0)', '(1 if t.is_down() else 0)', "test_turf_injury"),
 ("shooting does not pin", R, "\t\tif v.is_up() and v.on_table():\n\t\t\tv.pinned = true", "\t\tif false:\n\t\t\tv.pinned = true", "test_turf_shooting"),
 ("no charge die", R, "if i == 0 and bool(ctx.get(\"charge\", false)):\n\t\t\tk += 1", "if i == 0 and bool(ctx.get(\"charge\", false)):\n\t\t\tk += 0", "test_turf_melee"),
 ("ganging up to +3", R, 'mods["gang"] = mini(2, gang)', 'mods["gang"] = mini(3, gang)', "test_turf_melee"),
 ("no Guard", R, "\t\t\tif bool(data.weapon(we.id).traits.get(\"guard\", false)):\n\t\t\t\tguards += 1", "\t\t\tif false:\n\t\t\t\tguards += 1", "test_turf_melee"),
 ("break away on 2+", R, "const BREAK_ON := 3", "const BREAK_ON := 2", "test_turf_melee"),
 ("jump down needs the drop", R, "base = ceili(float(j.length) - 0.01) - 1", "base = ceili(float(j.length) - 0.01)", "test_turf_moves"),
 ("gap needs the gap + 2", R, "base = ceili(float(j.length) - 0.01) + 1", "base = ceili(float(j.length) - 0.01) + 2", "test_turf_moves"),
 ("falls hit with the full height", R, "var punch := maxi(1, ceili(h / 2.0 - 0.001))", "var punch := maxi(1, ceili(h - 0.001))", "test_turf_moves"),
 ("a failed Steady is free", R, "\t\t\tif not t.pass:\n\t\t\t\tu.actions -= 1", "\t\t\tif false:\n\t\t\t\tu.actions -= 1", "test_turf_actions"),
 ("a failed Rally does not flee", R, "\t\t\tflee(b, u)\n\t\t\treturn {\"end\": true}", "\t\t\treturn {}", "test_turf_actions"),
 ("a Boss calls three", R, 'var n := 2 if u.role == "boss"', 'var n := 3 if u.role == "boss"', "test_turf_actions"),
 ("cracking within 2\"", R, "const CRACK := 3.0", "const CRACK := 2.0", "test_turf_injury"),
 ("no Boss bonus to Nerve", R, "\t\t\tif o.role == \"boss\" and o.is_up() and b.space.distance(f, o) <= BOSS_RANGE:\n\t\t\t\tbonus += 1", "\t\t\tif false:\n\t\t\t\tbonus += 1", "test_turf_injury"),
 ("Hold tests at a quarter", R, "const HOLD_SHARE := 0.5", "const HOLD_SHARE := 0.25", "test_turf_injury"),
 ("nobody bleeds", R, "var out := r <= BLEED_ON", "var out := false", "test_turf_injury"),
 ("no fewest-up priority bonus", R, "if up_count(b, s) == fewest and most > fewest:", "if false:", "test_turf_round"),
 ("Spread hits on 3+", R, "const SPREAD_ON := 4", "const SPREAD_ON := 3", "test_turf_shooting"),
 ("Ignite on 5+", R, "const IGNITE_ON := 4", "const IGNITE_ON := 5", "test_turf_shooting"),
 ("jams at the reliability number too", R, "var jammed := t < rel", "var jammed := t <= rel", "test_turf_shooting"),
 ("Few one more use", R, "if few > 0 and int(we.used) >= few:", "if few > 0 and int(we.used) > few:", "test_turf_shooting"),
 ("Hit the dirt on 4+", R, "const DUCK_ON := 5", "const DUCK_ON := 4", "test_turf_shooting"),
 ("Cumbersome fires with Shoot", R, 'if action == "shoot" and bool(data.weapon(wid).traits.get("cumbersome", false)):', "if false:", "test_turf_shooting"),
 ("charge reach Move + 2", R, "const CHARGE_EXTRA := 3.0", "const CHARGE_EXTRA := 2.0", "test_turf_melee"),
 ("a snap shot never stops a charge", R, "if not u.is_up() or u.pinned or not u.on_table():\n\t\t\t\tb.record(\"charge_failed\"", "if false:\n\t\t\t\tb.record(\"charge_failed\"", "test_turf_melee"),
 ("no rewind for a question", "addons/tabletop/battle.gd", "\t\t_load(saved)\n", "\t\tpass\n", "test_turf_shooting"),
 ("late arrivals on 5+", "rulesets/turf/turf_scenario.gd", "var ok := r >= need", "var ok := r > need", "test_turf_scenarios"),
 ("first advance costs 5", "rulesets/turf/turf_campaign.gd", "const ADVANCE_BASE := 6", "const ADVANCE_BASE := 5", "test_turf_campaign"),
 ("nobody dies", "rulesets/turf/turf_campaign.gd", "\t\t\t\t\tif r <= 1:\n\t\t\t\t\t\tdead = true", "\t\t\t\t\tif false:\n\t\t\t\t\t\tdead = true", "test_turf_campaign"),
 ("greenhorns over half allowed", "rulesets/turf/turf_gang.gd", 'if int(counts.greenhorn) > n / 2:', 'if false:', "test_turf_gang"),
 ("weapons limit 4", "rulesets/turf/turf_gang.gd", "const MAX_WEAPONS := 3", "const MAX_WEAPONS := 4", "test_turf_gang"),
 ("seat order skips a gang", "addons/tabletop/battle.gd", "for k in range(1, sides + 1):", "for k in range(2, sides + 2):", "test_turf_round"),
]
env = dict(os.environ)
env.setdefault("SKIRMISH_XDG", os.path.expanduser("~/.cache/skirmish-tracks/turf/xdg"))
out = []
ONLY = os.environ.get("ONLY", "")
for name, f, old, new, test in M:
    if ONLY and name not in ONLY.split("|"):
        continue
    p = os.path.join(ROOT, f)
    src = open(p).read()
    if src.count(old) != 1:
        out.append((name, "NOT FOUND (%d)" % src.count(old), test)); print(out[-1], flush=True); continue
    try:
        open(p, "w").write(src.replace(old, new))
        r = subprocess.run(["timeout", "600", "tools/client_godot.sh", "--headless", "-s", "res://tools/run_tests.gd", "--", test], cwd=ROOT, env=env, capture_output=True, text=True)
        m = re.search(r"(\d+) tests, (\d+) checks, (\d+) failed", r.stdout)
        failed = int(m.group(3)) if m else -1
        errs = r.stdout.count("SCRIPT ERROR")
        out.append((name, "failed %d checks%s" % (failed, ", %d script errors" % errs if errs else ""), test))
    finally:
        open(p, "w").write(src)
    print(out[-1], flush=True)
caught = sum(1 for o in out if o[1].startswith("failed") and not o[1].startswith("failed 0"))
print("caught %d of %d" % (caught, len(out)))
print("ALL PASS" if caught == len(out) and out else "FAILED")
sys.exit(0 if caught == len(out) and out else 1)
