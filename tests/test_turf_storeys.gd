## Tall structures (docs/turf_rules.md, section 5): a five-storey building climbed storey by
## storey by its inside ladder, ladders that reach only as high as they are, a climb made
## whole or not at all, and long falls that do more damage.
extends TurfTestKit

## A building 6" square at (18, 18) with floors every 3" and a roof at 15", a ladder inside.
func _tower(ladder_h: float = 15.0) -> Array:
	return [
		{"id": "tower", "traits": ["elevated", "blocks_sight", "cover"], "height": 15.0, "floors": [3, 6, 9, 12],
			"shape": "rect", "at": [18, 18], "size": [6, 6]},
		{"id": "shaft", "traits": ["ladder"], "height": ladder_h, "shape": "rect", "at": [16, 16], "size": [1, 1]},
	]

func test_a_five_storey_building_has_every_storey_and_its_roof() -> void:
	var b := battle(_tower())
	var lv: Array = b.space.levels_at(Vector2(19, 19))
	eq(lv.size(), 6, "ground, four floors and the roof")
	near(float(lv[-1]), 15.0, "the roof at 15\"")

func test_climbing_a_storey_at_a_time() -> void:
	var b := battle(_tower())
	var u := fighter(b, 0, Vector2(16, 16), {"move": 5})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	# One Move of 5": up the ladder one storey (3") and no further.
	var plan := b.space.plan_move(u, Vector2(16, 16), 5.0, rules(b).move_opts(u, {"dest_z": 15.0}, "dest"))
	near(plan.end_z, 3.0, "a Move climbs one storey")
	var run := b.space.plan_move(u, Vector2(16, 16), 10.0, rules(b).move_opts(u, {"dest_z": 15.0}, "dest"))
	near(run.end_z, 6.0, "a Run of 10\" climbs two (each storey costs its 3\" and the step on)")
	var all := b.space.plan_move(u, Vector2(16, 16), INF, rules(b).move_opts(u, {"dest_z": 15.0}, "dest"))
	near(all.end_z, 15.0, "the roof can be reached")
	var climbs := 0
	for s in all.steps:
		if str(s.kind) == "climb":
			climbs += 1
			near(float(s.height), 3.0, "each climb is one storey")
	eq(climbs, 5, "five climbs to the roof")
	eq((all.jumps as Array).size(), 0, "no jump on the way")

func test_a_ladder_reaches_only_its_own_height() -> void:
	var b := battle(_tower(6.0))
	var u := fighter(b, 0, Vector2(16, 16))
	fighter(b, 1, Vector2(18, 4))
	go(b)
	var plan := b.space.plan_move(u, Vector2(16, 16), INF, rules(b).move_opts(u, {"dest_z": 6.0}, "dest"))
	near(plan.end_z, 6.0, "a 6\" ladder gets to the second floor")
	var higher := b.space.plan_move(u, Vector2(16, 16), INF, rules(b).move_opts(u, {"dest_z": 9.0}, "dest"))
	ok(float(higher.end_z) < 6.5, "and no higher")
	var outside := battle([_tower()[0], {"id": "short", "traits": ["ladder"], "height": 3.0, "shape": "rect", "at": [14.5, 18], "size": [1, 1]},
		{"id": "first_door", "traits": ["opening"], "wall": "tower", "base": 3.0, "shape": "rect", "at": [15, 18], "size": [2, 0.25], "rotation": 90}])
	var v := fighter(outside, 0, Vector2(13.5, 18))
	fighter(outside, 1, Vector2(18, 4))
	go(outside)
	var up := outside.space.plan_move(v, Vector2(15.5, 18), INF, rules(outside).move_opts(v, {"dest_z": 6.0}, "dest"))
	ok(float(up.end_z) < 3.5, "a 3\" ladder outside does not reach the 6\" floor")
	var first := outside.space.plan_move(v, Vector2(15.5, 18), INF, rules(outside).move_opts(v, {"dest_z": 3.0}, "dest"))
	near(first.end_z, 3.0, "but it reaches the first floor")

func test_a_climb_is_made_whole_or_not_at_all() -> void:
	var b := battle(_tower())
	var u := fighter(b, 0, Vector2(16, 16), {"z": 3.0, "move": 4})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	# 2" is not enough for a 3" climb: the fighter stays on its floor.
	var plan := b.space.plan_move(u, Vector2(16, 16), 2.0, rules(b).move_opts(u, {"dest_z": 6.0}, "dest"))
	near(plan.end_z, 3.0, "no half-climbed ladder")

func test_long_falls_do_more_damage() -> void:
	eq(TurfRules.fall_damage(2.0), 1, "2\": Damage 1")
	eq(TurfRules.fall_damage(6.0), 1, "6\": Damage 1")
	eq(TurfRules.fall_damage(9.0), 2, "9\": Damage 2")
	eq(TurfRules.fall_damage(12.0), 2, "12\": Damage 2")
	eq(TurfRules.fall_damage(15.0), 3, "15\": Damage 3")

func test_a_failed_gap_jump_between_high_roofs() -> void:
	var roof_a := {"traits": ["elevated", "blocks_sight"], "height": 9.0, "climb": false, "shape": "rect", "at": [13, 18], "size": [6, 4]}
	var roof_b := {"traits": ["elevated", "blocks_sight"], "height": 9.0, "climb": false, "shape": "rect", "at": [21, 18], "size": [6, 4]}
	var b := battle([roof_a, roof_b])
	var u := fighter(b, 0, Vector2(15, 18), {"z": 9.0, "health": 2})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	# A 2" gap needs 3+: a 2 misses. The fall is 9": Punch 5 v Body 3 needs 2+, a 4 hurts,
	# Damage 2 takes both Health; the trauma die (one, nothing left over) is a 4: Down.
	b.dice.force([2, 4, 4])
	act(b, u, "move", {"dest": Vector2(21, 18), "dest_z": 9.0})
	ok(not last(b, "jump").made, "missed")
	var f := last(b, "fall")
	near(f.height, 9.0, "fell 9\"")
	eq(f.punch, 5, "Punch: half of 9, rounded up")
	eq(f.damage, 2, "Damage 2 for more than 6\"")
	near(u.elev, 0.0, "on the ground")
	eq(u.health, 0, "both Health gone")
	eq(u.state, "down", "Down")
	used_exactly(b, 0, 3)

func test_a_shove_off_a_five_storey_roof() -> void:
	var roof := {"traits": ["elevated", "blocks_sight"], "height": 15.0, "climb": false, "shape": "rect", "at": [18, 18], "size": [6, 6]}
	var b := battle([roof])
	var t := fighter(b, 1, Vector2(20.75, 18), {"z": 15.0, "health": 1})
	fighter(b, 0, Vector2(18, 4))
	go(b)
	# Straight off the roof: 15" down, Punch 8 v Body 3 hurts on 2+ (a 3 does), Damage 3:
	# one Health, two left over, three trauma dice, the worst counts (a 6: Out).
	b.dice.force([3, 2, 6, 1])
	var a := fighter(b, 0, Vector2(19.5, 18), {"z": 15.0})
	rules(b).shove(b, a, t)
	var f := last(b, "fall")
	near(f.height, 15.0, "fell 15\"")
	eq(f.punch, 8, "Punch 8")
	eq(f.damage, 3, "Damage 3 for more than 12\"")
	eq(t.state, "out", "the worst of three trauma dice: Out")
	used_exactly(b, 0, 4)

func test_a_ladder_is_climbed_down_not_jumped() -> void:
	var b := battle(_tower())
	var u := fighter(b, 0, Vector2(16, 16), {"z": 9.0, "move": 5})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	var from := b.dice.rolled
	# Down the shaft from the third floor: each storey costs its 3", no jump test.
	act(b, u, "run", {"dest": Vector2(16, 16), "dest_z": 0.0})
	near(u.elev, 3.0, "a Run of 10\" climbs down two storeys")
	eq(count(b, "jump"), 0, "no jump")
	eq(b.dice.rolled - from, 0, "no dice")
	var plan := b.space.plan_move(u, Vector2(16, 16), INF, rules(b).move_opts(u, {"no_jumps": true, "dest_z": 0.0}, "dest"))
	near(plan.end_z, 0.0, "a fighter who will not jump still gets down by the ladder")
	var kinds: Array = []
	for s in plan.steps:
		kinds.append(str(s.kind))
	ok(kinds.has("climb_down"), "climbed down")
