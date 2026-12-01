## Turf scenarios and deployment (docs/turf_rules.md, section 12): crews by choice and by
## chance, late arrivals, the placement order, zones and Lurkers, crates, the held ground,
## caches, escapes and the mark.
extends TurfTestKit

func _roster(gang: String = "bruisers", seed_value: int = 3) -> Dictionary:
	return TurfGang.random(gang, 1000, TTDice.new(seed_value))

func test_crews_by_choice_take_the_boss_and_the_most_costly() -> void:
	var data := TurfData.base()
	var r := _roster()
	var crews := TurfScenario.crews(data.scenario("scrap"), [r, r], -1, {}, TTDice.new(1), data)
	eq((crews[0].crew as Array).size(), mini(7, r.fighters.size()), "up to 7")
	var boss := ""
	for e in r.fighters:
		if TurfGang.type_of(r, e).role == "boss":
			boss = e.uid
	ok((crews[0].crew as Array).has(boss), "the Boss comes")
	eq((crews[0].late as Array).size(), 0, "nobody late in a Scrap")
	var mine := TurfScenario.crews(data.scenario("scrap"), [r, r], -1, {0: [r.fighters[1].uid]}, TTDice.new(1), data)
	eq(mine[0].crew, [r.fighters[1].uid], "a chosen crew is taken as given")

func test_raid_defenders_by_chance_the_rest_late() -> void:
	var data := TurfData.base()
	var r := _roster()
	var d := TTDice.new(1)
	d.force([4])
	var crews := TurfScenario.crews(data.scenario("raid"), [r, r], 0, {}, d, data)
	eq((crews[1].crew as Array).size(), 4, "D3 + 2 with a 4: 2 + 2")
	eq((crews[1].crew as Array).size() + (crews[1].late as Array).size(), r.fighters.size(), "everyone else arrives late")
	eq((crews[0].late as Array).size(), 0, "the attacker has no late fighters")

func test_ambush_defenders_choose_three_then_three_at_random() -> void:
	var data := TurfData.base()
	var r := _roster("mob", 5)
	var crews := TurfScenario.crews(data.scenario("ambush"), [r, r], 0, {}, TTDice.new(2), data)
	eq((crews[1].crew as Array).size(), 6, "3 + 3")
	var best := TurfScenario.pick_best(r, r.fighters, 3, data)
	for uid in best:
		ok((crews[1].crew as Array).has(uid), "the chosen three are in")

func test_deployment_alternates_in_the_zones() -> void:
	var a := _roster("bruisers", 1)
	var c := _roster("swifts", 2)
	var b := TurfMatch.prepare([a, c], {"seed": 4, "scenario": "scrap"})
	var first := TurfDeploy.turn(b)
	ok(first == 0 or first == 1, "a roll-off decides who places first")
	var u: TurfFighter = TurfDeploy.waiting(b, first)[0]
	ok(TurfDeploy.check(b, u, Vector2(18, 18)).contains("zone"), "not outside the zone")
	var spot := Vector2(10, 33) if first == 0 else Vector2(10, 3)
	ok(not TurfDeploy.place(b, u, spot).has("error"), "placed in the zone")
	eq(TurfDeploy.turn(b), 1 - first, "then the other gang")
	var other: TurfFighter = TurfDeploy.waiting(b, 1 - first)[0]
	ok(TurfDeploy.place(b, u, spot).has("error"), "not twice in a row")
	TurfDeploy.place(b, other, Vector2(10, 33) if first == 1 else Vector2(10, 3))
	TurfMatch.deploy_all(b)
	ok(TurfDeploy.done(b), "everyone placed")
	for f in b.units:
		ok(f.deployed and TurfDeploy.in_zone(b, f.side, f.pos), "%s in its zone" % f.name)
	ok(not TurfCommand.apply(b, {"type": "begin"}).has("error"), "the battle begins")

func test_raid_the_defender_places_everyone_first() -> void:
	var b := TurfMatch.prepare([_roster("bruisers", 1), _roster("swifts", 2)], {"seed": 4, "scenario": "raid", "attacker": 0})
	var n := TurfDeploy.waiting(b, 1).size()
	for i in n:
		eq(TurfDeploy.turn(b), 1, "the defender, placement %d" % (i + 1))
		var cmd := TurfAI.deploy_command(b)
		ok(not TurfMatch.submit(b, cmd).has("error"), "placed")
	eq(TurfDeploy.turn(b), 0, "then the attacker")

func test_a_lurker_sets_up_last_away_from_enemies() -> void:
	var r := _roster("shades", 4)
	var lurker := {}
	for e in r.fighters:
		if e.type == "lurker":
			lurker = e
	if lurker.is_empty():
		lurker = {"uid": "lk", "type": "lurker", "name": "Lurker", "gear": [], "skills": [], "adv": {}, "harm": {}}
		r.fighters.append(lurker)
	var uids: Array = [lurker.uid]
	for e in r.fighters:
		if e.uid != lurker.uid:
			uids.append(e.uid)
	var b := TurfMatch.prepare([r, _roster("mob", 2)], {"seed": 4, "scenario": "scrap", "crews": {0: uids}})
	var lk: TurfFighter = null
	for u in b.units:
		if u.has_skill("lurker") and u.side == 0:
			lk = u
	while TurfDeploy.step(b) == "place" and TurfDeploy.turn(b) != 0:
		TurfMatch.submit(b, TurfAI.deploy_command(b))
	ok(not TurfDeploy.set_aside(b, lk).has("error"), "held back")
	while TurfDeploy.step(b) == "place":
		TurfMatch.submit(b, TurfAI.deploy_command(b))
	eq(TurfDeploy.step(b), "lurk", "the Lurkers' step")
	var e: TurfFighter = null
	for u in b.units:
		if u.side == 1:
			e = u
			break
	ok(TurfDeploy.check(b, lk, e.pos + Vector2(4, 0)).contains("10"), "not near an enemy")
	var cmd := TurfAI.deploy_command(b)
	var res := TurfMatch.submit(b, cmd)
	ok(not res.has("error"), "placed somewhere clear: %s %s" % [str(cmd), str(res)])
	while TurfDeploy.step(b) == "lurk":
		TurfMatch.submit(b, TurfAI.deploy_command(b))
	ok(lk.deployed, "on the table")
	for o in b.units:
		if o.side == 1:
			ok(b.space.distance(lk, o) >= 10.0, "10\" or more from %s" % o.name)

## A Lurker sets up only where a fighter could walk to from the ground, by stairs, ramps,
## ladders and doors with no jump (section 12): not on a container marked cover only, nor on
## a shed with no way up, though both are 10" from every enemy; on a deck with a ladder and
## on the ground, yes. The computer, who likes height, picks such a place too.
func test_a_lurker_sets_up_only_where_a_fighter_could_walk_to() -> void:
	var layout := {"id": "lurk_test", "size": [36, 36], "pieces": [
		{"id": "shed", "kind": "block", "traits": ["elevated", "blocks_sight"], "height": 5.0,
			"shape": "rect", "at": [18, 19], "size": [24, 8]},
		{"id": "box", "kind": "container", "traits": ["elevated", "blocks_sight"], "height": 2.5,
			"shape": "rect", "at": [5, 27], "size": [5, 2.5], "cover_only": true},
		{"id": "deck", "kind": "deck", "traits": ["elevated"], "height": 3.0, "base": 2.75,
			"shape": "rect", "at": [31, 27], "size": [4, 2]},
		{"id": "deck_ladder", "kind": "ladder", "traits": ["ladder"], "height": 3.0,
			"shape": "rect", "at": [31, 28.3], "size": [1, 0.6]},
	]}
	var r := _roster("shades", 4)
	var lurker := {}
	for e in r.fighters:
		if e.type == "lurker":
			lurker = e
	if lurker.is_empty():
		lurker = {"uid": "lk", "type": "lurker", "name": "Lurker", "gear": [], "skills": [], "adv": {}, "harm": {}}
		r.fighters.append(lurker)
	var uids: Array = [lurker.uid]
	for e in r.fighters:
		if e.uid != lurker.uid:
			uids.append(e.uid)
	var b := TurfMatch.prepare([r, _roster("mob", 2)], {"seed": 4, "scenario": "scrap", "crews": {0: uids}, "table": layout})
	var lk: TurfFighter = null
	for u in b.units:
		if u.has_skill("lurker") and u.side == 0:
			lk = u
	while TurfDeploy.step(b) == "place" and TurfDeploy.turn(b) != 0:
		TurfMatch.submit(b, TurfAI.deploy_command(b))
	ok(not TurfDeploy.set_aside(b, lk).has("error"), "held back")
	while TurfDeploy.step(b) == "place":
		TurfMatch.submit(b, TurfAI.deploy_command(b))
	eq(TurfDeploy.step(b), "lurk", "the Lurkers' step")
	for o in b.units:
		if o.side == 1 and o.on_table():
			ok(o.pos.y < 7.0, "%s set up in the north zone" % o.name)
	ok(TurfDeploy.check(b, lk, Vector2(18, 19), 5.0).contains("walk to from the ground"), "not on the shed: no way up")
	ok(TurfDeploy.check(b, lk, Vector2(5, 27), 2.5).contains("walk to from the ground"), "not on the container: cover only")
	eq(TurfDeploy.check(b, lk, Vector2(31, 27), 3.0), "", "on the deck, up its ladder")
	eq(TurfDeploy.check(b, lk, Vector2(18, 25), 0.0), "", "on the ground")
	var cmd := TurfAI.deploy_command(b)
	var at := Vector2(float(cmd.at[0]), float(cmd.at[1]))
	var on_shed := absf(at.x - 18.0) < 12.0 and absf(at.y - 19.0) < 4.0 and float(cmd.z) > 4.0
	ok(not on_shed, "the computer does not set the Lurker on the shed: %s" % str(cmd))
	ok(not TurfMatch.submit(b, cmd).has("error"), "the computer's spot is allowed")
	var placed := TurfRules.fighter_by_id(b, int(cmd.unit))
	ok(placed.deployed, "%s is placed" % placed.name)
	ok(b.space.from_ground(placed, placed.pos, placed.elev, rules(b).move_opts(placed, {"no_jumps": true})), "and a fighter could walk there (%s, %.1f up)" % [str(placed.pos), placed.elev])

func test_grab_crates_placed_picked_carried_banked_dropped() -> void:
	var b := battle([], 2, "grab")
	b.dice.force([1, 1, 3, 4, 3])
	TurfScenario.setup(b, rules(b))
	var a := fighter(b, 0, Vector2(18, 18))
	var e := fighter(b, 1, Vector2(18, 4))
	var objs: Array = TurfScenario.objectives(b)
	eq(objs.size(), 3, "D3 + 2 with a 1: 3 crates")
	near(objs[0].at.y, 18.0, "the first at the centre")
	near(objs[1].at.y, 24.0, "a 1 points at side 0's edge, 3 + 3\" out")
	near(objs[2].at.y, 12.0, "a 4 points the other way, 3 + 3\" out")
	used_exactly(b, 0, 5)
	go(b)
	act(b, a, "work")
	eq(a.carrying, "crate1", "picked up")
	act(b, a, "move", {"dest": Vector2(18, 23)})
	near(objs[0].at.y, 23.0, "the crate goes along")
	act(b, e, "end")
	a.pos = Vector2(18, 32)
	b.round_no = 2
	a.activated = false
	e.activated = false
	b.active_side = 0
	ok(rules(b).check(b, a, "run", {"dest": Vector2(18, 20)}).contains("carrying"), "a carrier can't Run")
	act(b, a, "work")
	eq(objs[0].banked, 0, "banked in the gang's zone")
	eq(TurfScenario.score(b, rules(b)), [1, 0], "one crate to side 0")
	e.pos = Vector2(18, 25)
	act(b, a, "end")
	act(b, e, "work")
	eq(e.carrying, "crate2", "side 1 picks one up")
	rules(b).go_down(b, e, a)
	eq(e.carrying, "", "dropped when Down")
	eq(objs[1].carrier, 0, "on the ground again")

func test_a_crate_that_falls_on_a_container_goes_to_the_ground_beside_it() -> void:
	# A container across the spot a 1 and a 4" throw give (18, 22): nobody can climb it, so
	# the crate is set on the ground at the nearest spot a fighter could stand, 2" off.
	var box := {"traits": ["elevated", "blocks_sight"], "height": 2.5, "shape": "rect", "at": [18, 22], "size": [5, 2.5]}
	var crates := {"traits": ["elevated", "blocks_sight"], "height": 1.2, "shape": "rect", "at": [18, 18], "size": [2, 2]}
	var b := battle([box, crates], 2, "grab")
	# D3 + 2 with a 1: 3 crates; the second 1 and 1 (toward side 0, 4" out); the third 4 and
	# 2 (the other way, 5" out: open ground).
	b.dice.force([1, 1, 1, 4, 2])
	TurfScenario.setup(b, rules(b))
	var objs: Array = TurfScenario.objectives(b)
	used_exactly(b, 0, 5)
	eq(objs.size(), 3, "3 crates")
	near(float(objs[0].z), 0.0, "the first, on the crates at the centre, set on the ground")
	ok(TTTerrain.distance_to_poly(objs[0].at, TTTerrain.shape_polygon(crates)) >= 0.5 - 1e-3, "beside the crates (%s)" % str(objs[0].at))
	ok((objs[0].at as Vector2).distance_to(Vector2(18, 18)) <= 2.01, "near the centre")
	near(float(objs[1].z), 0.0, "the second, on the container, set on the ground")
	ok(TTTerrain.distance_to_poly(objs[1].at, TTTerrain.shape_polygon(box)) >= 0.5 - 1e-3, "beside the container (%s)" % str(objs[1].at))
	near((objs[1].at as Vector2).distance_to(Vector2(18, 22)), 2.0, "2\" from where it fell, the first ring clear of it")
	near(float(objs[2].z), 0.0, "the third on open ground")
	near((objs[2].at as Vector2).y, 13.0, "where it fell")

func test_hold_the_ground_scores_from_round_two() -> void:
	var b := battle([], 2, "hold")
	TurfScenario.setup(b, rules(b))
	fighter(b, 0, Vector2(18, 20))
	fighter(b, 0, Vector2(20, 18))
	fighter(b, 1, Vector2(16, 18))
	fighter(b, 1, Vector2(18, 30))
	go(b)
	TurfScenario.end_step(b, rules(b))
	eq(b.state.score, [0, 0], "nothing in round 1")
	b.round_no = 2
	TurfScenario.end_step(b, rules(b))
	eq(b.state.score, [1, 0], "two of side 0 within 3\" against one")

func test_raid_two_works_wreck_a_cache_and_two_caches_win() -> void:
	var b := battle([], 2, "raid")
	TurfScenario.setup(b, rules(b))
	var objs: Array = TurfScenario.objectives(b)
	near(objs[0].at.y, 9.0, "9\" from the defender's edge")
	var a := fighter(b, 0, objs[0].at)
	var a2 := fighter(b, 0, objs[1].at)
	var d := fighter(b, 1, Vector2(18, 2))
	go(b)
	act(b, a, "work")
	eq(objs[0].work, 1, "one wreck point")
	ok(not objs[0].wrecked, "not yet")
	act(b, a, "work")
	ok(objs[0].wrecked, "two: wrecked")
	act(b, d, "end")
	act(b, a2, "work")
	act(b, a2, "work")
	ok(b.over, "both wrecked: over at once")
	eq(b.rules.winner(b), 0, "the attacker wins")
	ok(rules(b).check(b, d, "end", {}) != "" or b.over, "nothing more to do")

func test_night_run_escape_off_the_defenders_edge() -> void:
	var b := battle([], 2, "night_run")
	TurfScenario.setup(b, rules(b))
	var a := fighter(b, 0, Vector2(10, 4))
	var a2 := fighter(b, 0, Vector2(20, 4))
	var d := fighter(b, 1, Vector2(30, 30))
	go(b)
	act(b, a, "move", {"dest": Vector2(10, 1)})
	eq(a.state, "escaped", "within 1\" of the defender's edge: escaped")
	ok(a.removed, "off the table")
	act(b, d, "end")
	act(b, a2, "move", {"dest": Vector2(20, 1)})
	ok(b.over, "two escaped: over")
	eq(b.rules.winner(b), 0, "the attacker wins")

func test_ambush_the_mark_out_wins() -> void:
	var b := battle([], 2, "ambush")
	var a := fighter(b, 0, Vector2(18, 30))
	var boss := fighter(b, 1, Vector2(18, 18), {"role": "boss"})
	fighter(b, 1, Vector2(20, 18))
	TurfScenario.setup(b, rules(b))
	eq(b.state.mark, boss.id, "the defender's Boss is the mark")
	go(b)
	rules(b).go_out(b, boss, a)
	ok(b.over, "the mark is Out: over")
	eq(b.rules.winner(b), 0, "the attacker wins")

func test_late_fighters_roll_to_arrive() -> void:
	var b := battle([], 2, "raid")
	TurfScenario.setup(b, rules(b))
	fighter(b, 0, Vector2(18, 30))
	var l1 := fighter(b, 1, Vector2(18, 3))
	var l2 := fighter(b, 1, Vector2(20, 3))
	fighter(b, 1, Vector2(30, 10))
	for l in [l1, l2]:
		l.deployed = false
		l.late = true
	go(b)
	b.dice.force([4, 3])
	TurfScenario.end_step(b, rules(b))
	ok(l1.arriving and not l1.late, "a 4 arrives")
	ok(l2.late and not l2.arriving, "a 3 waits")
	b.state["late_bonus"] = {"1": 1}
	b.dice.force([3])
	TurfScenario.end_step(b, rules(b))
	ok(l2.arriving, "Tunnels: a 3 arrives")
	used_exactly(b, 0, 3)
