## Turf Fights (docs/turf_rules.md, section 7): hand weapons and hands, the charge die,
## ganging up, Pinned targets, Guard, Break away with free strikes, Snap shot against a
## charge, and the Fight skills and traits. Every die is forced and counted.
extends TurfTestKit

func _fight(att: Dictionary, tgt: Dictionary) -> Array:
	var b := battle()
	var a := fighter(b, 0, Vector2(18, 20), att)
	var t := fighter(b, 1, Vector2(18, 19), tgt)
	go(b)
	return [b, a, t]

func test_a_fight_hits_on_fight_then_hurts_by_body() -> void:
	var p := _fight({"weapons": ["knife"]}, {})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[2]
	b.dice.force([4, 4, 3])
	act(b, p[1], "fight", {"target": t})
	var ev := last(b, "fight")
	eq(ev.weapons, ["knife"], "the knife")
	eq(ev.need, 4, "Fight 4+")
	eq(ev.results[0].hurt_need, 4, "Knife: Punch Body 3 v Body 3")
	ok(t.is_down(), "1 Health, trauma die 3: Down")
	used_exactly(b, 0, 3)

func test_fists_when_empty_handed() -> void:
	var p := _fight({}, {})
	var b: TTBattle = p[0]
	b.dice.force([4, 4])
	act(b, p[1], "fight", {"target": p[2]})
	var ev := last(b, "fight")
	eq(ev.weapons, ["fists"], "Fists")
	eq(ev.results[0].hurt_need, 5, "Punch Body - 1")
	used_exactly(b, 0, 2)

func test_two_hands_two_weapons_a_shield_takes_one() -> void:
	var p := _fight({"weapons": ["blade", "knife"]}, {"health": 3})
	var b: TTBattle = p[0]
	b.dice.force([1, 1])
	act(b, p[1], "fight", {"target": p[2]})
	eq(last(b, "fight").weapons, ["blade", "knife"], "one in each hand")
	used_exactly(b, 0, 2, "two weapons")
	var q := _fight({"weapons": ["blade", "knife"], "gear": ["shield"]}, {"health": 3})
	var b2: TTBattle = q[0]
	b2.dice.force([1])
	act(b2, q[1], "fight", {"target": q[2]})
	eq(last(b2, "fight").weapons, ["blade"], "a shield takes a hand: the better one")
	used_exactly(b2, 0, 1, "shield")
	var r := _fight({"weapons": ["axe", "knife"]}, {"health": 3})
	var b3: TTBattle = r[0]
	b3.dice.force([1])
	act(b3, r[1], "fight", {"target": r[2]})
	eq(last(b3, "fight").weapons, ["axe"], "Two-handed takes both")
	ok(act(b3, r[1], "fight", {"target": r[2], "weapons": ["axe", "knife"]}).has("error"), "an axe and a knife won't fit")

func test_a_charge_adds_a_hit_die() -> void:
	var b := battle()
	var c := fighter(b, 0, Vector2(18, 26), {"weapons": ["knife"]})
	var t := fighter(b, 1, Vector2(18, 19))
	go(b)
	b.dice.force([4, 1, 4, 3])
	act(b, c, "charge", {"target": t})
	ok(rules(b).in_contact(b, c, t), "in contact")
	var ev := last(b, "fight")
	ok(ev.charge, "the charge's Fight")
	eq(ev.rolls, [[4, 1]], "Rate 1 + 1 for the charge")
	ok(t.is_down(), "hit, hurt, Down")
	ok(c.activated, "Charge is big")
	used_exactly(b, 0, 4)
	var far := fighter(b, 1, Vector2(30, 8))
	ok(rules(b).check(b, c, "charge", {"target": far}) != "", "out of reach (and the activation is over)")

func test_charge_reach_is_move_plus_three() -> void:
	var b := battle()
	var c := fighter(b, 0, Vector2(18, 30), {"move": 5})
	var near_t := fighter(b, 1, Vector2(18, 21))
	var far_t := fighter(b, 1, Vector2(12, 22))
	go(b)
	eq(rules(b).check(b, c, "charge", {"target": near_t}), "", "8\" away: in reach")
	ok(rules(b).check(b, c, "charge", {"target": far_t}).contains("reach"), "9\": out")
	c.skills.append("quick_start")
	eq(rules(b).check(b, c, "charge", {"target": far_t}), "", "Quick start: 2\" more")

func test_ganging_up_and_pinned_targets() -> void:
	var b := battle()
	var a := fighter(b, 0, Vector2(18, 20), {"weapons": ["knife"]})
	var t := fighter(b, 1, Vector2(18, 19), {"health": 3})
	fighter(b, 0, Vector2(19, 19))
	fighter(b, 0, Vector2(17, 19))
	fighter(b, 0, Vector2(18, 18))
	go(b)
	t.pinned = true
	b.dice.force([1])
	act(b, a, "fight", {"target": t})
	var ev := last(b, "fight")
	eq(ev.mods, {"gang": 2, "pinned": 1}, "+1 a friend, at most +2; +1 Pinned")
	eq(ev.need, 2, "never better than 2+")
	used_exactly(b, 0, 1)

func test_guard_cancels_the_best_hit() -> void:
	var p := _fight({"weapons": ["flail"]}, {"weapons": ["blade"], "health": 2})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[2]
	b.dice.force([6, 4, 4])
	act(b, p[1], "fight", {"target": t})
	var ev := last(b, "fight")
	eq(ev.guarded, [6], "the 6 cancelled")
	eq(ev.hits, 1, "the 4 left")
	eq(t.health, 1, "hurt once")
	used_exactly(b, 0, 3)

func test_break_away_free_strikes_then_a_3() -> void:
	var p := _fight({}, {"weapons": ["knife"]})
	var b: TTBattle = p[0]
	var u: TurfFighter = p[1]
	b.dice.force([3, 3])
	act(b, u, "break_away", {"dest": Vector2(18, 28)})
	var fs := last(b, "fight")
	ok(fs.free, "a free strike")
	eq(fs.rolls, [[3]], "one die")
	ok(last(b, "break_roll").away, "3 breaks away")
	near(u.pos.y, 25.0, "moved Move inches")
	ok(not rules(b).is_locked(b, u), "clear")
	used_exactly(b, 0, 2)
	var q := _fight({}, {"weapons": ["knife"]})
	var b2: TTBattle = q[0]
	b2.dice.force([3, 2])
	act(b2, q[1], "break_away", {"dest": Vector2(18, 28)})
	eq(last(b2, "break_roll").need, 3, "3+")
	ok(rules(b2).is_locked(b2, q[1]), "a 2 fails: still Locked")
	used_exactly(b2, 0, 2, "a failed break")

func test_vice_grip_and_slip_free() -> void:
	var p := _fight({}, {"weapons": ["knife"], "skills": ["vice_grip"]})
	var b: TTBattle = p[0]
	var u: TurfFighter = p[1]
	b.dice.force([3, 4])
	act(b, u, "break_away", {"dest": Vector2(18, 28)})
	eq(last(b, "break_roll").need, 5, "Vice grip: 5+")
	ok(rules(b).is_locked(b, u) and u.activated, "4 fails: still Locked, the activation over")
	used_exactly(b, 0, 2, "vice grip")
	var q := _fight({"skills": ["slip_free"]}, {"weapons": ["knife"]})
	var b2: TTBattle = q[0]
	act(b2, q[1], "break_away", {"dest": Vector2(18, 28)})
	ok(not rules(b2).is_locked(b2, q[1]), "Slip free: away")
	eq(b2.dice.rolled, 0, "no strikes, no roll")

func test_a_snap_shot_can_stop_a_charge() -> void:
	replies["snap_shot"] = "pistol"
	var b := battle()
	var c := fighter(b, 0, Vector2(18, 26), {"weapons": ["knife"]})
	var t := fighter(b, 1, Vector2(18, 19), {"weapons": ["pistol"]})
	go(b)
	# Pistol at 6": +1, Snap shot -1: Aim 4+. Hit 4, hurt 4, trauma 3: the charger is Down.
	b.dice.force([4, 4, 3])
	act(b, c, "charge", {"target": t})
	eq(asked[0].kind, "snap_shot", "the target's side was asked")
	eq(asked[0].weapons, ["pistol"], "with what it could fire")
	ok(t.reacted, "the reaction used")
	ok(c.is_down(), "the charger is Down")
	ok(not last(b, "charge_failed").is_empty(), "the charge failed")
	ok(not rules(b).in_contact(b, c, t), "the charger never moved")
	ok(c.activated, "and the activation is over")
	used_exactly(b, 0, 3)

func test_battering_charge_pins_first() -> void:
	var b := battle()
	var c := fighter(b, 0, Vector2(18, 26), {"weapons": ["knife"], "skills": ["battering_charge"]})
	var t := fighter(b, 1, Vector2(18, 19), {"health": 3})
	go(b)
	b.dice.force([3, 3, 4, 4])
	act(b, c, "charge", {"target": t})
	var ev := last(b, "fight")
	eq(ev.mods, {"pinned": 1}, "the target is Pinned")
	eq(ev.hits, 2, "two 3s hit")
	eq(t.health, 1, "hurt twice")
	used_exactly(b, 0, 4)

func test_blindside_wild_swings_heavy_hands() -> void:
	var p := _fight({"weapons": ["knife"], "skills": ["blindside", "heavy_hands", "wild_swings"]}, {"health": 3})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[2]
	b.dice.force([4, 4, 1, 2])
	var ev := rules(b).fight(b, p[1], t, {"blind": true})
	eq(ev.mods, {"blindside": 1, "wild": -1}, "Blindside +1, Wild swings -1")
	eq(ev.rolls, [[4, 4]], "Wild swings: one more die")
	eq(ev.results[0].hurt_need, 2, "Knife Body 3 + Heavy hands 1 + Blindside 1 = 5 v Body 3")
	used_exactly(b, 0, 4)

func test_a_shield_saves_in_a_fight_only() -> void:
	var p := _fight({"weapons": ["knife"]}, {"gear": ["shield"], "health": 3})
	var b: TTBattle = p[0]
	b.dice.force([4, 4, 6])
	act(b, p[1], "fight", {"target": p[2]})
	var res: Dictionary = last(b, "fight").results[0]
	eq(res.armour_need, 6, "no armour with a shield: 6+ in a Fight")
	ok(res.saved, "a 6 saves")
	used_exactly(b, 0, 3)

func test_stun_pins_even_without_harm() -> void:
	var p := _fight({"weapons": ["club"]}, {"body": 5})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[2]
	b.dice.force([4, 3])
	act(b, p[1], "fight", {"target": t})
	ok(not last(b, "fight").results[0].hurt, "Club Body 3 + 1 v Body 5: a 3 does not hurt")
	ok(t.pinned, "Stun: Pinned anyway")
	used_exactly(b, 0, 2)
