## Turf battles with the computer on every side:
##   godot --headless -s res://tools/turf_battle.gd -- gangs=bruisers,swifts budget=800 seed=1 games=1 table=random scenario=scrap
## One game prints what happened; several print the tally, refused actions and timing.
## gangs: two or more gang ids (TurfData), comma-separated. swap=1 alternates the seats.
extends SceneTree

func _init() -> void:
	var opt := {"gangs": "bruisers,swifts", "budget": "800", "seed": "1", "games": "1", "table": "random", "scenario": "scrap", "swap": "0", "verbose": "0"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var gangs: Array = Array(str(opt.gangs).split(","))
	var games := int(opt.games)
	var wins := {}
	var by_gang := {}
	for g in gangs:
		by_gang[g] = 0
	var draws := 0
	var whys := {}
	var refused := 0
	var rounds := 0
	var unfinished := 0
	var t0 := Time.get_ticks_msec()
	for g in games:
		var order := gangs.duplicate()
		if opt.swap == "1" and g % 2 == 1:
			order.reverse()
		var b := TurfMatch.setup_match(order, int(opt.budget), int(opt.seed) + g, {"table": opt.table, "scenario": opt.scenario})
		if games == 1 or opt.verbose == "1":
			_print_setup(b)
			if games == 1:
				b.event.connect(_print_event)
		refused += TurfMatch.play(b)
		for ev in b.events:
			if ev.type == "refused":
				var k := "%s: %s" % [ev.action, ev.why]
				whys[k] = int(whys.get(k, 0)) + 1
		if not b.over:
			unfinished += 1
		rounds += b.round_no
		var w := b.rules.winner(b)
		if w < 0:
			draws += 1
		else:
			wins[w] = int(wins.get(w, 0)) + 1
			by_gang[order[w]] = int(by_gang[order[w]]) + 1
		if games == 1:
			print("score %s, winner %d, %d rounds, why %s" % [str(b.state.get("final_score", [])), w, b.round_no, str(b.state.get("why", ""))])
	var ms := Time.get_ticks_msec() - t0
	var seats: Array = []
	for s in gangs.size():
		seats.append(str(wins.get(s, 0)))
	var names: Array = []
	for g in gangs:
		names.append("%s %d" % [g, by_gang[g]])
	print("%s, %s, %s, %d game(s): seats %s, gangs %s, %d drawn" % [", ".join(gangs), opt.scenario, opt.table, games, " / ".join(seats), ", ".join(names), draws])
	print("average rounds %.1f, unfinished %d, %.0f ms a battle, actions refused %d" % [float(rounds) / maxi(1, games), unfinished, float(ms) / maxi(1, games), refused])
	for k in whys:
		print("  refused %dx  %s" % [whys[k], k])
	quit(0)

func _print_setup(b: TTBattle) -> void:
	var sc: Dictionary = b.state.scenario
	print("scenario %s, attacker %d, table %s" % [sc.id, int(sc.attacker), str(b.state.setup.table)])
	for s in b.sides:
		var r: Dictionary = b.state.setup.rosters[s]
		print("side %d: %s, %d" % [s, r.name, TurfGang.cost(r)])
		for u in b.units:
			if u.side == s:
				print("   %s%s" % [u.describe(), " (late)" if u.late else ""])

func _print_event(ev: Dictionary) -> void:
	var e := ev.duplicate()
	e.erase("round")
	if ev.type in ["move"]:
		print("  %s %s %.1f\" to (%.1f, %.1f, %.1f)" % [ev.name, ev.kind, ev.inches, ev.to.x, ev.to.y, ev.to_z])
	elif ev.type == "round":
		print("-- round %d, side %d first" % [ev.round, ev.first])
	elif ev.type in ["activation_end", "deploy"]:
		pass
	else:
		print("  %s" % JSON.stringify(TTPlain.plain(e, false)))
