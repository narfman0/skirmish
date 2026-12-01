## Turf movement over levels (docs/turf_rules.md, section 5): stepping down, jumping down
## and across gaps with their tests, falls, Sure feet and Grip boots, hazards, climbing.
extends TurfTestKit

func _block(h: float, x: float = 18.0, w: float = 4.0) -> Dictionary:
	return {"traits": ["elevated", "blocks_sight"], "height": h, "shape": "rect", "at": [x, 18], "size": [w, 4]}

func test_jumping_down_three_inches_needs_a_2() -> void:
	var b := battle([_block(3)])
	var u := fighter(b, 0, Vector2(19, 18), {"z": 3.0})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	b.dice.force([2])
	act(b, u, "move", {"dest": Vector2(22.5, 18)})
	var j := last(b, "jump")
	eq(j.need, 2, "3\" down: (3) - 1")
	ok(j.made, "a 2 makes it")
	near(u.elev, 0.0, "on the ground")
	ok(u.is_up() and not u.pinned, "fine")
	used_exactly(b, 0, 1)

func test_a_failed_jump_is_a_fall() -> void:
	var b := battle([_block(4)])
	var u := fighter(b, 0, Vector2(19, 18), {"z": 4.0, "health": 2})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	# 4" down needs 3+; a 2 fails. The fall: Punch 2 v Body 3 needs 5: a 5 hurts.
	b.dice.force([2, 5])
	act(b, u, "move", {"dest": Vector2(22.5, 18)})
	ok(not last(b, "jump").made, "missed")
	var f := last(b, "fall")
	eq(f.punch, 2, "half of 4")
	near(u.elev, 0.0, "landed below")
	eq(u.health, 1, "hurt")
	ok(u.pinned, "Pinned")
	ok(u.activated, "a fall ends the activation")
	used_exactly(b, 0, 2)

func test_stepping_down_two_inches_is_plain_movement() -> void:
	var b := battle([_block(2)])
	var u := fighter(b, 0, Vector2(19, 18), {"z": 2.0})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	var plan := b.space.plan_move(u, Vector2(21.5, 18), 5.0, rules(b).move_opts(u))
	eq((plan.jumps as Array).size(), 0, "no jump")
	near(plan.inches, 4.5, "2.5\" across and 2\" down")
	act(b, u, "move", {"dest": Vector2(21.5, 18)})
	eq(b.dice.rolled, 0, "no test")

func test_sure_feet_and_grip_boots() -> void:
	var b := battle([_block(3)])
	var u := fighter(b, 0, Vector2(19, 18), {"z": 3.0, "skills": ["sure_feet"]})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	act(b, u, "move", {"dest": Vector2(22.5, 18)})
	eq(b.dice.rolled, 0, "Sure feet: 3\" is plain movement")
	var b2 := battle([_block(5)])
	var v := fighter(b2, 0, Vector2(19, 18), {"z": 5.0, "gear": ["grip_boots"]})
	fighter(b2, 1, Vector2(18, 4))
	go(b2)
	b2.dice.force([3])
	act(b2, v, "move", {"dest": Vector2(22.5, 18)})
	eq(last(b2, "jump").need, 3, "5\" needs 4+, Grip boots make it 3+")
	ok(last(b2, "jump").made, "made")

func test_nobody_jumps_down_more_than_six() -> void:
	var b := battle([_block(7)])
	var u := fighter(b, 0, Vector2(19, 18), {"z": 7.0})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	var plan := b.space.plan_move(u, Vector2(22.5, 18), 10.0, rules(b).move_opts(u))
	near(plan.end_z, 7.0, "stays up: no way down")

func test_jumping_a_gap() -> void:
	var b := battle([_block(3, 13.0, 6.0), _block(3, 21.0, 6.0)])
	var u := fighter(b, 0, Vector2(15, 18), {"z": 3.0})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	b.dice.force([3])
	act(b, u, "move", {"dest": Vector2(21, 18), "dest_z": 3.0})
	var j := last(b, "jump")
	eq(j.kind, "gap", "a gap")
	eq(j.need, 3, "2\" gap: (2) + 1")
	near(u.elev, 3.0, "across, on the far block")
	ok(u.pos.x > 20.0, "over the gap")
	used_exactly(b, 0, 1)

func test_ending_in_a_hazard() -> void:
	var pit := {"traits": ["hazard"], "height": 0.1, "shape": "circle", "at": [18, 24], "radius": 1.5}
	var b := battle([pit])
	var u := fighter(b, 0, Vector2(18, 28))
	fighter(b, 1, Vector2(18, 4))
	go(b)
	b.dice.force([3])
	act(b, u, "move", {"dest": Vector2(18, 24)})
	ok(not last(b, "hazard").is_empty(), "a hazard hit")
	ok(u.is_up(), "Punch 3 v Body 3: a 3 does not hurt")
	used_exactly(b, 0, 1)

func test_climbing_counts_its_height() -> void:
	var b := battle([_block(3)])
	var u := fighter(b, 0, Vector2(18, 13))
	fighter(b, 1, Vector2(18, 4))
	go(b)
	var plan := b.space.plan_move(u, Vector2(18, 18), 5.0, rules(b).move_opts(u))
	ok(float(plan.end_z) < 0.1, "5\" is not enough for 2.5\" + 3\" up")
	var p2 := b.space.plan_move(u, Vector2(18, 18), 10.0, rules(b).move_opts(u))
	near(p2.end_z, 3.0, "a Run gets up")
	ok((p2.steps as Array).size() >= 1 and p2.steps[0].kind == "climb", "by a climb")
	near(p2.steps[0].cost, 3.5, "the edge and 3\" up")
