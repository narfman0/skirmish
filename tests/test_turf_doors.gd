## Walls and doors (docs/turf_rules.md, section 5, "Doors and walls"): a building's walls
## stop feet, its ways in are doors and openings; a door is opened on the way for 2" of the
## move and shut as part of a Move or a Run for 2" more; a shut door stops sight and a
## Shove; the battle keeps every door's state through saves and replays.
extends TurfTestKit

## A hut 6" square at (18, 18) (walls x 15-21, y 15-21), a floor at 3" and a roof at 6", a
## ladder inside, a door on the ground floor in its south wall (y 21) and one on the first
## floor in its north wall (y 15) that opens onto nothing.
func _hut(windows: bool = true, open: bool = false) -> Array:
	return [
		{"id": "hut", "traits": ["elevated", "blocks_sight", "cover"], "height": 6.0, "floors": [3],
			"shape": "rect", "at": [18, 18], "size": [6, 6], "windows": windows},
		{"id": "hut_ladder", "traits": ["ladder"], "height": 6.0, "shape": "rect", "at": [16.5, 16.5], "size": [1, 1]},
		{"id": "hut_door", "kind": "door", "traits": ["door"], "wall": "hut", "height": 2.75,
			"shape": "rect", "at": [18, 21], "size": [2, 0.25], "open": open},
		{"id": "hut_upper", "kind": "door", "traits": ["door"], "wall": "hut", "base": 3.0, "height": 5.75,
			"shape": "rect", "at": [19, 15], "size": [2, 0.25]},
	]

func _opts(b: TTBattle, u: TurfFighter, z: float = -1.0) -> Dictionary:
	var o := rules(b).move_opts(u, {})
	if z >= 0.0:
		o["dest_z"] = z
	return o

func test_the_door_is_in_the_wall() -> void:
	var b := battle(_hut())
	var ds: Array = b.space.door_list()
	eq(ds.size(), 2, "two doors")
	var d: Dictionary = ds[0]
	eq(str(d.id), "hut_door", "the ground floor door")
	near((d.at as Vector2).x, 18.0, "in the middle of where it was put")
	near((d.at as Vector2).y, 21.0, "on the wall")
	near(float(d.z), 0.0, "on the ground floor")
	near(float(ds[1].z), 3.0, "the other on the first floor")
	ok(not bool(d.open), "shut at the start (the table's default)")
	var open := battle(_hut(true, true))
	ok(bool(open.space.door_list()[0].open), "or open when the table says so")

func test_walls_stop_feet() -> void:
	var b := battle(_hut())
	var u := fighter(b, 0, Vector2(18, 24))
	fighter(b, 1, Vector2(30, 4))
	go(b)
	ok(b.space.can_stand(u, Vector2(18, 18), 0.0), "the ground floor inside is a place to stand")
	ok(not b.space.can_stand(u, Vector2(18, 21.3), 0.0), "nobody stands in the doorway")
	ok(not b.space.can_stand(u, Vector2(15.3, 18), 0.0), "nor against a wall")
	# Without a cost for doors (a ruleset that has none) the shut door is wall.
	var plan := b.space.plan_move(u, Vector2(18, 18), INF, {})
	ok((plan.end as Vector2).distance_to(Vector2(18, 18)) > 2.0, "no way in through the wall")
	# A fighter on the first floor can't step off it through the wall.
	var v := fighter(b, 0, Vector2(17, 19), {"z": 3.0})
	var out := b.space.plan_move(v, Vector2(17, 24), INF, _opts(b, v, 0.0))
	ok(float(out.end_z) > 2.5 or (out.end as Vector2).y < 21.0, "no stepping off a floor through a wall")

func test_a_move_through_a_shut_door_costs_two_inches_more_and_opens_it() -> void:
	var b := battle(_hut())
	var u := fighter(b, 0, Vector2(18, 24), {"move": 9})
	fighter(b, 1, Vector2(30, 4))
	go(b)
	var shut := b.space.plan_move(u, Vector2(18, 18), INF, _opts(b, u))
	near((shut.end as Vector2).distance_to(Vector2(18, 18)), 0.0, "in through the door")
	eq((shut.doors as Array).size(), 1, "the plan opens one door")
	eq(str(shut.doors[0].id), "hut_door", "this one")
	b.space.set_door("hut_door", true)
	var open := b.space.plan_move(u, Vector2(18, 18), INF, _opts(b, u))
	b.space.set_door("hut_door", false)
	eq((open.doors as Array).size(), 0, "an open door is walked through")
	near(float(shut.inches) - float(open.inches), 2.0, "2\" more to open it")
	var from := b.dice.rolled
	act(b, u, "move", {"dest": Vector2(18, 18)})
	near(u.pos.distance_to(Vector2(18, 18)), 0.0, "the Move gets there")
	var ev := last(b, "door")
	eq(str(ev.get("door", "")), "hut_door", "a door event")
	ok(bool(ev.get("open", false)), "it is opened")
	eq(int(ev.get("unit", 0)), u.id, "by the fighter")
	ok(b.space.door_open("hut_door"), "and stays open")
	ok(bool(b.state.doors.hut_door), "in the battle's state")
	used_exactly(b, from, 0, "no dice")

func test_with_too_little_left_the_door_stays_shut() -> void:
	var b := battle(_hut())
	var u := fighter(b, 0, Vector2(18, 24), {"move": 8})
	fighter(b, 1, Vector2(30, 4))
	go(b)
	# Just inside: once at the door, the way through is all that is left.
	var to := Vector2(18, 20.25)
	b.space.set_door("hut_door", true)
	var open := b.space.plan_move(u, to, INF, _opts(b, u))
	b.space.set_door("hut_door", false)
	# Enough to walk through it open, and 1" over: not enough to open it.
	var plan := b.space.plan_move(u, to, float(open.inches) + 1.0, _opts(b, u))
	eq((plan.doors as Array).size(), 0, "the door is not opened")
	ok((plan.end as Vector2).y > 21.0, "the fighter stops outside")
	var plan2 := b.space.plan_move(u, to, float(open.inches) + 2.0, _opts(b, u))
	eq((plan2.doors as Array).size(), 1, "with 2\" more it is")
	near((plan2.end as Vector2).distance_to(to), 0.0, "and gets in")

func test_shutting_a_door_costs_two_inches() -> void:
	var b := battle(_hut())
	var u := fighter(b, 0, Vector2(18, 24), {"move": 8})
	fighter(b, 1, Vector2(30, 4))
	go(b)
	# Run in (16"), shutting the door behind: 2" to open, 2" to shut.
	var to := Vector2(18, 16.5)
	var full := b.space.plan_move(u, to, INF, _opts(b, u))
	var from := b.dice.rolled
	var why := rules(b).check(b, u, "move", {"dest": to, "close": ["hut_door"]})
	ok(why != "", "a Move of 8\" can't open, cross and shut it and get there: %s" % why)
	act(b, u, "run", {"dest": to, "close": ["hut_door"]})
	near(u.pos.distance_to(to), 0.0, "in")
	ok(not b.space.door_open("hut_door"), "shut behind")
	var doors: Array = b.events.filter(func(e): return e.type == "door")
	eq(doors.size(), 2, "opened, then shut")
	ok(not bool(doors[1].open), "the second shuts it")
	ok(float(full.inches) + 2.0 <= 16.0, "it fits a Run with 2\" for shutting")
	used_exactly(b, from, 0, "no dice")
	# Standing at a door shuts it without going anywhere, for 2".
	var c := battle(_hut(true, true))
	var w := fighter(c, 0, Vector2(18, 22))
	fighter(c, 1, Vector2(30, 4))
	go(c)
	eq(rules(c).check(c, w, "move", {"dest": w.pos, "close": ["hut_door"]}), "", "a fighter at the door may shut it")
	act(c, w, "move", {"dest": w.pos, "close": ["hut_door"]})
	ok(not c.space.door_open("hut_door"), "shut")
	var far := battle(_hut(true, true))
	var x := fighter(far, 0, Vector2(18, 28))
	fighter(far, 1, Vector2(30, 4))
	go(far)
	ok(rules(far).check(far, x, "move", {"dest": Vector2(10, 28), "close": ["hut_door"]}) != "", "a fighter far from a door can't")

func test_a_shut_door_stops_sight() -> void:
	# No windows: from inside, sight goes out only through the doorway.
	var b := battle(_hut(false))
	var u := fighter(b, 0, Vector2(18, 19))
	var e := fighter(b, 1, Vector2(18, 27))
	go(b)
	ok(not b.space.has_los(u, e), "the shut door hides them")
	b.space.set_door("hut_door", true)
	ok(b.space.has_los(u, e), "the open door shows them")
	b.space.set_door("hut_door", false)
	# With windows, a fighter inside sees out through the walls whatever the door.
	var w := battle(_hut(true))
	var wu := fighter(w, 0, Vector2(18, 19))
	var we := fighter(w, 1, Vector2(24, 27))
	go(w)
	ok(w.space.has_los(wu, we), "through the windows")

func test_a_shut_door_stops_a_shove() -> void:
	# On the first floor at the north door, which opens onto 3" of nothing.
	var b := battle(_hut())
	var t := fighter(b, 1, Vector2(19, 15.75), {"z": 3.0, "health": 1})
	var a := fighter(b, 0, Vector2(19, 16.75), {"z": 3.0})
	go(b)
	var from := b.dice.rolled
	rules(b).shove(b, a, t)
	near(t.elev, 3.0, "a shut door: still on the floor")
	eq(count(b, "fall"), 0, "no fall")
	used_exactly(b, from, 0, "no dice")
	# Open, the Shove goes through the doorway and over the edge: a 3" fall, Punch 2 v
	# Body 3 needs a 5+: a 4 does not hurt.
	b.space.set_door("hut_upper", true)
	b.dice.force([4])
	rules(b).shove(b, a, t)
	var f := last(b, "fall")
	ok(not f.is_empty(), "out through the open door, and a fall")
	near(t.elev, 0.0, "on the ground")
	ok(t.pos.y < 15.0, "outside")
	used_exactly(b, from, 1, "the hurt roll")

func test_every_place_on_the_hand_made_tables_is_reached_from_the_ground() -> void:
	for n in TurfMatch.table_names():
		var layout := TurfMatch.load_table(n)
		var b := battle(layout.pieces)
		var t: TTTerrain = (b.space as TTFlatSpace).terrain
		# From the middle of side 0's deployment zone (its home spot).
		var home: Array = TurfDeploy.zones("edges", 2, Vector2(36, 36), -1)[0].home
		var u := fighter(b, 0, Vector2(float(home[0]), float(home[1])))
		go(b)
		near(u.elev, 0.0, "%s: starts on the ground" % n)
		# Up by stairs, ramps and ladders only, doors opened on the way, no jump (the same
		# measure as test_turf_match's and TurfTableGen.ground_reach).
		var r: Dictionary = b.space.reach(u, INF, rules(b).move_opts(u, {"no_jumps": true}))
		var reached := {}
		for sp in r.spots:
			var node := t.node_at(Vector2(sp[0], sp[1]), float(sp[2]))
			if node >= 0:
				reached[t.node_s[node]] = true
		var has_nodes := {}
		for i in t.node_s.size():
			has_nodes[t.node_s[i]] = true
		for sid in has_nodes:
			var sf: Dictionary = t.surfaces[sid]
			var what := "ground" if int(sf.piece) < 0 else str(t.pieces[sf.piece].id)
			# A piece marked cover only has no way up by design (rulebook, section 5).
			if int(sf.piece) >= 0 and bool(t.pieces[sf.piece].src.get("cover_only", false)):
				ok(not reached.has(sid), "%s: %s at %.1f\" is cover only and not reached" % [n, what, float(sf.h)])
				continue
			ok(reached.has(sid), "%s: %s at %.1f\" is reached from the ground" % [n, what, float(sf.h)])

## A ladder inside a building that stands against its wall reaches over that wall to the
## roof from the street (a roof has no walls to cut the climb); set 1" in from the walls it
## does not, and the roof is reached from outside only through a door.
func test_a_ladder_against_a_wall_reaches_the_roof_from_outside() -> void:
	var against := _hut()
	against[1].at = [15.5, 16.5]
	var b := battle(against)
	var bad := TurfTableGen.ladders_through_walls((b.space as TTFlatSpace).terrain)
	ok(not bad.is_empty(), "the check finds the ladder against the wall: %s" % str(bad.slice(0, 1)))
	var u := fighter(b, 0, Vector2(13.5, 16.5))
	fighter(b, 1, Vector2(30, 4))
	go(b)
	var plan := b.space.plan_move(u, Vector2(16.0, 16.5), 10.0, _opts(b, u, 6.0))
	near(float(plan.end_z), 6.0, "from the street to the roof past the wall, 10\" of move")
	eq((plan.get("doors", []) as Array).size(), 0, "through no door")
	var c := battle(_hut())
	eq(TurfTableGen.ladders_through_walls((c.space as TTFlatSpace).terrain), [], "the ladder 1\" in reaches nothing outside")
	var v := fighter(c, 0, Vector2(13.5, 16.5))
	fighter(c, 1, Vector2(30, 4))
	go(c)
	var plan2 := c.space.plan_move(v, Vector2(16.5, 17.0), 10.0, _opts(c, v, 6.0))
	ok(float(plan2.end_z) < 0.5, "the roof is not reached from the street in 10\" (ends %.1f\" up)" % float(plan2.end_z))

## No ladder on any table, made by hand or by the generator, reaches a surface through a
## building's wall.
func test_no_ladder_reaches_through_a_wall() -> void:
	for n in TurfMatch.table_names():
		var t := TTTerrain.of(TurfMatch.load_table(n))
		var bad := TurfTableGen.ladders_through_walls(t)
		eq(bad.size(), 0, "%s: no ladder reaches through a wall %s" % [n, str(bad.slice(0, 2))])
	for code in ["streets-tall-normal-36-3", "streets-tall-dense-36-11", "streets-low-dense-36-5",
			"ruins-tall-normal-36-2", "ruins-low-dense-36-8", "works-tall-normal-36-4",
			"works-tall-dense-30-9", "yard-tall-sparse-36-7", "yard-low-normal-36-15"]:
		var made := TurfTableGen.make(TurfTableGen.parse(code))
		var t := TTTerrain.new()
		t._load(made.layout)
		var bad := TurfTableGen.ladders_through_walls(t)
		eq(bad.size(), 0, "%s: no ladder reaches through a wall %s" % [code, str(bad.slice(0, 2))])

func test_generated_buildings_have_doors_and_ruins_openings() -> void:
	var seen := {"door": 0, "opening": 0, "high": 0}
	for code in ["streets-tall-normal-36-3", "streets-low-dense-36-5", "ruins-tall-normal-36-2", "works-tall-normal-36-4", "yard-tall-sparse-36-7"]:
		var ch := TurfTableGen.parse(code)
		var made := TurfTableGen.make(ch)
		var layout: Dictionary = made.layout
		eq(TurfTableGen.check(layout, ch), [], "%s passes every check" % code)
		var t := TTTerrain.new()
		t._load(layout)
		for d in t.doors:
			seen["opening" if d.opening else "door"] += 1
			if float(d.lo) > 0.5:
				seen.high += 1
			ok(not (d.open_links as Array).is_empty() or not (d.through as Array).is_empty(), "%s: %s joins its two sides" % [code, d.id])
			var wp: Dictionary = t.pieces[d.wall]
			eq(str(wp.look) == "ruin", bool(d.opening), "%s: %s is %s" % [code, d.id, "an opening in a ruin" if d.opening else "a door in a building"])
		for i in t.walled:
			var on_ground := 0
			for d in t.doors:
				if int(d.wall) == i and float(d.lo) < 0.5:
					on_ground += 1
			ok(on_ground >= 1, "%s: %s has a way in on the ground floor" % [code, t.pieces[i].id])
	ok(seen.door > 0 and seen.opening > 0 and seen.high > 0, "doors, openings, and doorways above the ground: %s" % str(seen))

func test_door_states_survive_a_save_and_a_replay() -> void:
	var b := TurfMatch.setup_match(["gunhands", "shades"], 800, 7, {"table": "highrise"})
	var guard := 0
	while not b.over and guard < 4000 and (b.round_no < 2 or count(b, "door") == 0):
		guard += 1
		TurfMatch.ai_step(b)
	ok(count(b, "door") > 0, "a door was opened or shut by round %d" % b.round_no)
	ok(not b.over, "saved mid-battle")
	var text := TurfSnapshot.to_json(b)
	var c := TurfSnapshot.from_json(text)
	eq(c.state.doors, b.state.doors, "the saved battle keeps every door's state")
	var changed := 0
	for d in b.space.door_list():
		eq(c.space.door_open(str(d.id)), bool(d.open), "%s: the restored table has it the same" % d.id)
		if bool(d.open):
			changed += 1
	ok(changed > 0, "some door stands open (%d)" % changed)
	TurfMatch.play(b)
	TurfMatch.play(c)
	eq(TurfSnapshot.events_json(c), TurfSnapshot.events_json(b), "both go on to the same end")
	var r := TurfMatch.replay(b.state.setup, b.get_meta("commands"))
	eq(TurfSnapshot.events_json(r), TurfSnapshot.events_json(b), "the log replays it, doors and all")
	eq(r.state.doors, b.state.doors, "every door ends the same")
	# The public snapshot a client mirrors carries them too.
	var pack := TurfPack.new()
	var m := pack.restore(pack.public_snapshot(b, true))
	for d in b.space.door_list():
		eq(m.space.door_open(str(d.id)), bool(d.open), "%s: the mirror has it" % d.id)

func test_the_computer_shuts_a_door_behind_it_against_a_shooter() -> void:
	# Into a windowless hut by its open door, a rifle outside looking in through it.
	var b := battle(_hut(false, true))
	var u := fighter(b, 0, Vector2(18, 22), {"move": 8, "weapons": ["rifle"]})
	var e := fighter(b, 1, Vector2(18, 30), {"weapons": ["rifle"]})
	go(b)
	var best := {"dest": Vector2(18, 18), "dest_z": 0.0}
	eq(TurfAI._doors_to_shut(b, u, best, 8.0), ["hut_door"], "it shuts the door behind it")
	ok(b.space.door_open("hut_door"), "asking changes nothing")
	eq(TurfAI._doors_to_shut(b, u, best, 5.0), [], "not when the 2\" would leave it short")
	# With nobody to shoot through it, the door is left as it is.
	e.weapons = [{"id": "club", "jammed": false, "used": 0}]
	eq(TurfAI._doors_to_shut(b, u, best, 8.0), [], "no shooter, no reason")

func test_a_fighter_stands_at_a_door_with_its_base_within_an_inch() -> void:
	var b := battle(_hut(true, true))
	var u := fighter(b, 0, Vector2(18, 22.45))
	var v := fighter(b, 0, Vector2(12, 22.55))
	fighter(b, 1, Vector2(30, 4))
	go(b)
	# The doorway runs along y 21: u's base edge is 0.95" from it, v's (off its end) more.
	eq(rules(b).check(b, u, "move", {"dest": u.pos, "close": ["hut_door"]}), "", "0.95\": at the door")
	ok(rules(b).check(b, v, "move", {"dest": v.pos, "close": ["hut_door"]}) != "", "off to the side and further: not at it")
	var w := battle(_hut(true, true))
	var x := fighter(w, 0, Vector2(18, 22.6))
	fighter(w, 1, Vector2(30, 4))
	go(w)
	ok(rules(w).check(w, x, "move", {"dest": x.pos, "close": ["hut_door"]}) != "", "1.1\": not at the door")

func test_the_screen_sees_doors_in_the_preview_and_shuts_them_by_the_command() -> void:
	var b := battle(_hut())
	var u := fighter(b, 0, Vector2(18, 23), {"move": 5})
	fighter(b, 1, Vector2(30, 4))
	go(b)
	b.round_no = 1
	b.state["deploy"] = {"step": "done"}
	var pre := TurfOrders.preview(b, {"unit": u.id, "action": "run", "dest": [18.0, 19.0, 0.0]})
	var words: Array = (pre.steps as Array).map(func(s): return str(s.word))
	ok(words.has("open the door (2\")"), "the preview says the door is opened, and what it costs: %s" % str(words))
	var offered: Array = (pre.doors as Array).map(func(d): return str(d.id))
	eq(offered, ["hut_door"], "and offers shutting it")
	var shut := TurfOrders.preview(b, {"unit": u.id, "action": "run", "dest": [18.0, 19.0, 0.0], "close": ["hut_door"]})
	near(float(shut.inches) - float(pre.inches), 2.0, "shutting it is 2\" more")
	ok((shut.steps as Array).any(func(s): return str(s.kind) == "shut"), "and shows where")
	var cmd := TurfOrders.command(b, {"unit": u.id, "action": "run", "dest": [18.0, 19.0, 0.0], "close": ["hut_door"]})
	eq(cmd.params.get("close", []), ["hut_door"], "the screen's command carries it to the rules")
	var v := TurfView.view(b)
	eq(v.doors, {"hut_door": false, "hut_upper": false}, "the view has every door's state")

func test_an_objective_against_a_wall_goes_on_the_ground_beside_it() -> void:
	var b := battle(_hut())
	go(b)
	# Just inside the south wall (y 21): no room on the ground or the floor there, only on
	# the roof; the spot goes out to the ground, not up onto the roof.
	var spot := TurfScenario.stand_spot(b, Vector2(18, 20.8))
	near(float(spot[1]), 0.0, "on the ground")
	ok(not (b.space as TTFlatSpace).by_wall(spot[0], 0.0), "clear of the wall")
	var roof := TurfScenario.stand_spot(b, Vector2(18, 18))
	near(float(roof[1]), 0.0, "in the middle of the hut: its ground floor")
