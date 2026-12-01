## One pairing of Turf gangs, computer against computer, over every table:
##   godot --headless -s res://tools/turf_sim.gd -- a=bruisers b=swifts games=10 budget=800 seed=1 scenario=scrap tables=all
## games: per table; seats alternate every game. scenario: an id or "random" (a two-gang or
## any-gang scenario each game). tables: "all" (the hand-made ones), names, or "gen": a
## generated table every game (TurfTableGen; the place and height go round, the table's
## seed is the game's), "gen:<place>-<height>-<crowd>-<size>" for one recipe, or a whole
## code. Prints one RESULT line for tools/turf_sim_all.sh and a few lines of what happened
## (refused actions with their reasons, climbs, calls, timing by table height, and how the
## side that shot most from high ground fared).
extends SceneTree

func _init() -> void:
	var opt := {"a": "bruisers", "b": "swifts", "games": "10", "budget": "800", "seed": "1", "scenario": "scrap", "tables": "all"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var tables: Array = TurfMatch.table_names() if opt.tables == "all" else Array(str(opt.tables).split(","))
	var by_height := {}
	var high_side_won := 0
	var high_side_lost := 0
	var high_side_drew := 0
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
			var tname := str(tables[ti])
			var label := tname
			if tname == "gen":
				var kind: String = TurfTableGen.KINDS[g % TurfTableGen.KINDS.size()]
				var height: String = TurfTableGen.HEIGHTS[(g / TurfTableGen.KINDS.size()) % TurfTableGen.HEIGHTS.size()]
				tname = "gen:%s-%s-normal-36-%d" % [kind, height, sd]
				label = height
			elif tname.begins_with("gen:") and tname.count("-") == 3:
				tname = "%s-%d" % [tname, sd]
				label = tname.split("-")[1]
			var tb0 := Time.get_ticks_msec()
			var b := TurfMatch.setup_match(order, int(opt.budget), sd, {"table": tname, "scenario": sc})
			refused += TurfMatch.play(b)
			var bh: Array = by_height.get(label, [0, 0, 0.0, 0.0])
			bh[0] += 1
			bh[1] += Time.get_ticks_msec() - tb0
			bh[2] += b.round_no
			var wl := b.rules.winner(b)
			bh[3] += 0.5 if wl < 0 else (1.0 if order[wl] == opt.a else 0.0)
			by_height[label] = bh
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
			# Shots from 3" or more over the target, by side: did the side with more of them win?
			var high_by := [0, 0]
			for ev in b.events:
				if str(ev.type) == "shoot" and (ev.get("mods", {}) as Dictionary).has("high"):
					var sh := TurfRules.fighter_by_id(b, int(ev.unit))
					if sh != null and sh.side < 2:
						high_by[sh.side] += 1
			if high_by[0] != high_by[1]:
				var hs := 0 if high_by[0] > high_by[1] else 1
				if w < 0:
					high_side_drew += 1
				elif w == hs:
					high_side_won += 1
				else:
					high_side_lost += 1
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
	for k in by_height:
		var bh: Array = by_height[k]
		print("  table %s: %d battles, %s's share %.2f, %d ms a battle, %.1f rounds" % [k, bh[0], opt.a, float(bh[3]) / maxi(1, bh[0]), bh[1] / maxi(1, bh[0]), float(bh[2]) / maxi(1, bh[0])])
	print("HIGH the side that shot more from high ground: won %d, lost %d, drew %d" % [high_side_won, high_side_lost, high_side_drew])
	print("  scenarios %s" % str(scen))
	quit(0)
