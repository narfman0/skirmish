## The skills, gear and traits the other Turf tests do not reach: Spot weakness, Shield
## wall, Thick skin, Long legs, Fade, a Close weapon in a Fight, Quiet, and a Locked fighter
## who flees. Every die is forced and counted.
extends TurfTestKit

func test_spot_weakness_against_a_pinned_target() -> void:
	var b := battle()
	var s := fighter(b, 0, Vector2(18, 30), {"weapons": ["rifle", "knife"], "skills": ["spot_weakness"]})
	var t := fighter(b, 1, Vector2(18, 20), {"health": 3})
	go(b)
	t.pinned = true
	b.dice.force([1, 6])
	act(b, s, "shoot", {"weapon": "rifle", "target": t})
	eq(last(b, "shoot").mods.get("weakness", 0), 1, "+1 to hit a Pinned enemy")
	eq(last(b, "shoot").need, 2, "4 - 1 range - 1")
	used_exactly(b, 0, 2)
	var b2 := battle()
	var a := fighter(b2, 0, Vector2(18, 20), {"weapons": ["knife"], "skills": ["spot_weakness"]})
	var v := fighter(b2, 1, Vector2(18, 19), {"health": 3})
	go(b2)
	v.pinned = true
	b2.dice.force([1])
	act(b2, a, "fight", {"target": v})
	eq(last(b2, "fight").mods, {"pinned": 1, "weakness": 1}, "and in a Fight, on top of Pinned")

func test_shield_wall_against_shooting_with_a_friend_near() -> void:
	var b := battle()
	var s := fighter(b, 0, Vector2(18, 30), {"weapons": ["rifle"]})
	var t := fighter(b, 1, Vector2(18, 20), {"skills": ["shield_wall"], "gear": ["padded_coat"], "health": 2})
	fighter(b, 1, Vector2(20, 20))
	go(b)
	b.dice.force([3, 4, 5])
	act(b, s, "shoot", {"weapon": "rifle", "target": t})
	var res: Dictionary = last(b, "shoot").results[0]
	eq(res.armour_need, 5, "Padded coat 6+, Shield wall +1 with a friend 1\" away")
	ok(res.saved, "a 5 saves")
	used_exactly(b, 0, 3)

func test_thick_skin_saves_without_armour() -> void:
	var b := battle()
	var s := fighter(b, 0, Vector2(18, 30), {"weapons": ["rifle"]})
	var t := fighter(b, 1, Vector2(18, 20), {"skills": ["thick_skin"], "health": 2})
	go(b)
	b.dice.force([3, 4, 5])
	act(b, s, "shoot", {"weapon": "rifle", "target": t})
	var res: Dictionary = last(b, "shoot").results[0]
	eq(res.armour_need, 6, "no armour: 6+")
	ok(not res.get("saved", false), "a 5 does not save")
	eq(t.health, 1, "hurt")
	used_exactly(b, 0, 3)

func test_long_legs_runs_further() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 34), {"skills": ["long_legs"]})
	fighter(b, 1, Vector2(30, 4))
	go(b)
	act(b, u, "run", {"dest": Vector2(18, 4)})
	near(u.pos.y, 22.0, "twice Move and 2\"")

func test_fade_after_shooting() -> void:
	var b := battle()
	var s := fighter(b, 0, Vector2(18, 30), {"weapons": ["crossbow"], "skills": ["fade"]})
	var t := fighter(b, 1, Vector2(18, 20), {"health": 3})
	go(b)
	ok(act(b, s, "fade", {"dest": Vector2(10, 30)}).has("error"), "Fade comes after shooting")
	b.dice.force([1])
	act(b, s, "shoot", {"weapon": "crossbow", "target": t})
	act(b, s, "fade", {"dest": Vector2(10, 30)})
	near(s.pos.x, 16.0, "2\" away")
	eq(s.actions, 1, "free")
	ok(not s.lit, "a Quiet crossbow does not light the shooter")
	ok(act(b, s, "fade", {"dest": Vector2(10, 30)}).has("error"), "once an activation")

func test_a_close_weapon_strikes_with_its_own_profile_and_can_jam() -> void:
	var b := battle()
	var a := fighter(b, 0, Vector2(18, 20), {"weapons": ["heavy_pistol"]})
	var t := fighter(b, 1, Vector2(18, 19), {"health": 3})
	go(b)
	b.dice.force([1, 2])
	act(b, a, "fight", {"target": t})
	var ev := last(b, "fight")
	eq(ev.weapons, ["heavy_pistol"], "the Heavy pistol in hand")
	eq(ev.jam_roll, 2, "a natural 1: a reliability roll")
	ok(a.weapons[0].jammed, "2 is under 5: jammed")
	eq(rules(b).hand_weapons(a), ["fists"], "then it is out of the Fight")
	used_exactly(b, 0, 2)

func test_a_locked_fighter_who_fails_to_rally_breaks_away() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 20), {"nerve": 4})
	fighter(b, 1, Vector2(18, 19))
	go(b)
	u.rattled = true
	# Rally fails on a 2; the enemy's free strike (Fists 4+) misses on a 1; the break away
	# roll of 3 gets away.
	b.dice.force([2, 1, 3])
	act(b, u, "rally")
	ok(not last(b, "break_away").is_empty(), "fled by breaking away")
	ok(not rules(b).is_locked(b, u), "away")
	ok(u.activated, "the activation is over")
	used_exactly(b, 0, 3)
