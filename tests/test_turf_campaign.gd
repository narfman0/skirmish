## The Turf campaign (docs/turf_rules.md, section 14): challenges, what becomes of the
## fighters after a battle (Down at the end, lasting harm, captives), stakes, pay,
## experience and standing; downtime tasks, income, advancement, promotion, a new Boss,
## ransoms and the market; saving and loading between steps. Campaign dice are forced.
extends TTTest

func _camp(n: int = 2) -> Dictionary:
	var ids: Array = ["bruisers", "swifts", "mob", "shades"].slice(0, n)
	var c := TurfCampaign.start(ids, {"seed": 4, "cycles": 3})
	# No Doc, so lasting-harm rolls carry no bonus.
	for g in c.gangs:
		for e in (g.fighters as Array).duplicate():
			if e.type == "doc":
				g.fighters.erase(e)
	return c

func _force(c: Dictionary, rolls: Array) -> void:
	var d := TTPlain.dice_from(c.dice)
	d.forced.clear()
	d.force(rolls)
	c["dice"] = TTPlain.dice_data(d)

func _left(c: Dictionary) -> int:
	return (c.dice.forced as Array).size()

## A made-up battle result: side 0 is gang 0 (the winner), side 1 gang 1.
func _result(c: Dictionary, f0: Dictionary, f1: Dictionary, winner: int = 0, stake: Dictionary = {}) -> void:
	c["pending"] = [{"challenger": 0, "other": 1, "stake": stake, "scenario": "scrap", "table": "yard", "seed": 1,
		"result": {"winner": winner, "rounds": 5, "refused": 0, "sides": [
			{"gang": 0, "fighters": f0, "outs": 1, "quit": false, "value": 800},
			{"gang": 1, "fighters": f1, "outs": 0, "quit": false, "value": 900}]}}]
	c["phase"] = "aftermath"

func _fr(state: String = "up", downs := 0, outs := 0, work := 0) -> Dictionary:
	return {"state": state, "took_part": true, "downs": downs, "outs": outs, "work": work, "left_down": state == "down"}

func test_start_gangs_funds_and_holdings() -> void:
	var c := _camp(4)
	eq(c.gangs.size(), 4, "four gangs")
	eq((c.unclaimed as Array).size(), 12, "three unclaimed holdings a gang")
	for g in c.gangs:
		eq(int(g.funds), 1000 - TurfGang.cost(g), "%s keeps what it did not spend" % g.name)
		eq(TurfGang.check(g, 1000), [], "%s is legal" % g.name)

func test_challenges_pair_the_gangs_and_a_bye_is_paid() -> void:
	var c := TurfCampaign.start(["bruisers", "swifts", "mob"], {"seed": 4})
	var before: Array = c.gangs.map(func(g): return int(g.funds))
	var r := TurfCampaign.challenges(c)
	eq((c.pending as Array).size(), 1, "three gangs: one battle")
	ok(int(r.bye) >= 0, "one sits out")
	eq(int(c.gangs[int(r.bye)].funds), int(before[int(r.bye)]) + TurfCampaign.BYE_PAY, "and is paid 20")
	var p: Dictionary = c.pending[0]
	ok(TurfCampaign.SCENARIO_ROLL.has(p.scenario), "a scenario rolled")
	eq(p.stake.id, c.unclaimed[0].id, "the stake: an unclaimed holding")
	eq(c.phase, "battles", "on to the battles")

func test_aftermath_lasting_harm_dead_laid_up_hardened() -> void:
	var c := _camp()
	var g0: Dictionary = c.gangs[0]
	var g1: Dictionary = c.gangs[1]
	var a: Dictionary = g0.fighters[1]
	var b: Dictionary = g0.fighters[2]
	var x: Dictionary = g1.fighters[1]
	var y: Dictionary = g1.fighters[2]
	var z: Dictionary = g1.fighters[3]
	var f0 := {a.uid: _fr("out"), b.uid: _fr("up", 1, 1)}
	var f1 := {x.uid: _fr("out"), y.uid: _fr("out"), z.uid: _fr("down")}
	_result(c, f0, f1, 0, c.unclaimed[0])
	# Sorted by id within a side. Gang 0: a Out: 6 (+1 XP). Gang 1: x Out: 1 dead; y Out: 3
	# laid up, captive roll 5; z Down at the end: 2 counts as Out, harm 2, then 4: Bad ribs,
	# captive roll 6.
	var order0: Array = [a.uid, b.uid]
	order0.sort()
	var rolls: Array = []
	for uid in order0:
		if uid == a.uid:
			rolls.append(6)
	var order1: Array = [x.uid, y.uid, z.uid]
	order1.sort()
	for uid in order1:
		if uid == x.uid:
			rolls.append(1)
		elif uid == y.uid:
			rolls.append_array([3, 5])
		else:
			rolls.append_array([2, 2, 4, 6])
	_force(c, rolls)
	var a_xp := int(a.xp)
	TurfCampaign.aftermath(c)
	eq(_left(c), 0, "every forced die used")
	eq(int(a.xp), a_xp + 1 + 1 + 1, "Hardened +1, took part +1, won +1")
	eq(int(b.xp), 1 + 1 + 2 + 1, "took part, a Down, an Out (2), won")
	ok(not g1.fighters.has(x), "dead: off the roster")
	ok(y.laid_up, "laid up")
	eq(int(y.captive), -1, "a 5: not captured")
	eq(int(z.harm.get("body", 0)), 1, "Bad ribs")
	eq(int(z.captive), 0, "a 6: captured by the winner")
	eq(int(g0.standing), 3, "a win: 3")
	eq(int(g1.losses), 1, "a loss")
	ok((g0.holdings as Array).size() == 1, "the stake to the winner")
	eq(c.phase, "downtime", "on to downtime")

func test_pay_and_the_underdog() -> void:
	var c := _camp()
	var f0 := {}
	var f1 := {}
	_result(c, f0, f1, 0)
	var before0 := int(c.gangs[0].funds)
	var before1 := int(c.gangs[1].funds)
	TurfCampaign.aftermath(c)
	eq(int(c.gangs[0].funds) - before0, 30 + 10 + 40 + 10, "30, an Out, the win, a tenth of the 100 difference")
	eq(int(c.gangs[1].funds) - before1, 30, "the loser: 30")

func test_advance_costs_and_options() -> void:
	var c := _camp()
	var g: Dictionary = c.gangs[0]
	var e: Dictionary = {}
	for f in g.fighters:
		if f.type == "bruiser":
			e = f
			break
	eq(TurfCampaign.advance_cost(e), 6, "the first: 6")
	e["advances"] = 2
	eq(TurfCampaign.advance_cost(e), 10, "the third: 10")
	var opts := TurfCampaign.advance_options(c, 0, e)
	var kinds := {}
	for o in opts:
		kinds[o.kind] = true
	ok(kinds.has("stat") and kinds.has("skill") and kinds.has("random"), "stats, chosen and random skills")
	for o in opts:
		if o.kind == "random":
			eq(int(o.cost), 8, "a random skill costs 2 less")
	e["adv"] = {"fight": 2}
	for o in TurfCampaign.advance_options(c, 0, e):
		ok(not (o.kind == "stat" and o.stat == "fight"), "a stat twice at most")
	e["xp"] = 10
	e["advances"] = 2
	var d := TTDice.new(1)
	d.force([5, 2])
	var fam: String = TurfGang.type_of(g, e).secondary[0]
	var got := TurfCampaign.take_advance(c, 0, e, {"kind": "random", "family": fam, "cost": 8}, d)
	eq(got, TurfData.base().family_skills(fam)[1], "a 5 rolls again, a 2 is the second skill")
	eq(int(e.xp), 2, "8 spent")
	eq(int(e.advances), 3, "counted")

func test_downtime_promotes_a_greenhorn_and_finds_a_new_boss() -> void:
	var c := _camp()
	var g: Dictionary = c.gangs[0]
	var green := {}
	for e in g.fighters:
		if TurfGang.type_of(g, e).role == "greenhorn":
			green = e
	if green.is_empty():
		green = {"uid": "0-gx", "type": "lug", "name": "Lug", "gear": [], "skills": [], "adv": {}, "harm": {}}
		TurfCampaign._fresh(green)
		g.fighters.append(green)
	green["xp_total"] = 6
	green["xp"] = 0
	var boss := {}
	for e in g.fighters:
		if TurfGang.type_of(g, e).role == "boss":
			boss = e
	g.fighters.erase(boss)
	c["phase"] = "downtime"
	TurfCampaign.downtime(c)
	eq(green.type, "bruiser", "6 XP: a Greenhorn becomes Crew")
	var bosses := 0
	for e in g.fighters:
		if TurfGang.type_of(g, e).role == "boss":
			bosses += 1
	eq(bosses, 1, "someone steps up to lead")
	eq(int(c.cycle), 1, "the cycle is over")

func test_ransom_or_sold() -> void:
	var c := _camp()
	var g1: Dictionary = c.gangs[1]
	var e: Dictionary = g1.fighters[2]
	e["captive"] = 0
	var ransom := int(TurfGang.fighter_cost(g1, e) / 2.0 / 5.0) * 5
	g1["funds"] = 0
	c["phase"] = "downtime"
	var r := TurfCampaign.downtime(c)
	ok(not g1.fighters.has(e), "no money: sold off")
	ok(ransom > 0 and "%s of %s is sold off" % [e.name, g1.name] in r.notes, "noted: %s" % str(r.notes))

func test_saving_between_every_step_changes_nothing() -> void:
	var a := _camp(2)
	var b := _camp(2)
	for i in 4:
		a = TurfCampaign.load_text(TurfCampaign.save(a))
		TurfCampaign.step(a)
		TurfCampaign.step(b)
		eq(TurfCampaign.save(a), TurfCampaign.save(b), "the same after step %d" % (i + 1))
	eq(int(a.cycle), 1, "a whole cycle")

func test_selling_and_letting_go() -> void:
	var c := _camp()
	var g: Dictionary = c.gangs[0]
	var e: Dictionary = {}
	for f in g.fighters:
		if not (f.gear as Array).is_empty():
			e = f
			break
	var item: String = e.gear[0]
	var before := int(g.funds)
	eq(TurfCampaign.sell(c, 0, e, item), "", "sold")
	eq(int(g.funds) - before, int(int(TurfData.base().item(item).cost) / 2.0 / 5.0) * 5, "half, rounded down to 5")
	ok(TurfCampaign.sell(c, 0, e, "maul") != "" or (e.gear as Array).has("maul"), "only what is carried")
	var n := (g.fighters as Array).size()
	eq(TurfCampaign.release(c, 0, e.uid), "", "let go")
	eq((g.fighters as Array).size(), n - 1, "one fewer")

func test_a_persons_tasks_are_used() -> void:
	var c := _camp()
	var g: Dictionary = c.gangs[1]
	var e: Dictionary = g.fighters[0]
	var tasks := {}
	for f in g.fighters:
		tasks[f.uid] = {"kind": "trade"} if f == e else {"kind": "train"}
	g["tasks"] = tasks
	var rest := {}
	for f in c.gangs[0].fighters:
		rest[f.uid] = {"kind": "train"}
	c.gangs[0]["tasks"] = rest
	var xp := {}
	for f in g.fighters:
		xp[f.uid] = int(f.xp)
	c["phase"] = "downtime"
	_force(c, [5])
	TurfCampaign.downtime(c)
	eq(int(g.find), 5, "the one trader rolled 5: the find")
	for f in g.fighters:
		if f != e and int(f.advances) == 0:
			ok(int(f.xp) >= int(xp[f.uid]) + 1 or int(f.advances) > 0, "%s trained" % f.name)
	ok(not g.has("tasks"), "the choices are used up")
