## Campaign balance, the computer running every gang over many campaigns:
##   godot --headless -s res://tools/turf_campaign_stats.gd -- campaigns=12 cycles=6 gangs=all seed=1
## For each battle it notes who fought and who won. Reports:
##   - later win share of gangs that lost both of their first two battles, and of those that
##     won both (a game that snowballs: low for the first, high for the second);
##   - gangs that never won;
##   - money held after each downtime (the computer's unspent funds), on average and the most;
##   - the value of the most and the least valuable gang at the end.
extends SceneTree

func _init() -> void:
	var opt := {"campaigns": "12", "cycles": "6", "gangs": "all", "seed": "1"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var all: Array = TurfData.base().list("gangs").map(func(g): return str(g.id))
	var gangs: Array = all if str(opt.gangs) == "all" else Array(str(opt.gangs).split(","))
	var early_lost := [0, 0]
	var early_won := [0, 0]
	var winless := 0
	var total_gangs := 0
	var held: Array = []
	var held_max := 0
	var spread: Array = []
	var refused := 0
	var t0 := Time.get_ticks_msec()
	for k in int(opt.campaigns):
		var c := TurfCampaign.start(gangs, {"seed": int(opt.seed) + 1000 * k, "cycles": int(opt.cycles)})
		var results := {}
		for gi in gangs.size():
			results[gi] = []
		var guard := 0
		while not bool(c.over) and guard < 500:
			guard += 1
			var phase := str(c.phase)
			var r := TurfCampaign.step(c)
			refused += int(r.get("refused", 0))
			if phase == "aftermath":
				for bt in c.pending:
					var w := int(bt.result.winner)
					for gi in [int(bt.challenger), int(bt.other)]:
						results[gi].append(1.0 if w == gi else (0.5 if w < 0 else 0.0))
			if phase == "downtime":
				for g in c.gangs:
					held.append(int(g.funds))
					held_max = maxi(held_max, int(g.funds))
		var values: Array = []
		for gi in gangs.size():
			total_gangs += 1
			var rs: Array = results[gi]
			if not rs.has(1.0):
				winless += 1
			if rs.size() >= 3:
				var later: float = 0.0
				for x in rs.slice(2):
					later += x
				if rs[0] == 0.0 and rs[1] == 0.0:
					early_lost[0] += later
					early_lost[1] += rs.size() - 2
				elif rs[0] == 1.0 and rs[1] == 1.0:
					early_won[0] += later
					early_won[1] += rs.size() - 2
			values.append(TurfGang.cost(c.gangs[gi], TurfData.base()))
		values.sort()
		spread.append([values[0], values[-1]])
	var avg_held := 0.0
	for h in held:
		avg_held += h
	avg_held /= maxf(1.0, held.size())
	var lo := 0.0
	var hi := 0.0
	for s in spread:
		lo += float(s[0])
		hi += float(s[1])
	lo /= maxf(1.0, spread.size())
	hi /= maxf(1.0, spread.size())
	print("%d campaigns x %d gangs x %d cycles, %d s" % [int(opt.campaigns), gangs.size(), int(opt.cycles), (Time.get_ticks_msec() - t0) / 1000])
	print("after losing both of the first two battles: later share %.3f (%d battles)" % [early_lost[0] / maxf(1.0, early_lost[1]), early_lost[1]])
	print("after winning both of the first two battles: later share %.3f (%d battles)" % [early_won[0] / maxf(1.0, early_won[1]), early_won[1]])
	print("gangs that never won: %d of %d" % [winless, total_gangs])
	print("money held after downtime: %.0f on average, %d at most" % [avg_held, held_max])
	print("value at the end: least %.0f, most %.0f on average (ratio %.2f)" % [lo, hi, hi / maxf(1.0, lo)])
	print("refused actions: %d" % refused)
	print("ALL PASS" if refused == 0 else "FAILED")
	quit(0 if refused == 0 else 1)
