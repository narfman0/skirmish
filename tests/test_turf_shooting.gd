## Turf shooting (docs/turf_rules.md, section 6 and the weapon traits): the hit roll and its
## modifiers, hurt by Body and Punch, armour and Pierce, damage, Rate, reliability, Few,
## Spread, Ignite, Shove, Keen, pinning, Hit the dirt (asked of the other side), darkness,
## Unseen, shooting into a fight, once a activation. Every die is forced and counted.
extends TurfTestKit

## A shooter at (18, 30) and a target 9" away (edge to edge) at (18, 20).
func _pair(shooter: Dictionary, target: Dictionary, pieces: Array = [], scenario := "scrap") -> Array:
	var b := battle(pieces, 2, scenario)
	var s := fighter(b, 0, Vector2(18, 30), shooter)
	var t := fighter(b, 1, Vector2(18, 20), target)
	go(b)
	return [b, s, t]

func test_a_hit_that_hurts_takes_health_then_rolls_trauma() -> void:
	var p := _pair({"weapons": ["rifle"]}, {"health": 2})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[2]
	# Rifle: short 12" (+1): Aim 4+ needs 3+. Punch 3 vs Body 3: 4+ to hurt. No armour.
	b.dice.force([3, 4])
	act(b, p[1], "shoot", {"weapon": "rifle", "target": t})
	var ev := last(b, "shoot")
	eq(ev.need, 3, "Aim 4+ with +1 at short range")
	eq(ev.hits, 1, "a 3 hits")
	eq(t.health, 1, "1 Damage off 2 Health")
	ok(t.pinned, "hit: Pinned")
	used_exactly(b, 0, 2)
	eq(asked.size(), 1, "the target's side was asked whether to Hit the dirt")
	eq(asked[0].kind, "duck", "a duck question")

func test_a_miss_does_nothing() -> void:
	var p := _pair({"weapons": ["rifle"]}, {})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[2]
	b.dice.force([2])
	act(b, p[1], "shoot", {"weapon": "rifle", "target": t})
	ok(not t.pinned and t.health == 1, "untouched")
	used_exactly(b, 0, 1)
	eq(asked.size(), 0, "nothing to ask")

func test_health_gone_rolls_trauma_dice_worst_counts() -> void:
	var p := _pair({"weapons": ["long_rifle"]}, {"health": 1})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[2]
	# Long rifle: Damage 2 on 1 Health: one die, plus one for the damage left over.
	# Aim: +1 at long range? No: 9" is short (0). Aim action +1: needs 3+.
	b.dice.force([3, 3, 1, 4])
	act(b, p[1], "aim", {"weapon": "long_rifle", "target": t})
	var inj := last(b, "trauma")
	eq(inj.rolls, [1, 4], "two trauma dice")
	eq(inj.result, "down", "the worst (4) is Down")
	ok(t.is_down(), "Down")
	ok(not t.pinned, "a Down fighter is not Pinned")
	used_exactly(b, 0, 4)

func test_modifiers_cover_battered_and_aim() -> void:
	var cover := {"traits": ["cover"], "height": 0.5, "shape": "circle", "at": [18, 20], "radius": 1.5}
	var p := _pair({"weapons": ["rifle"], "aim": 4}, {}, [cover])
	var b: TTBattle = p[0]
	var s: TurfFighter = p[1]
	s.battered = true
	b.dice.force([3])
	act(b, s, "aim", {"weapon": "rifle", "target": p[2]})
	var ev := last(b, "shoot")
	eq(ev.mods, {"range": 1, "aim": 1, "cover": -1, "battered": -1}, "every modifier")
	eq(ev.need, 4, "4 - (1 + 1 - 1 - 1)")
	eq(ev.hits, 0, "a 3 misses")
	used_exactly(b, 0, 1)

func test_never_better_than_2_or_worse_than_6() -> void:
	eq(TurfRules.need(4, 5), 2, "2+ at best")
	eq(TurfRules.need(4, -5), 6, "6+ at worst")
	eq(TurfRules.need(3, 1), 2, "3+ with +1")

func test_high_ground_and_through_the_gap() -> void:
	var block := {"traits": ["elevated", "blocks_sight"], "height": 3, "shape": "rect", "at": [18, 31], "size": [4, 4]}
	var low := {"traits": ["cover"], "height": 0.5, "shape": "circle", "at": [18, 20], "radius": 1.5}
	var b := battle([block, low])
	var s := fighter(b, 0, Vector2(18, 31), {"weapons": ["rifle"], "z": 3.0, "skills": ["through_the_gap"]})
	var t := fighter(b, 1, Vector2(18, 20))
	go(b)
	near(s.elev, 3.0, "on the block")
	b.dice.force([2, 1])
	act(b, s, "shoot", {"weapon": "rifle", "target": t})
	var ev := last(b, "shoot")
	eq(ev.mods.get("high", 0), 1, "3\" above: +1")
	ok(not ev.mods.has("cover"), "Through the gap ignores cover")
	eq(ev.need, 2, "4 - 1 - 1")
	used_exactly(b, 0, 2)

func test_hurt_is_four_plus_body_minus_punch() -> void:
	var p := _pair({"weapons": ["rifle"]}, {"body": 5})
	var b: TTBattle = p[0]
	b.dice.force([6, 5])
	act(b, p[1], "shoot", {"weapon": "rifle", "target": p[2]})
	var res: Dictionary = last(b, "shoot").results[0]
	eq(res.hurt_need, 6, "Punch 3 vs Body 5: 6+")
	ok(not res.hurt, "a 5 does not hurt")
	ok((p[2] as TurfFighter).pinned, "but the hit pins")
	used_exactly(b, 0, 2)

func test_armour_and_pierce() -> void:
	# Plate vest 5+: a Pistol (Pierce 0) needs 5, a Heavy pistol (Pierce 1) 6, a Launcher
	# (Pierce 2) 7: no roll.
	var p := _pair({"weapons": ["pistol"]}, {"gear": ["plate_vest"], "health": 3})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[2]
	t.pos = Vector2(18, 25)
	b.dice.force([3, 4, 5])
	act(b, p[1], "shoot", {"weapon": "pistol", "target": t})
	var res: Dictionary = last(b, "shoot").results[0]
	eq(res.armour_need, 5, "5+")
	ok(res.get("saved", false), "a 5 saves")
	eq(t.health, 3, "no damage")
	used_exactly(b, 0, 3, "pistol")
	var q := _pair({"weapons": ["heavy_pistol"]}, {"gear": ["plate_vest"], "health": 3})
	var b2: TTBattle = q[0]
	(q[2] as TurfFighter).pos = Vector2(18, 25)
	b2.dice.force([3, 3, 5])
	act(b2, q[1], "shoot", {"weapon": "heavy_pistol", "target": q[2]})
	res = last(b2, "shoot").results[0]
	eq(res.armour_need, 6, "Pierce 1: 6+")
	eq(res.damage, 1, "a 5 fails")
	used_exactly(b2, 0, 3, "heavy pistol")
	var r := _pair({"weapons": ["launcher"]}, {"gear": ["plate_vest"], "health": 3})
	var b3: TTBattle = r[0]
	var far: TurfFighter = r[2]
	b3.dice.force([4, 2])
	act(b3, r[1], "aim", {"weapon": "launcher", "target": far})
	res = last(b3, "shoot").results[0]
	ok(not res.has("armour_roll"), "Pierce 2 on 5+: no armour roll")
	eq(far.health, 1, "2 Damage")
	used_exactly(b3, 0, 2, "launcher")

func test_rate_rolls_that_many_dice() -> void:
	var p := _pair({"weapons": ["carbine"]}, {"health": 3})
	var b: TTBattle = p[0]
	(p[2] as TurfFighter).pos = Vector2(18, 24)
	b.dice.force([6, 4, 4, 4])
	act(b, p[1], "shoot", {"weapon": "carbine", "target": p[2]})
	var ev := last(b, "shoot")
	eq(ev.rolls, [6, 4], "Rate 2: two hit dice")
	eq(ev.hits, 2, "both hit")
	eq((p[2] as TurfFighter).health, 1, "two hurts")
	used_exactly(b, 0, 4)

func test_a_natural_one_makes_a_reliability_roll() -> void:
	var p := _pair({"weapons": ["carbine"]}, {})
	var b: TTBattle = p[0]
	b.dice.force([1, 2, 3])
	act(b, p[1], "shoot", {"weapon": "carbine", "target": p[2]})
	var ev := last(b, "shoot")
	eq(ev.jam_roll, 3, "rolled for reliability")
	ok((p[1] as TurfFighter).weapons[0].jammed, "3 is under 4: jammed")
	used_exactly(b, 0, 3)
	var q := _pair({"weapons": ["carbine"], "gear": ["ammo_belt"]}, {})
	var b2: TTBattle = q[0]
	b2.dice.force([1, 2, 3])
	act(b2, q[1], "shoot", {"weapon": "carbine", "target": q[2]})
	ok(not (q[1] as TurfFighter).weapons[0].jammed, "Ammo belt: 3 + 1 is enough")
	used_exactly(b2, 0, 3, "ammo belt")

func test_few_uses_then_gone_and_never_jams() -> void:
	var p := _pair({"weapons": ["grenades"]}, {})
	var b: TTBattle = p[0]
	var s: TurfFighter = p[1]
	var t: TurfFighter = p[2]
	t.pos = Vector2(18, 24)
	b.dice.force([1])
	act(b, s, "shoot", {"weapon": "grenades", "target": t})
	ok(not last(b, "shoot").has("jam_roll"), "Few: no reliability roll")
	eq(s.weapons[0].used, 1, "one used")
	act(b, s, "end")
	s.weapons[0].used = 2
	b.round_no = 2
	s.activated = false
	b.active_side = 0
	ok(act(b, s, "shoot", {"weapon": "grenades", "target": t}).has("error"), "Few 2: none left")
	used_exactly(b, 0, 1)

func test_spread_hits_others_near_the_target_on_a_4() -> void:
	var b := battle()
	var s := fighter(b, 0, Vector2(18, 30), {"weapons": ["grenades"]})
	var t := fighter(b, 1, Vector2(18, 25), {"health": 2})
	var near_foe := fighter(b, 1, Vector2(19.5, 25), {"health": 2})
	var near_friend := fighter(b, 0, Vector2(16.5, 25), {"health": 2})
	var far := fighter(b, 1, Vector2(24, 25), {"health": 2})
	go(b)
	# Hit 4 (need 4: 0 at short range), hurt 4; spread: foe 4 (hit, hurt 2: no), friend 3.
	b.dice.force([4, 4, 4, 2, 3])
	act(b, s, "shoot", {"weapon": "grenades", "target": t})
	var sp: Array = last(b, "shoot").spread
	eq(sp.size(), 2, "the two within 1.5\"")
	eq(t.health, 1, "the target hurt")
	ok(near_foe.pinned and not near_friend.pinned, "the one hit by Spread is Pinned")
	eq(near_foe.health, 2, "a hurt roll of 2 does nothing")
	ok(not far.pinned, "out of the spread")
	used_exactly(b, 0, 5)

func test_ignite_and_burning_at_the_end_of_the_activation() -> void:
	var p := _pair({"weapons": ["torch"]}, {"health": 3})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[2]
	t.pos = Vector2(18, 25)
	fighter(b, 0, Vector2(4, 34))  # still to act, so the round does not end
	# Torch at 4": +2, needs 2. Hit 2, hurt 4 (Punch 4 v 3: 3+), ignite 4.
	b.dice.force([2, 4, 4])
	act(b, p[1], "shoot", {"weapon": "torch", "target": t})
	ok(t.burning, "on fire on a 4")
	eq(t.health, 2, "hurt once")
	used_exactly(b, 0, 3, "torch")
	act(b, p[1], "end")
	# The target's activation: Steady (Nerve 4+: 4), End; then the fire: hurt 4 (Punch 3: 4+),
	# then 5 puts it out.
	var from := b.dice.rolled
	b.dice.force([4, 4, 5])
	act(b, t, "steady")
	act(b, t, "end")
	var burn := last(b, "burn")
	eq(t.health, 1, "the fire hurt")
	ok(burn.put_out and not t.burning, "a 5 puts it out")
	used_exactly(b, from, 3, "burning")

func test_shove_off_an_edge_is_a_fall() -> void:
	var deck := {"traits": ["elevated"], "height": 4, "base": 3.75, "shape": "rect", "at": [18, 18], "size": [6, 6]}
	var b := battle([deck])
	var s := fighter(b, 0, Vector2(16, 18), {"weapons": ["shotgun"], "z": 4.0})
	var t := fighter(b, 1, Vector2(20.5, 18), {"z": 4.0, "health": 2})
	go(b)
	# Hit 3 (need 3), hurt 3 (Punch 4 v 3: 3+) -> 1 Health left; shoved 1" east off the
	# deck: falls 4" (Punch 2 v Body 3: 5+), a 4 does nothing; then Pinned.
	b.dice.force([3, 3, 4])
	act(b, s, "shoot", {"weapon": "shotgun", "target": t})
	ok(not last(b, "shove").is_empty(), "shoved")
	var f := last(b, "fall")
	near(float(f.height), 4.0, "fell 4\"")
	eq(f.punch, 2, "Punch half the height")
	near(t.elev, 0.0, "on the ground")
	eq(t.health, 1, "the fall did not hurt")
	ok(t.pinned, "Pinned")
	used_exactly(b, 0, 3)

func test_keen_adds_damage_on_a_natural_six() -> void:
	var p := _pair({"weapons": ["long_rifle"]}, {"health": 4})
	var b: TTBattle = p[0]
	b.dice.force([6, 6])
	act(b, p[1], "aim", {"weapon": "long_rifle", "target": p[2]})
	eq(last(b, "shoot").results[0].damage, 3, "2 + 1 for the 6")
	used_exactly(b, 0, 2)

func test_aim_with_scope_and_steady_aim() -> void:
	var p := _pair({"weapons": ["rifle"], "aim": 6, "gear": ["scope"], "skills": ["steady_aim"]}, {})
	var b: TTBattle = p[0]
	b.dice.force([2, 1])
	act(b, p[1], "aim", {"weapon": "rifle", "target": p[2]})
	var ev := last(b, "shoot")
	eq(ev.mods.aim, 3, "Aim +1, Scope +1, Steady aim +1")
	eq(ev.need, 2, "6 - 4, never better than 2")
	used_exactly(b, 0, 2)

func test_cumbersome_needs_aim_and_once_an_activation() -> void:
	var p := _pair({"weapons": ["machine_gun", "pistol"]}, {"health": 3})
	var b: TTBattle = p[0]
	var s: TurfFighter = p[1]
	ok(act(b, s, "shoot", {"weapon": "machine_gun", "target": p[2]}).has("error"), "Cumbersome: no quick Shoot")
	b.dice.force([2])
	act(b, s, "shoot", {"weapon": "pistol", "target": p[2]})
	ok(act(b, s, "shoot", {"weapon": "pistol", "target": p[2]}).has("error"), "one Shoot an activation")
	var q := _pair({"weapons": ["pistol"], "skills": ["second_shot"]}, {"health": 3})
	var b2: TTBattle = q[0]
	b2.dice.force([2, 2])
	act(b2, q[1], "shoot", {"weapon": "pistol", "target": q[2]})
	ok(not act(b2, q[1], "shoot", {"weapon": "pistol", "target": q[2]}).has("error"), "Second shot: twice")

func test_open_fire_shoots_every_weapon() -> void:
	var b := battle()
	var s := fighter(b, 0, Vector2(18, 30), {"weapons": ["rifle", "pistol"]})
	var a := fighter(b, 1, Vector2(18, 24), {"health": 3})
	var c := fighter(b, 1, Vector2(22, 26), {"health": 3})
	go(b)
	b.dice.force([2, 2])
	act(b, s, "open_fire", {"targets": {"rifle": a, "pistol": c}})
	eq(count(b, "shoot"), 2, "two shots, one each")
	ok(s.activated, "big")
	used_exactly(b, 0, 2)

func test_hit_the_dirt_shrugs_off_hits_on_a_5() -> void:
	replies["duck"] = true
	var p := _pair({"weapons": ["carbine"]}, {"health": 2})
	var b: TTBattle = p[0]
	var t: TurfFighter = p[2]
	t.pos = Vector2(18, 24)
	# Two hits; ducked: 5 shrugs one off, 4 does not; hurt 4: 1 Damage.
	b.dice.force([5, 5, 5, 4, 4])
	act(b, p[1], "shoot", {"weapon": "carbine", "target": t})
	ok(t.pinned and t.reacted, "Pinned at once, the reaction used")
	eq(last(b, "duck").kept, 1, "one hit left")
	eq(t.health, 1, "one hurt")
	used_exactly(b, 0, 5)

func test_a_person_is_asked_and_the_command_waits() -> void:
	var p := _pair({"weapons": ["rifle"]}, {"health": 2})
	var b: TTBattle = p[0]
	var s: TurfFighter = p[1]
	var t: TurfFighter = p[2]
	b.policies.erase(1)
	b.dice.force([3, 4, 6])
	var before := b.events.size()
	var r := act(b, s, "shoot", {"weapon": "rifle", "target": t})
	ok(r.has("ask"), "the command stops with a question: %s" % str(r))
	eq(r.ask.kind, "duck", "Hit the dirt?")
	eq(r.ask.side, 1, "asked of side 1")
	eq(b.events.size(), before, "no events kept")
	eq(b.dice.rolled, 0, "the dice put back")
	eq(b.dice.forced.size(), 3, "the forced dice put back")
	ok(not t.pinned and t.health == 2 and not s.acting and s.shots == 0, "nothing changed")
	var key: String = r.ask.key
	r = act(b, s, "shoot", {"weapon": "rifle", "target": t, "answers": {key: false}})
	ok(not r.has("ask") and not r.has("error"), "answered: carried out")
	eq(t.health, 1, "the same dice: hit 3, hurt 4")
	eq(b.answers, {key: false}, "the answers kept for the log")

func test_dark_and_lit() -> void:
	var b := battle([], 2, "night_run")
	var s := fighter(b, 0, Vector2(18, 30), {"weapons": ["rifle"]})
	var t := fighter(b, 1, Vector2(18, 20))
	go(b)
	ok(rules(b).can_shoot(b, s, "rifle", t).contains("dark"), "9\" in the dark: no")
	t.lit = true
	eq(rules(b).can_shoot(b, s, "rifle", t), "", "lit up: yes")
	t.lit = false
	s.gear.append("goggles")
	eq(rules(b).can_shoot(b, s, "rifle", t), "", "goggles: yes")
	t.pos = Vector2(18, 24)
	s.gear.erase("goggles")
	eq(rules(b).can_shoot(b, s, "rifle", t), "", "within 8\": yes")
	b.dice.force([2])
	act(b, s, "shoot", {"weapon": "rifle", "target": t})
	ok(s.lit, "firing a weapon that is not Quiet lights the shooter up")

func test_unseen_and_shooting_into_a_fight() -> void:
	var cover := {"traits": ["cover"], "height": 0.5, "shape": "circle", "at": [18, 14], "radius": 1.5}
	var b := battle([cover])
	var s := fighter(b, 0, Vector2(18, 30), {"weapons": ["rifle"]})
	var t := fighter(b, 1, Vector2(18, 14), {"skills": ["unseen"]})
	var u := fighter(b, 1, Vector2(10, 20))
	var friend := fighter(b, 0, Vector2(10, 21))
	go(b)
	ok(rules(b).can_shoot(b, s, "rifle", t).contains("picked out"), "Unseen in cover over 12\"")
	ok(rules(b).can_shoot(b, s, "rifle", u).contains("Locked with a friend"), "not into a fight with a friend")
	ok(friend.pos.distance_to(u.pos) <= 1.01, "set up in contact")
