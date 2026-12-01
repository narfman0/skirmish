## Gang building (docs/turf_rules.md, section 13): costs, stat lines, every rule's reason,
## and random legal gangs for every gang at several budgets.
extends TTTest

func _e(uid: String, type: String, gear: Array = []) -> Dictionary:
	return {"uid": uid, "type": type, "name": uid, "gear": gear, "skills": [], "adv": {}, "harm": {}}

func _base() -> Dictionary:
	return {"gang": "bruisers", "fighters": [_e("a", "bruiser_boss", ["club", "pistol"]), _e("b", "bruiser"), _e("c", "bruiser"), _e("d", "lug")]}

func test_a_legal_gang_and_its_cost() -> void:
	var r := _base()
	eq(TurfGang.check(r, 800), [], "legal")
	var d := TurfData.base()
	var boss := int(d.fighter_type("bruisers", "bruiser_boss").cost)
	var crew := int(d.fighter_type("bruisers", "bruiser").cost)
	var lug := int(d.fighter_type("bruisers", "lug").cost)
	eq(TurfGang.fighter_cost(r, r.fighters[0]), boss + 10 + 10, "type and gear (Club 10, Pistol 10)")
	eq(TurfGang.cost(r), boss + 20 + crew * 2 + lug, "the whole gang")

func test_every_rule_gives_its_reason() -> void:
	var r := _base()
	r.fighters.append(_e("e", "bruiser_boss"))
	ok(_has(TurfGang.check(r), "exactly one Boss"), "two bosses")
	r = _base()
	r.fighters.pop_front()
	ok(_has(TurfGang.check(r), "exactly one Boss"), "no boss")
	r = _base()
	for i in 3:
		r.fighters.append(_e("s%d" % i, "heavy"))
	ok(_has(TurfGang.check(r), "3 Second"), "three Seconds")
	r = _base()
	for i in 3:
		r.fighters.append(_e("g%d" % i, "lug"))
	ok(_has(TurfGang.check(r), "at most half"), "4 Greenhorns of 7")
	r = _base()
	r.fighters[1].gear = ["long_rifle"]
	ok(_has(TurfGang.check(r), "armoury"), "not in the armoury")
	r = _base()
	r.fighters[3].gear = ["shotgun"]
	ok(_has(TurfGang.check(r), "may not take"), "a Lug may not take long arms")
	r = _base()
	r.fighters[0].gear = ["club", "pistol", "shotgun", "knife"]
	ok(_has(TurfGang.check(r), "4 weapons"), "four weapons")
	r = _base()
	r.fighters[0].gear = ["padded_coat", "plate_vest"]
	ok(_has(TurfGang.check(r), "more than one armour"), "two armours")
	r = _base()
	r.fighters[0].gear = ["club", "club"]
	ok(_has(TurfGang.check(r), "two of"), "the same item twice")
	ok(_has(TurfGang.check(_base(), 200), "over the budget"), "over budget")
	r = _base()
	r.fighters.pop_back()
	ok(_has(TurfGang.check(r), "between 4 and 15"), "too few")
	r = _base()
	for i in 2:
		r.fighters.append(_e("p%d" % i, "smasher"))
	r.fighters.append(_e("h", "heavy"))
	r.fighters.pop_back()
	r.fighters.append(_e("h2", "heavy"))
	r.fighters.append(_e("h3", "heavy"))
	ok(_has(TurfGang.check(r), "fewer Crew and Greenhorn"), "more leaders than rank and file")
	r = _base()
	r.fighters.append({"uid": "o", "type": "drifter", "name": "o", "gear": ["knife"]})
	ok(_has(TurfGang.check(r), "own kit"), "outsiders buy nothing")
	r = _base()
	r.fighters[1].uid = "a"
	ok(_has(TurfGang.check(r), "share the id"), "two ids alike")

func _has(why: Array, part: String) -> bool:
	for w in why:
		if str(w).contains(part):
			return true
	return false

func test_stats_with_advances_harm_and_full_plate() -> void:
	var r := {"gang": "bulwarks", "fighters": [{"uid": "a", "type": "bulwark", "gear": ["full_plate"],
		"adv": {"aim": 1, "body": 1}, "harm": {"move": 1, "nerve": 1}}]}
	var s := TurfGang.stats_of(r, r.fighters[0])
	eq(s.move, 2, "4 - 1 harm - 1 Full plate")
	eq(s.aim, 3, "4+ one better")
	eq(s.body, 4, "+1")
	eq(s.nerve, 5, "4+ one worse")
	var f := TurfGang.build_fighter(r, r.fighters[0], 0)
	eq(f.armour, 4, "Full plate 4+")
	ok(f.has_skill("shield_wall"), "the gang's own skill")

func test_random_gangs_are_legal_for_every_gang_and_budget() -> void:
	var d := TurfData.base()
	for g in d.list("gangs"):
		for budget in [500, 800, 1000, 1500]:
			for s in 4:
				var r := TurfGang.random(g.id, budget, TTDice.new(s * 31 + budget))
				var why := TurfGang.check(r, budget)
				eq(why, [], "%s at %d, seed %d" % [g.id, budget, s])
				ok(TurfGang.cost(r) <= budget, "within budget")
				ok(TurfGang.cost(r) >= budget * 0.75, "%s at %d spends most of it (%d)" % [g.id, budget, TurfGang.cost(r)])
