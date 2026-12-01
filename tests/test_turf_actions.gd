## Turf actions (docs/turf_rules.md, sections 3, 4 and 8): action sizes, the two actions
## of an activation, Steady, Rally, Shout, Tonic, Call, Crawl, Pull together, Tend, Finish,
## Reload, Close in, Enter, End. Every die is forced and counted.
extends TurfTestKit

func test_two_quick_actions_then_the_turn_passes() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 30))
	var e := fighter(b, 1, Vector2(18, 4))
	go(b)
	var r := act(b, u, "move", {"dest": Vector2(18, 26)})
	ok(not r.has("error"), "first move: %s" % str(r))
	near(u.pos.y, 26.0, "moved 4\"")
	eq(b.active_side, 0, "still side 0: the activation goes on")
	ok(not u.activated, "one action left")
	r = act(b, e, "end")
	ok(r.has("error"), "the other side can't act mid-activation")
	r = act(b, u, "move", {"dest": Vector2(18, 15)})
	near(u.pos.y, 21.0, "second move: a full 5\"")
	ok(u.activated, "two actions spent")
	eq(b.active_side, 1, "the turn passes")
	eq(b.dice.rolled, 0, "no dice")

func test_a_big_action_must_come_first() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 30))
	fighter(b, 1, Vector2(18, 4))
	go(b)
	act(b, u, "move", {"dest": Vector2(18, 28)})
	var r := act(b, u, "run", {"dest": Vector2(18, 10)})
	ok(str(r.get("error", "")).contains("big action"), "run after a move is refused: %s" % str(r))
	var b2 := battle()
	var u2 := fighter(b2, 0, Vector2(18, 30))
	fighter(b2, 1, Vector2(18, 4))
	go(b2)
	r = act(b2, u2, "run", {"dest": Vector2(18, 10)})
	near(u2.pos.y, 20.0, "Run: twice Move")
	ok(u2.activated, "a big action spends the activation")

func test_end_is_free_and_ends_the_activation() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 30))
	fighter(b, 1, Vector2(18, 4))
	go(b)
	act(b, u, "move", {"dest": Vector2(18, 28)})
	act(b, u, "end")
	ok(u.activated, "ended")
	eq(b.active_side, 1, "the turn passes")

func test_pinned_must_steady_first_and_a_failed_steady_costs_an_action() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 30), {"nerve": 4})
	fighter(b, 1, Vector2(18, 4))
	u.pinned = true
	go(b)
	var r := act(b, u, "move", {"dest": Vector2(18, 26)})
	ok(str(r.get("error", "")).contains("Steady"), "must Steady first")
	eq(b.dice.rolled, 0, "a refused action rolls nothing")
	b.dice.force([3])
	act(b, u, "steady")
	ok(not u.pinned, "stands up either way")
	eq(u.actions, 1, "3 fails a 4+ Nerve test: one action spent")
	used_exactly(b, 0, 1, "steady")
	var r2 := act(b, u, "run", {"dest": Vector2(18, 10)})
	ok(r2.has("error"), "no big action after a failed Steady")

func test_a_passed_steady_is_free() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 30), {"nerve": 4})
	fighter(b, 1, Vector2(18, 4))
	u.pinned = true
	go(b)
	b.dice.force([4])
	act(b, u, "steady")
	eq(u.actions, 2, "4 passes: both actions left")
	var r := act(b, u, "run", {"dest": Vector2(18, 10)})
	ok(not r.has("error"), "may still Run")
	used_exactly(b, 0, 1)

func test_rattled_rallies_or_flees() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 20), {"nerve": 4})
	var e := fighter(b, 1, Vector2(18, 14))
	u.rattled = true
	go(b)
	var r := act(b, u, "move", {"dest": Vector2(18, 18)})
	ok(str(r.get("error", "")).contains("Rally"), "must Rally first")
	b.dice.force([2])
	act(b, u, "rally")
	ok(u.rattled, "still Rattled")
	ok(u.activated, "fleeing ends the activation")
	near(u.pos.y, 30.0, "fled twice Move straight away from the enemy it sees")
	used_exactly(b, 0, 1, "rally")
	var b2 := battle()
	var u2 := fighter(b2, 0, Vector2(18, 20), {"nerve": 4})
	fighter(b2, 1, Vector2(18, 14))
	u2.rattled = true
	go(b2)
	b2.dice.force([4])
	act(b2, u2, "rally")
	ok(not u2.rattled and not u2.activated, "4 passes: acts normally")
	ok(e.pos.y == 14.0, "the enemy did not move")

func test_a_leader_shouts_at_a_rattled_friend() -> void:
	var b := battle()
	var boss := fighter(b, 0, Vector2(18, 30), {"role": "boss"})
	var f := fighter(b, 0, Vector2(22, 30), {"nerve": 5})
	fighter(b, 1, Vector2(18, 4))
	f.rattled = true
	go(b)
	b.dice.force([4])
	act(b, boss, "shout", {"target": f})
	ok(not f.rattled, "Nerve 5+ with the Boss 3\" away (+1) passes on a 4")
	used_exactly(b, 0, 1)
	var r := act(b, boss, "shout", {"target": f})
	ok(r.has("error"), "one Shout an activation (and nobody left Rattled)")
	var crew := fighter(b, 0, Vector2(26, 30))
	f.rattled = true
	ok(rules(b).check(b, crew, "shout", {"target": f}) != "", "Crew can't Shout")

func test_tonic_once_a_battle() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 30), {"gear": ["tonic"]})
	fighter(b, 1, Vector2(18, 4))
	u.pinned = true
	u.rattled = true
	go(b)
	act(b, u, "tonic")
	ok(not u.pinned and not u.rattled, "neither Pinned nor Rattled")
	eq(u.actions, 2, "free")
	ok(rules(b).check(b, u, "tonic", {}) != "", "gone once used")
	eq(b.dice.rolled, 0, "no dice")

func test_a_boss_calls_two_friends_who_go_next() -> void:
	var b := battle()
	var boss := fighter(b, 0, Vector2(18, 30), {"role": "boss"})
	var a := fighter(b, 0, Vector2(14, 30))
	var c := fighter(b, 0, Vector2(22, 30))
	var far := fighter(b, 0, Vector2(4, 34))
	var e := fighter(b, 1, Vector2(18, 4))
	go(b)
	var r := act(b, boss, "call", {"fighters": [a.id, far.id]})
	ok(str(r.get("error", "")).contains("away"), "a friend more than 6\" away can't be called")
	var d := fighter(b, 0, Vector2(18, 26))
	r = act(b, boss, "call", {"fighters": [a.id, c.id, d.id]})
	ok(str(r.get("error", "")).contains("at most 2"), "a Boss calls at most two, however near: %s" % str(r))
	r = act(b, boss, "call", {"fighters": [a.id, c.id]})
	ok(not r.has("error"), "called: %s" % str(r))
	act(b, boss, "end")
	eq(b.active_side, 0, "the gang keeps the turn for the called fighters")
	r = act(b, far, "end")
	ok(str(r.get("error", "")).contains("called"), "one not called must wait")
	r = act(b, a, "call", {"fighters": [far.id]})
	ok(r.has("error"), "a called fighter can't Call")
	act(b, a, "end")
	eq(b.active_side, 0, "one called fighter still to go")
	act(b, c, "end")
	eq(b.active_side, 1, "then the next gang")
	ok(not d.activated, "the one not called waits for its own turn")
	ok(not e.activated, "the enemy waits its turn")

func test_a_second_calls_one() -> void:
	var b := battle()
	var s := fighter(b, 0, Vector2(18, 30), {"role": "second"})
	var a := fighter(b, 0, Vector2(14, 30))
	var c := fighter(b, 0, Vector2(22, 30))
	fighter(b, 1, Vector2(18, 4))
	go(b)
	ok(act(b, s, "call", {"fighters": [a.id, c.id]}).has("error"), "a Second calls one")
	s.skills.append("born_leader")
	ok(not act(b, s, "call", {"fighters": [a.id, c.id]}).has("error"), "Born leader: one more")

func test_down_fighters_crawl_or_pull_together() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 30))
	fighter(b, 1, Vector2(18, 4))
	u.state = "down"
	u.health = 0
	go(b)
	ok(act(b, u, "move", {"dest": Vector2(18, 26)}).has("error"), "Down: no Move")
	act(b, u, "crawl", {"dest": Vector2(18, 20)})
	near(u.pos.y, 28.0, "Crawl: 2\"")
	eq(b.dice.rolled, 0, "no dice for a crawl")
	var b2 := battle()
	var v := fighter(b2, 0, Vector2(18, 30))
	fighter(b2, 1, Vector2(18, 4))
	v.state = "down"
	v.health = 0
	go(b2)
	b2.dice.force([3])
	act(b2, v, "pull_together")
	ok(v.is_down(), "3 fails the 4+")
	b2.round_no = 2
	v.activated = false
	b2.active_side = 0
	b2.dice.force([4])
	act(b2, v, "pull_together")
	ok(v.is_up() and v.battered and v.health == 0, "4: up, Battered, 0 Health")
	used_exactly(b2, 0, 2)
	var b3 := battle()
	var w := fighter(b3, 0, Vector2(18, 30), {"skills": ["second_wind"]})
	fighter(b3, 1, Vector2(18, 4))
	w.state = "down"
	go(b3)
	b3.dice.force([2])
	act(b3, w, "pull_together")
	ok(w.is_up(), "Second wind: 2+")

func test_tend_and_the_medkit() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 30))
	var f := fighter(b, 0, Vector2(19, 30))
	fighter(b, 1, Vector2(18, 4))
	f.state = "down"
	f.health = 0
	go(b)
	act(b, u, "tend", {"target": f})
	ok(f.is_up() and f.battered and f.health == 0, "up, Battered, 0 Health")
	ok(u.activated, "Tend is big")
	var b2 := battle()
	var m := fighter(b2, 0, Vector2(18, 30), {"gear": ["medkit"]})
	var g := fighter(b2, 0, Vector2(19, 30))
	fighter(b2, 1, Vector2(18, 4))
	g.state = "down"
	g.health = 0
	g.battered = true
	go(b2)
	act(b2, m, "tend", {"target": g})
	ok(g.is_up() and not g.battered and g.health == 1, "Medkit: 1 Health, not Battered")
	eq(b2.dice.rolled, 0, "no dice")

func test_finish_takes_a_down_enemy_out() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 20))
	var e := fighter(b, 1, Vector2(18, 19))
	fighter(b, 1, Vector2(30, 4))
	e.state = "down"
	go(b)
	ok(act(b, u, "fight", {"target": e}).has("error"), "a Down enemy is not fought")
	act(b, u, "finish", {"target": e})
	eq(e.state, "out", "Out")
	ok(e.removed, "off the table")
	ok(u.outs_caused.has(e.id), "counted for the campaign")
	eq(b.dice.rolled, 0, "no dice")

func test_reload_a_jammed_weapon() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 30), {"weapons": ["pistol"]})
	var e := fighter(b, 1, Vector2(18, 22))
	u.weapons[0].jammed = true
	go(b)
	ok(act(b, u, "shoot", {"weapon": "pistol", "target": e}).has("error"), "a jammed weapon won't fire")
	act(b, u, "reload")
	ok(not u.weapons[0].jammed, "ready again")
	eq(u.actions, 1, "quick")
	var b2 := battle()
	var g := fighter(b2, 0, Vector2(18, 30), {"weapons": ["pistol"], "skills": ["gun_care"]})
	fighter(b2, 1, Vector2(18, 22))
	g.weapons[0].jammed = true
	go(b2)
	act(b2, g, "reload")
	eq(g.actions, 2, "Gun care: the first Reload is free")

func test_close_in_and_locked_fighters() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 20), {"weapons": ["pistol"]})
	var e := fighter(b, 1, Vector2(18, 17.5))
	go(b)
	act(b, u, "close_in", {"target": e})
	ok(rules(b).in_contact(b, u, e), "in base contact")
	ok(rules(b).is_locked(b, u), "Locked")
	var r := act(b, u, "move", {"dest": Vector2(18, 30)})
	ok(str(r.get("error", "")).contains("Locked"), "a Locked fighter can't Move")
	r = act(b, u, "shoot", {"weapon": "pistol", "target": e})
	ok(r.has("error"), "nor Shoot")
	var far := fighter(b, 1, Vector2(30, 10))
	ok(rules(b).check(b, u, "close_in", {"target": far}) != "", "Close in reaches 2\" only")
	eq(b.dice.rolled, 0, "no dice")

func test_an_arriving_fighter_enters_at_its_edge() -> void:
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 30))
	fighter(b, 1, Vector2(18, 4))
	u.deployed = false
	u.arriving = true
	go(b)
	ok(rules(b).is_ready(b, u), "ready to come on")
	var r := act(b, u, "move", {"dest": Vector2(18, 20)})
	ok(str(r.get("error", "")).contains("Enter"), "must Enter first")
	r = act(b, u, "enter", {"at": Vector2(18, 30)})
	ok(r.has("error"), "not touching the gang's edge")
	r = act(b, u, "enter", {"at": Vector2(18, 35.5)})
	ok(not r.has("error"), "entered: %s" % str(r))
	ok(u.deployed and not u.arriving, "on the table")
	act(b, u, "move", {"dest": Vector2(18, 20)})
	near(u.pos.y, 30.5, "then a move")
	ok(u.activated, "Enter is quick")

func test_the_computer_ends_when_rattled_again_after_a_rally() -> void:
	# Found by a balance run: rallied, then Rattled again in the same activation (a friend
	# went Out to its own shot); a second Rally is not allowed, so it ends.
	var b := battle()
	var u := fighter(b, 0, Vector2(18, 10))
	fighter(b, 1, Vector2(18, 30))
	go(b)
	u.acting = true
	u.actions = 2
	u.free_used = ["rally"]
	u.rattled = true
	b.state["current"] = u.id
	eq(TurfAI.choose(b, u).action, "end", "it ends the activation")
	ok(rules(b).check(b, u, "rally", {}) != "", "the rules refuse a second Rally")
