## A Turf campaign with the computer running every gang, saved to JSON and loaded back after
## every step, checked against the same campaign run without saving:
##   godot --headless -s res://tools/turf_campaign.gd -- gangs=bruisers,swifts,mob,shades cycles=4 seed=1
## Prints each step, the standings, and how long a cycle takes.
extends SceneTree

func _init() -> void:
	var opt := {"gangs": "bruisers,swifts,mob,shades", "cycles": "4", "seed": "1", "quiet": "0"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var gangs := Array(str(opt.gangs).split(","))
	var o := {"seed": int(opt.seed), "cycles": int(opt.cycles)}
	var saved := TurfCampaign.start(gangs, o)
	var plain := TurfCampaign.start(gangs, o)
	var steps := 0
	var mismatch := 0
	var refused := 0
	var t0 := Time.get_ticks_msec()
	var cycle_ms: Array = []
	var cyc_t := Time.get_ticks_msec()
	var at_cycle := 0
	while not bool(saved.over) and steps < 500:
		steps += 1
		var text := TurfCampaign.save(saved)
		saved = TurfCampaign.load_text(text)
		var a := TurfCampaign.step(saved)
		TurfCampaign.step(plain)
		refused += int(a.get("refused", 0))
		if opt.quiet != "1":
			print("  %s" % JSON.stringify(a))
		if TurfCampaign.save(saved) != TurfCampaign.save(plain):
			mismatch += 1
			print("MISMATCH after step %d (%s)" % [steps, str(a.get("step", ""))])
		if int(saved.cycle) != at_cycle:
			cycle_ms.append(Time.get_ticks_msec() - cyc_t)
			cyc_t = Time.get_ticks_msec()
			at_cycle = int(saved.cycle)
	var ms := Time.get_ticks_msec() - t0
	for g in saved.gangs:
		print("%-10s standing %2d  %dW %dD %dL  funds %4d  fighters %2d  holdings %d  value %d" % [g.name, int(g.standing), int(g.wins),
			int(g.draws), int(g.losses), int(g.funds), (g.fighters as Array).size(), (g.holdings as Array).size(), TurfGang.cost(g)])
	print("winner: %s" % (saved.gangs[int(saved.winner)].name if int(saved.winner) >= 0 else "none"))
	var legal := 0
	for gi in saved.gangs.size():
		var g: Dictionary = saved.gangs[gi]
		var why := TurfCampaign.roster_problems(saved, gi)
		if why.is_empty():
			legal += 1
		else:
			print("  %s breaks the rules: %s" % [g.name, "; ".join(why)])
		var all := TurfGang.check(g)
		if not all.is_empty():
			print("  %s, after its losses: %s" % [g.name, "; ".join(all)])
	print("%d cycles, %d steps, %d mismatches, %d refused actions, %d of %d rosters legal, %d ms (cycles: %s ms)" % [int(saved.cycle), steps,
		mismatch, refused, legal, saved.gangs.size(), ms, ", ".join(cycle_ms.map(func(x): return str(x)))])
	var good: bool = mismatch == 0 and refused == 0 and bool(saved.over) and legal == saved.gangs.size()
	print("ALL PASS" if good else "FAILED")
	quit(0 if good else 1)
