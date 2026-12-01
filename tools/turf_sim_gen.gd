## Battles on generated tables, computer against computer, two to four gangs:
##   godot --headless -s res://tools/turf_sim_gen.gd -- sides=3 games=60 seed=1
##       [scenario=random] [kinds=a,b] [heights=a,b] [crowd=normal] [size=36] [budget=800]
## Each game: a table made by TurfTableGen (the place and height go round, the table's seed
## is the game's), the gangs taken in turn from the six so every gang sits in every seat,
## the scenario (random: one for that many gangs). Prints how often each seat won, each
## gang's share, refusals, battles that did not end, the time a battle takes by table
## height, and one RESULT line.
extends SceneTree

const GANGS := ["bruisers", "swifts", "gunhands", "mob", "shades", "bulwarks"]

func _init() -> void:
	var opt := {"sides": "2", "games": "24", "seed": "1", "scenario": "random", "kinds": ",".join(TurfTableGen.KINDS),
		"heights": ",".join(TurfTableGen.HEIGHTS), "crowd": "normal", "size": "36", "budget": "800"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var sides := int(opt.sides)
	var kinds: Array = Array(str(opt.kinds).split(","))
	var heights: Array = Array(str(opt.heights).split(","))
	var seat_won: Array = []
	seat_won.resize(sides)
	seat_won.fill(0)
	var gang_won := {}
	var gang_played := {}
	var draws := 0
	var refused := 0
	var unfinished := 0
	var no_table := 0
	var by_height := {}
	var t0 := Time.get_ticks_msec()
	var games := int(opt.games)
	for g in games:
		var sd := int(opt.seed) + g
		var order: Array = []
		for i in sides:
			order.append(GANGS[(g + i * (1 + g / GANGS.size())) % GANGS.size()])
		var kind: String = kinds[g % kinds.size()]
		var height: String = heights[(g / kinds.size()) % heights.size()]
		var code := "%s-%s-%s-%s-%d" % [kind, height, opt.crowd, opt.size, sd]
		var sc := str(opt.scenario)
		if sc == "random":
			var list := TurfScenario.for_sides(sides)
			sc = list[sd % list.size()]
		var tb := Time.get_ticks_msec()
		var b := TurfMatch.setup_match(order, int(opt.budget), sd, {"table": "gen:" + code, "scenario": sc})
		if not b.state.setup.has("layout"):
			no_table += 1
			print("NO TABLE %s for %s" % [code, sc])
			continue
		refused += TurfMatch.play(b)
		var bh: Array = by_height.get(height, [0, 0, 0.0])
		bh[0] += 1
		bh[1] += Time.get_ticks_msec() - tb
		bh[2] += b.round_no
		by_height[height] = bh
		if not b.over:
			unfinished += 1
		for i in sides:
			gang_played[order[i]] = int(gang_played.get(order[i], 0)) + 1
		var w := b.rules.winner(b)
		if w < 0:
			draws += 1
		else:
			seat_won[w] += 1
			gang_won[order[w]] = int(gang_won.get(order[w], 0)) + 1
	for k in by_height:
		var bh: Array = by_height[k]
		print("  table %s: %d battles, %d ms a battle, %.1f rounds" % [k, bh[0], bh[1] / maxi(1, bh[0]), float(bh[2]) / maxi(1, bh[0])])
	for gname in GANGS:
		if gang_played.has(gname):
			print("  %s won %d of %d (fair share %.2f)" % [gname, int(gang_won.get(gname, 0)), int(gang_played[gname]), float(gang_won.get(gname, 0)) / gang_played[gname] * sides])
	var seats: Array = []
	for i in sides:
		seats.append(str(seat_won[i]))
	print("RESULT sides=%d games=%d seats=%s draws=%d refused=%d unfinished=%d no_table=%d ms=%d" % [sides, games, "/".join(seats), draws, refused, unfinished, no_table,
		(Time.get_ticks_msec() - t0) / maxi(1, games)])
	quit(1 if refused > 0 or unfinished > 0 or no_table > 0 else 0)
