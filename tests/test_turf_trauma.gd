## Turf damage, trauma and nerve (docs/turf_rules.md, sections 8 and 9): Health, trauma dice
## and the worst one, Battered twice, Down fighters, Hard to kill, Stubborn, bleeding,
## cracking, Nerve modifiers, Hold tests, quitting and withdrawing. Every die is forced.
extends TurfTestKit

func _one(opts: Dictionary = {}) -> Array:
	var b := battle()
	var t := fighter(b, 1, Vector2(18, 18), opts)
	fighter(b, 0, Vector2(18, 32))
	go(b)
	return [b, t]

func test_damage_comes_off_health_first() -> void:
	var p := _one({"health": 3})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[1]
	eq(rules(b).damage(b, t, 2, null), "", "no trauma")
	eq(t.health, 1, "3 - 2")
	eq(b.dice.rolled, 0, "no dice")

func test_one_die_plus_one_for_each_point_left_over() -> void:
	var p := _one({"health": 2})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[1]
	b.dice.force([1, 2, 6])
	eq(rules(b).damage(b, t, 4, null), "out", "the worst of three dice: 6")
	eq(last(b, "trauma").rolls, [1, 2, 6], "2 Health, 4 Damage: 1 + 2 dice")
	used_exactly(b, 0, 3)

func test_at_zero_health_a_die_for_each_point() -> void:
	var p := _one({"health": 1})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[1]
	t.health = 0
	b.dice.force([1, 2])
	eq(rules(b).damage(b, t, 2, null), "battered", "1 and 2: Battered")
	used_exactly(b, 0, 2)

func test_battered_twice_is_down() -> void:
	var p := _one()
	var b: TTBattle = p[0]
	var t: TurfFighter = p[1]
	b.dice.force([2])
	rules(b).damage(b, t, 1, null)
	ok(t.battered and t.is_up(), "Battered, still Up")
	b.dice.force([1])
	eq(rules(b).damage(b, t, 1, null), "down", "Battered again: Down")
	ok(t.is_down(), "Down")
	used_exactly(b, 0, 2)

func test_a_down_fighter_adds_two() -> void:
	var p := _one()
	var b: TTBattle = p[0]
	var t: TurfFighter = p[1]
	t.state = "down"
	t.health = 0
	b.dice.force([3])
	eq(rules(b).damage(b, t, 1, null), "down", "3 + 2 = 5: stays Down")
	b.dice.force([4])
	eq(rules(b).damage(b, t, 1, null), "out", "4 + 2 = 6: Out")
	var p2 := _one()
	var b2: TTBattle = p2[0]
	var t2: TurfFighter = p2[1]
	t2.state = "down"
	t2.health = 0
	b2.dice.force([1])
	eq(rules(b2).damage(b2, t2, 1, null), "down", "a Battered result keeps a Down fighter Down")
	used_exactly(b2, 0, 1)

func test_hard_to_kill_and_stubborn() -> void:
	var p := _one({"skills": ["hard_to_kill"]})
	var b: TTBattle = p[0]
	b.dice.force([6])
	eq(rules(b).damage(b, p[1], 1, null), "down", "6 - 1 = 5: Down, not Out")
	var q := _one({"skills": ["stubborn"]})
	var b2: TTBattle = q[0]
	var t: TurfFighter = q[1]
	b2.dice.force([4, 5])
	eq(rules(b2).damage(b2, t, 1, null), "battered", "Down, then a 5: Battered instead")
	ok(t.is_up(), "still Up")
	used_exactly(b2, 0, 2)
	b2.dice.force([4])
	eq(rules(b2).damage(b2, t, 1, null), "down", "already Battered: no Stubborn roll, Down")
	used_exactly(b2, 0, 3, "stubborn twice")

func test_a_fall_has_no_armour_roll() -> void:
	var p := _one({"gear": ["plate_vest"]})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[1]
	b.dice.force([6, 3])
	var res := rules(b).wound(b, t, {"punch": 2, "pierce": 0, "damage": 1, "traits": {}}, null, 0, false, {"no_armour": true})
	ok(not res.has("armour_roll"), "no armour roll")
	ok(t.is_down(), "hurt, trauma 3: Down")
	used_exactly(b, 0, 2)

func test_bleeding_at_the_end_step() -> void:
	var b := battle()
	var alone := fighter(b, 0, Vector2(10, 10))
	var helped := fighter(b, 0, Vector2(20, 10))
	var friend := fighter(b, 0, Vector2(21, 10))
	fighter(b, 0, Vector2(30, 34))
	fighter(b, 0, Vector2(34, 34))
	fighter(b, 1, Vector2(18, 30))
	alone.state = "down"
	helped.state = "down"
	go(b)
	b.dice.force([1])
	rules(b).round_ended(b)
	eq(alone.state, "out", "a 1: Out")
	ok(helped.is_down(), "a friend in contact: no roll")
	eq(count(b, "bleed"), 1, "one bleed roll")
	ok(friend.is_up(), "the friend is fine")

func test_friends_within_3_crack() -> void:
	var b := battle()
	var t := fighter(b, 0, Vector2(18, 18))
	var near_f := fighter(b, 0, Vector2(21, 18), {"nerve": 4})
	var edge_f := fighter(b, 0, Vector2(18, 21.5), {"nerve": 4})
	var far_f := fighter(b, 0, Vector2(23, 18), {"nerve": 4})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	b.dice.force([3, 3, 3])
	rules(b).damage(b, t, 1, null)
	ok(t.is_down(), "Down on a 3")
	ok(near_f.rattled, "2\" away: tested, failed on a 3")
	ok(edge_f.rattled, "2.5\" away: tested too")
	ok(not far_f.rattled, "4\" away: no test")
	used_exactly(b, 0, 3)

func test_the_boss_going_down_shakes_friends_within_6() -> void:
	var b := battle()
	var boss := fighter(b, 0, Vector2(18, 18), {"role": "boss"})
	var f := fighter(b, 0, Vector2(23, 18), {"nerve": 4})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	b.dice.force([4, 3])
	rules(b).damage(b, boss, 1, null)
	ok(f.rattled, "4\" from the Boss: tested (no Boss bonus now), failed on a 3")
	used_exactly(b, 0, 2)

func test_nerve_modifiers() -> void:
	var b := battle()
	var boss := fighter(b, 0, Vector2(18, 18), {"role": "boss"})
	var f := fighter(b, 0, Vector2(22, 18), {"nerve": 5})
	fighter(b, 1, Vector2(18, 4))
	go(b)
	eq(rules(b).nerve_test(b, f).need, 4, "+1 with the Boss within 6\"")
	f.battered = true
	b.dice.force([1])
	eq(rules(b).nerve_test(b, f).need, 5, "-1 Battered")
	f.skills.append("cool_head")
	eq(rules(b).nerve_test(b, f).need, 4, "+1 Cool head")
	boss.state = "down"
	eq(rules(b).nerve_test(b, f).need, 5, "a Down Boss does not count")
	f.skills.append("safety_in_numbers")
	fighter(b, 0, Vector2(23, 20))
	eq(rules(b).nerve_test(b, f).need, 5, "one friend near: no Safety in numbers")
	fighter(b, 0, Vector2(24, 16))
	eq(rules(b).nerve_test(b, f).need, 4, "two friends within 3\": +1")

func test_hold_test_from_half_the_crew_down_or_out() -> void:
	var b := battle()
	var boss := fighter(b, 0, Vector2(18, 30), {"role": "boss", "nerve": 3})
	var a := fighter(b, 0, Vector2(10, 30))
	var c := fighter(b, 0, Vector2(26, 30))
	var d := fighter(b, 0, Vector2(30, 30))
	fighter(b, 1, Vector2(18, 4))
	go(b)
	a.state = "out"
	a.removed = true
	rules(b).round_ended(b)
	eq(count(b, "hold_test"), 0, "1 of 4 lost: no test")
	c.state = "down"
	b.dice.force([6, 3])
	rules(b).round_ended(b)
	var h := last(b, "hold_test")
	eq(h.need, 3, "2 of 4: the Boss tests at 3+")
	ok(h.held, "a 3 holds")
	d.state = "out"
	d.removed = true
	b.dice.force([6, 3])
	rules(b).round_ended(b)
	h = last(b, "hold_test")
	eq(h.need, 4, "3 of 4: -1")
	ok(not h.held, "a 3 fails")
	ok((b.state.quit as Array).has(0), "the gang quits")
	ok(boss.removed and boss.state == "fled", "the Boss leaves")
	ok(c.removed and c.state == "down", "the Down fighter is left behind")

func test_no_one_up_quits_without_a_test() -> void:
	var b := battle()
	var a := fighter(b, 0, Vector2(18, 30))
	fighter(b, 1, Vector2(18, 4))
	go(b)
	a.state = "down"
	b.dice.force([6])
	rules(b).round_ended(b)
	ok((b.state.quit as Array).has(0), "quit")
	ok(last(b, "hold_test").auto, "no test")

func test_withdrawing_on_the_gangs_turn() -> void:
	var b := battle()
	var a := fighter(b, 0, Vector2(18, 30))
	var e := fighter(b, 1, Vector2(18, 4))
	go(b)
	act(b, a, "move", {"dest": Vector2(18, 28)})
	ok(TurfCommand.apply(b, {"type": "withdraw", "side": 0}).has("error"), "not mid-activation")
	act(b, a, "end")
	ok(TurfCommand.apply(b, {"type": "withdraw", "side": 0}).has("error"), "not on another gang's turn")
	var r := TurfCommand.apply(b, {"type": "withdraw", "side": 1})
	ok(not r.has("error"), "withdrew: %s" % str(r))
	ok(e.removed, "off the table")
	ok(b.over, "one gang left: the round ends and the battle with it")
	eq(b.rules.winner(b), 0, "the other gang wins")
