## One pairing of Turf gangs, computer against computer, over every table:
##   godot --headless -s res://tools/turf_sim.gd -- a=bruisers b=swifts games=10 budget=800 seed=1 scenario=scrap tables=all
## games: per table; seats alternate every game. scenario: an id or "random" (a two-gang or
## any-gang scenario each game). Prints one RESULT line for tools/turf_sim_all.sh and a few
## lines of what happened (refused actions with their reasons, climbs, calls, timing).
extends SceneTree

func _init() -> void:
	var opt := {"a": "bruisers", "b": "swifts", "games": "10", "budget": "800", "seed": "1", "scenario": "scrap", "tables": "all"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var tables: Array = TurfMatch.table_names() if opt.tables == "all" else Array(str(opt.tables).split(","))
	var games := int(opt.games)
	var won := {opt.a: 0, opt.b: 0}
	var seat := [0, 0]
	var draws := 0
	var refused := 0
	var unfinished := 0
	var rounds := 0
	var climbs := 0
	var calls := 0
	var works := 0
	var escapes := 0
	var shots := 0
	var covered := 0
	var high := 0
	var charges := 0
	var n := 0
	var whys := {}
	var scen := {}
	var t0 := Time.get_ticks_msec()
	var seed0 := int(opt.seed)
	for ti in tables.size():
		for g in games:
			var flip := g % 2 == 1
			var order: Array = [opt.b, opt.a] if flip else [opt.a, opt.b]
			var sd := seed0 + ti * 1000 + g
			var sc := str(opt.scenario)
			if sc == "random":
				sc = TurfScenario.for_sides(2)[sd % TurfScenario.for_sides(2).size()]
			var b := TurfMatch.setup_match(order, int(opt.budget), sd, {"table": tables[ti], "scenario": sc})
			refused += TurfMatch.play(b)
			n += 1
			scen[sc] = int(scen.get(sc, 0)) + 1
			if not b.over:
				unfinished += 1
			rounds += b.round_no
			var w := b.rules.winner(b)
			if w < 0:
				draws += 1
			else:
				won[order[w]] += 1
				seat[w] += 1
			for ev in b.events:
				match str(ev.type):
					"refused":
						var k := "%s: %s" % [ev.action, ev.why]
						whys[k] = int(whys.get(k, 0)) + 1
					"move":
						if float(ev.get("to_z", 0.0)) >= 2.0 and float(ev.get("from_z", 0.0)) < 1.0:
							climbs += 1
					"call":
						calls += 1
					"work":
						works += 1
					"escape":
						escapes += 1
					"charge":
						charges += 1
					"shoot":
						shots += 1
						if str(ev.get("cover", "")) != "":
							covered += 1
						if (ev.get("mods", {}) as Dictionary).has("high"):
							high += 1
	var ms := Time.get_ticks_msec() - t0
	print("RESULT %s %s games=%d a=%d b=%d draws=%d seat0=%d seat1=%d refused=%d unfinished=%d ms=%d rounds=%.2f climbs=%d calls=%d" % [
		opt.a, opt.b, n, won[opt.a], won[opt.b], draws, seat[0], seat[1], refused, unfinished, ms / maxi(1, n), float(rounds) / maxi(1, n), climbs, calls])
	print("  per battle: %.1f shots (%.0f%% at a target in cover, %.0f%% from high ground), %.1f charges, %.1f calls, %.1f climbs, %.1f works, %.2f escapes" % [
		float(shots) / maxi(1, n), 100.0 * covered / maxi(1, shots), 100.0 * high / maxi(1, shots), float(charges) / maxi(1, n),
		float(calls) / maxi(1, n), float(climbs) / maxi(1, n), float(works) / maxi(1, n), float(escapes) / maxi(1, n)])
	for k in whys:
		print("  refused %dx %s" % [whys[k], k])
	print("  scenarios %s" % str(scen))
	quit(0)
