## Whole Turf battles through commands: replay from the seed and the log, continuing from a
## mid-battle save on a table with levels, a person asked mid-command, three gangs on one
## table, the pack door, and the tables themselves.
extends TTTest

func _play_to(b: TTBattle, round_no: int, extra: int) -> void:
	var guard := 0
	while not b.over and b.round_no < round_no and guard < 5000:
		guard += 1
		TurfMatch.ai_step(b)
	for i in extra:
		if b.over:
			break
		TurfMatch.ai_step(b)

func test_a_battle_replays_from_its_seed_and_commands() -> void:
	var b := TurfMatch.setup_match(["bruisers", "swifts"], 800, 11, {"table": "towers"})
	var refused := TurfMatch.play(b)
	eq(refused, 0, "no refused actions")
	ok(b.over, "the battle ended")
	var again := TurfMatch.replay(b.state.setup, b.get_meta("commands"))
	ok(again.over, "the replay ends too")
	eq(TurfSnapshot.events_json(again), TurfSnapshot.events_json(b), "the same events, die for die")
	for i in b.units.size():
		ok(b.units[i].pos.is_equal_approx(again.units[i].pos) and is_equal_approx(b.units[i].elev, again.units[i].elev), "%s ends in the same place" % b.units[i].name)
	eq(again.rules.winner(again), b.rules.winner(b), "the same winner")

func test_a_mid_battle_save_goes_on_identically_on_a_table_with_levels() -> void:
	var b := TurfMatch.setup_match(["gunhands", "shades"], 800, 7, {"table": "stacks"})
	_play_to(b, 3, 5)
	ok(not b.over, "saved mid-battle (round %d)" % b.round_no)
	var text := TurfSnapshot.to_json(b)
	var c := TurfSnapshot.from_json(text)
	eq(TurfSnapshot.to_json(c), text, "a restored battle saves to the same text")
	TurfMatch.play(b)
	TurfMatch.play(c)
	eq(TurfSnapshot.events_json(c), TurfSnapshot.events_json(b), "both go on to the same end")
	var high := 0
	for ev in b.events:
		if ev.type == "move" and float(ev.get("to_z", 0.0)) > 1.0:
			high += 1
	ok(high > 0, "someone moved up a level (%d moves)" % high)
	var r := TurfMatch.replay(c.state.setup, c.get_meta("commands"))
	eq(TurfSnapshot.events_json(r), TurfSnapshot.events_json(b), "and the log of the restored one replays it all")

func test_a_person_is_asked_and_the_log_replays_with_the_answers() -> void:
	var b := TurfMatch.setup_match(["swifts", "gunhands"], 800, 3, {"table": "scrapyard", "humans": [false, true]})
	var asks := 0
	var guard := 0
	while not b.over and guard < 6000:
		guard += 1
		var q := TurfMatch.pending_question(b)
		if not q.is_empty():
			eq(q.side, 1, "only the person's side is asked")
			ok(TurfMatch.submit(b, {"type": "activate", "unit": 1, "action": "end", "params": {}}).has("error"), "nothing else while a question waits")
			var v: Variant = true if q.kind == "duck" else q.weapons[0]
			var res := TurfMatch.submit(b, {"type": "answer", "value": v})
			ok(not res.has("error"), "answered: %s" % str(res))
			asks += 1
			continue
		var cmd := TurfMatch.ai_command(b)
		if cmd.is_empty():
			break
		var res := TurfMatch.submit(b, cmd)
		if res.has("error") and str(cmd.get("type", "")) == "activate":
			TurfMatch.submit(b, {"type": "activate", "unit": cmd.unit, "action": "end", "params": {}})
	ok(b.over, "finished")
	ok(asks > 0, "the person was asked (%d)" % asks)
	var r := TurfMatch.replay(b.state.setup, b.get_meta("commands"))
	eq(TurfSnapshot.events_json(r), TurfSnapshot.events_json(b), "the log, with its answers, replays it")

func test_three_gangs_on_one_table() -> void:
	for sc in ["scrap", "grab", "hold"]:
		var b := TurfMatch.setup_match(["mob", "shades", "swifts"], 800, 5, {"scenario": sc, "table": "market"})
		eq(b.sides, 3, "three sides")
		var refused := TurfMatch.play(b)
		eq(refused, 0, "%s: no refused actions" % sc)
		ok(b.over, "%s: it ends" % sc)
		var acted := {}
		for ev in b.events:
			if ev.type == "activation_end":
				acted[TurfRules.fighter_by_id(b, int(ev.unit)).side] = true
		eq(acted.size(), 3, "%s: all three gangs acted" % sc)

func test_the_pack_door() -> void:
	var p := TurfPack.new()
	eq(p.id(), "turf", "id")
	ok(p.layouts().size() >= 6, "six tables")
	var b := p.setup_match({"gangs": ["bulwarks", "mob"], "seed": 2, "table": "docks"})
	eq(p.phase(b), "deploy", "deployment first")
	var guard := 0
	while not b.over and guard < 6000:
		guard += 1
		if p.ai_step(b).done:
			break
	ok(b.over, "played through the door")
	var v := p.view(b)
	eq(v.sides, 2, "a plain view")
	ok(JSON.stringify(v) != "", "JSON-safe")
	var c := p.restore(p.save(b))
	eq(TurfSnapshot.events_json(c), TurfSnapshot.events_json(b), "save and restore")

func test_every_table_loads_and_every_upper_level_can_be_reached() -> void:
	var names := TurfMatch.table_names()
	ok(names.size() >= 6, "at least six tables (%d)" % names.size())
	for n in names:
		var s := TTFlatSpace.new()
		s.load_terrain(TurfMatch.load_table(n))
		var b := TTBattle.new(TurfRules.new(), s, TTDice.new(1))
		var t := s.terrain
		eq(t.size, Vector2(36, 36), "%s: 36\" square" % n)
		var raised := 0
		for sf in t.surfaces:
			if int(sf.piece) < 0 or sf.kind == "slope":
				continue
			raised += 1
			var spot := Vector2.ZERO
			var found := false
			for i in t.node_s.size():
				if t.node_s[i] == int(sf.id):
					spot = t.node_xy[i]
					found = true
					break
			ok(found, "%s: %s at %.1f has room" % [n, t.pieces[sf.piece].id, sf.h])
			if not found:
				continue
			var start := Vector2.ZERO
			var best := INF
			for i in t.node_s.size():
				var dd := t.node_xy[i].distance_to(spot)
				if t.node_s[i] == 0 and dd < best and dd > 3.0:
					best = dd
					start = t.node_xy[i]
			# A piece marked cover only has no way up by design (rulebook, section 5).
			if bool(t.pieces[sf.piece].src.get("cover_only", false)):
				continue
			var u := TurfFighter.new()
			b.add(u)
			s.units = b.units
			s.place(u, start, 0.0)
			# Walking, stairs and ladders: no jump, no face climbed.
			var opts := (b.rules as TurfRules).move_opts(u, {"no_jumps": true})
			opts["dest_z"] = float(sf.h)
			var plan := s.plan_move(u, spot, 200.0, opts)
			near(plan.end_z, float(sf.h), "%s: %s (%.1f up) reached from the ground" % [n, t.pieces[sf.piece].id, sf.h], 0.05)
			b.units.erase(u)
		ok(raised >= 2, "%s has upper levels (%d)" % [n, raised])
		# Every place on a piece that is not cover only is reached; a cover only mark is
		# honest (no way up there); and some height is still worth fighting for.
		var high := 0.0
		var rep := TurfTableGen.reach_report(TurfMatch.load_table(n))
		for id in rep:
			var e: Dictionary = rep[id]
			if bool(e.cover_only):
				eq(int(e.reached), 0, "%s: %s is cover only and nobody walks or climbs onto it" % [n, id])
			else:
				eq(int(e.reached), int(e.places), "%s: all of %s reached from the ground" % [n, id])
				high = maxf(high, float(e.top))
		ok(high >= 2.0, "%s: a reachable place 2\" up or more (%.1f)" % [n, high])
		var c := TurfScenario.stand_spot(b, Vector2(18, 18))
		ok(c[0].distance_to(Vector2(18, 18)) < 4.0, "%s: room near the centre for a marker" % n)
		# Every spot a scenario can put an objective at lands where a fighter can get to it
		# without a jump: never on a container or crates nobody can climb.
		var reach := TurfTableGen.ground_reach(t)
		var zones := ["edges", "raid"] + (["corners"] if t.pieces.size() > 0 and n in ["highrise", "stacks"] else [])
		for zk in zones:
			for o in TurfTableGen.objective_spots(zk, 36.0):
				var at: Array = TurfScenario.stand_spot(b, o.at)
				var node := t.node_at(at[0], float(at[1]))
				ok(node >= 0 and reach.has(node), "%s: %s (%s) lands at (%.1f, %.1f) %.1f\" up, reached from the ground" % [n, o.what, zk, at[0].x, at[0].y, at[1]])
