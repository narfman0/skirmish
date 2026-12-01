## Turf movement over levels (docs/turf_rules.md, section 5): stepping down, jumping down
## and across gaps with their tests, falls, Sure feet and Grip boots, hazards, and the way
## up: stairs, ramps and ladders only, never a face.
extends TurfTestKit

func _block(h: float, x: float = 18.0, w: float = 4.0) -> Dictionary:
	return {"traits": ["elevated", "blocks_sight"], "height": h, "shape": "rect", "at": [x, 18], "size": [w, 4]}

## A ladder against the south face (y = 16) of a block at (x, 18), as tall as it is.
func _ladder(h: float, x: float = 18.0) -> Dictionary:
	return {"traits": ["ladder"], "height": h, "shape": "rect", "at": [x, 15.75], "size": [1, 0.5]}

func _kinds(plan: Dictionary) -> Array:
	var out: Array = []
	for st in plan.steps:
		out.append(str(st.kind))
	return out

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

func test_climbing_a_ladder_counts_its_height() -> void:
	var b := battle([_block(3), _ladder(3)])
	var u := fighter(b, 0, Vector2(18, 13))
	fighter(b, 1, Vector2(18, 4))
	go(b)
	var plan := b.space.plan_move(u, Vector2(18, 18), 5.0, rules(b).move_opts(u, {"dest_z": 3.0}, "dest"))
	ok(float(plan.end_z) < 0.1, "5\" is not enough for 2.5\" across and 3\" up the ladder")
	var p2 := b.space.plan_move(u, Vector2(18, 18), 10.0, rules(b).move_opts(u, {"dest_z": 3.0}, "dest"))
	near(p2.end_z, 3.0, "a Run gets up")
	ok(_kinds(p2).has("climb"), "by a climb")
	for st in p2.steps:
		if str(st.kind) == "climb":
			near(st.cost, 3.5, "the edge and 3\" up", 0.15)
			ok(absf((st.at as Vector2).x - 18.0) <= 1.0, "up the ladder, not the face beside it (x %.2f)" % (st.at as Vector2).x)
	# Coming at it slantwise, the straight line would cross the face to one side of the ladder:
	# the climb is still made on the ladder, up and down.
	b.space.place(u, Vector2(14.5, 13), 0.0)
	var slant := b.space.plan_move(u, Vector2(19.5, 19.5), INF, rules(b).move_opts(u, {"dest_z": 3.0}, "dest"))
	near(slant.end_z, 3.0, "up slantwise")
	b.space.place(u, Vector2(19.5, 19.5), 3.0)
	var back := b.space.plan_move(u, Vector2(14.5, 13), INF, rules(b).move_opts(u, {"dest_z": 0.0, "no_jumps": true}, "dest"))
	near(back.end_z, 0.0, "down slantwise")
	for st in slant.steps + back.steps:
		if str(st.kind) == "climb" or str(st.kind) == "climb_down":
			ok(absf((st.at as Vector2).x - 18.0) <= 1.0 and absf((st.to as Vector2).x - 18.0) <= 1.0, "%s on the ladder (x %.2f to %.2f)" % [st.kind, (st.at as Vector2).x, (st.to as Vector2).x])

func test_no_face_is_climbed() -> void:
	# A container, a deck on legs, a 3" block (even one the layout marks climbable) and a
	# stack of crates: with no ladder or stairs, nobody gets on top from the ground.
	var tops := [
		[{"traits": ["elevated", "blocks_sight"], "height": 2.5, "shape": "rect", "at": [8, 18], "size": [5, 2.5]}, Vector2(8, 15), true],
		[{"traits": ["elevated"], "height": 3.0, "base": 2.75, "shape": "rect", "at": [18, 18], "size": [4, 2]}, Vector2(18, 14), false],
		[{"traits": ["elevated", "blocks_sight"], "height": 3.0, "climb": true, "shape": "rect", "at": [28, 18], "size": [4, 4]}, Vector2(28, 14), true],
		[{"traits": ["elevated", "blocks_sight"], "height": 1.2, "shape": "rect", "at": [18, 26], "size": [2, 2]}, Vector2(18, 29.5), true],
	]
	var pieces: Array = []
	for t in tops:
		pieces.append(t[0])
	var b := battle(pieces)
	var us: Array = []
	for t in tops:
		us.append(fighter(b, 0, t[1]))
	fighter(b, 1, Vector2(4, 4))
	go(b)
	for i in tops.size():
		var pc: Dictionary = tops[i][0]
		var at := Vector2(float(pc.at[0]), float(pc.at[1]))
		var top := float(pc.height)
		var plan := b.space.plan_move(us[i], at, INF, rules(b).move_opts(us[i], {"dest_z": top}, "dest"))
		ok(float(plan.end_z) < 0.1, "%.1f\" top %d: not reached from the ground (got %.2f)" % [top, i, float(plan.end_z)])
		ok(not _kinds(plan).has("climb"), "%.1f\" top %d: no climb" % [top, i])
		var spots: Array = b.space.reach(us[i], 30.0, rules(b).move_opts(us[i])).spots
		var high := 0.0
		for sp in spots:
			high = maxf(high, float(sp[2]))
		ok(high < 0.1, "%.1f\" top %d: the reach shading stays on the ground (%.2f)" % [top, i, high])
		# The engine's own default still climbs a face (another ruleset's tables are unchanged).
		if tops[i][2]:
			var face := b.space.plan_move(us[i], at, INF, {"dest_z": top})
			near(face.end_z, top, "%.1f\" top %d: climbed by its face when faces are allowed" % [top, i])

func test_stairs_and_a_ladder_both_ways() -> void:
	# A 3" block: stairs up its north face, a ladder on its south face.
	var stairs := {"traits": [], "height": 3.0, "slope": [3, 0], "shape": "rect", "at": [18, 22], "size": [4, 2], "rotation": 90}
	var b := battle([_block(3), _ladder(3), stairs])
	var u := fighter(b, 0, Vector2(18, 26))
	fighter(b, 1, Vector2(4, 4))
	go(b)
	var o := func(z: float, extra: Dictionary = {}) -> Dictionary:
		var p := {"dest_z": z}
		p.merge(extra)
		return rules(b).move_opts(u, p, "dest")
	var up := b.space.plan_move(u, Vector2(18, 18), INF, o.call(3.0))
	near(up.end_z, 3.0, "up the stairs")
	ok(not _kinds(up).has("climb") and (up.jumps as Array).is_empty(), "walked: %s" % str(_kinds(up)))
	var from := b.dice.rolled
	act(b, u, "move", {"dest": Vector2(18, 22), "dest_z": 3.0})
	near(u.elev, 1.5, "a Move half way up the stairs")
	act(b, u, "move", {"dest": Vector2(18, 18), "dest_z": 3.0})
	near(u.elev, 3.0, "and a second to the top")
	eq(b.dice.rolled - from, 0, "no dice on the stairs")
	var down := b.space.plan_move(u, Vector2(18, 13), INF, o.call(0.0, {"no_jumps": true}))
	near(down.end_z, 0.0, "down the ladder")
	ok(_kinds(down).has("climb_down"), "climbed down: %s" % str(_kinds(down)))
	b.space.place(u, Vector2(18, 13), 0.0)
	var back := b.space.plan_move(u, Vector2(18, 18), INF, o.call(3.0))
	near(back.end_z, 3.0, "up the ladder")
	ok(_kinds(back).has("climb"), "climbed: %s" % str(_kinds(back)))
	b.space.place(u, Vector2(18, 18), 3.0)
	var off := b.space.plan_move(u, Vector2(18, 26), INF, o.call(0.0, {"no_jumps": true}))
	near(off.end_z, 0.0, "down the stairs")
	ok(not _kinds(off).has("climb_down") and (off.jumps as Array).is_empty(), "walked down: %s" % str(_kinds(off)))

func test_up_a_ladder_then_a_failed_jump_down() -> void:
	# A container with a ladder: up it, then off the far side. 2.5" down needs 2+; a 1 fails
	# and the fighter falls 2.5": Punch 2 v Body 3 needs 5, a 4 does not hurt; Pinned.
	var box := {"traits": ["elevated", "blocks_sight"], "height": 2.5, "shape": "rect", "at": [18, 17.25], "size": [5, 2.5]}
	var b := battle([box, _ladder(2.5)])
	var u := fighter(b, 0, Vector2(18, 15))
	fighter(b, 1, Vector2(4, 4))
	go(b)
	act(b, u, "move", {"dest": Vector2(18, 17), "dest_z": 2.5})
	near(u.elev, 2.5, "up the ladder")
	var from := b.dice.rolled
	b.dice.force([1, 4])
	act(b, u, "move", {"dest": Vector2(18, 20.5), "dest_z": 0.0})
	var j := last(b, "jump")
	eq(j.need, 2, "2.5\" down: (3) - 1")
	ok(not j.made, "a 1 misses")
	near(last(b, "fall").height, 2.5, "fell 2.5\"")
	near(u.elev, 0.0, "on the ground")
	ok(u.is_up() and u.pinned, "unhurt, Pinned")
	used_exactly(b, from, 2)

func test_up_a_ladder_then_a_failed_leap() -> void:
	# Two 3" blocks 2" apart, a ladder up the first only: the second is reached by a leap
	# (2" needs 3+). A 2 misses: the fall is 3", Punch 2 v Body 3 needs 5, a 5 hurts.
	var b := battle([_block(3, 13.0, 6.0), _block(3, 21.0, 6.0), _ladder(3, 13.0)])
	var u := fighter(b, 0, Vector2(13, 15), {"move": 6, "health": 2})
	fighter(b, 1, Vector2(4, 4))
	go(b)
	act(b, u, "move", {"dest": Vector2(15, 17.5), "dest_z": 3.0})
	near(u.elev, 3.0, "up the ladder")
	# From where it got to, straight across from an inch back of the edge, so the gap is 2".
	b.space.place(u, Vector2(15, 17.5), 3.0)
	var from := b.dice.rolled
	b.dice.force([2, 5])
	act(b, u, "move", {"dest": Vector2(20, 17.5), "dest_z": 3.0})
	var j := last(b, "jump")
	eq(j.kind, "gap", "a leap")
	eq(j.need, 3, "2\" gap: (2) + 1")
	ok(not j.made, "a 2 misses")
	near(u.elev, 0.0, "fell into the gap")
	eq(u.health, 1, "hurt")
	ok(u.pinned, "Pinned")
	used_exactly(b, from, 2)
