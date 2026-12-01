## A Turf campaign (docs/turf_rules.md, section 14) as plain JSON-safe data, played in steps
## so it can be saved and loaded between any two of them:
##   "challenges"  pair the gangs, pick stakes, roll scenarios, draw tables and seeds
##   "battles"     one battle at a time (begin_battle / finish_battle, or play_battle)
##   "aftermath"   Down at the end, lasting harm, captives, stakes, pay, experience, standing
##   "downtime"    ransoms, tasks, income and upkeep, advancement, the market (the
##                 computer's for its gangs; a person's gang advances and shops on screen,
##                 with take_advance, buy, sell, recruit and release, before the next
##                 challenges)
## Every roll goes through the campaign's own dice (saved in it); each battle has its own seed.
##
## c = {"version", "seed", "dice", "cycle", "cycles", "phase", "packs", "gangs": [gang],
##      "unclaimed": [holding], "pending": [battle], "next": int, "log": [...], "over",
##      "winner", "uid": int}
## gang = a roster (TurfGang) + {"funds", "holdings": [holding], "standing", "wins",
##      "draws", "losses", "human": bool, "find": int}
## holding = {"id", "kind"}; a roster entry adds "xp", "xp_total", "advances", "laid_up",
##      "captive" (the captor's gang index, or -1).
class_name TurfCampaign
extends RefCounted

const VERSION := 1
const HOLDINGS_PER_GANG := 3
const BYE_PAY := 20
const PAY_BASE := 30
const PAY_PER_OUT := 10
const PAY_WIN := 40
const HEALER := 20
const ADVANCE_BASE := 6
const ADVANCE_STEP := 2
const RANDOM_SKILL_DISCOUNT := 2
const PROMOTE_XP := 6
const STAT_LIMITS := {"move": 7, "aim": 2, "fight": 2, "body": 5, "health": 3, "nerve": 2}
const STAT_MOST := 2
const SCENARIO_ROLL := ["scrap", "grab", "hold", "raid", "night_run", "ambush"]

static func _data(c: Dictionary) -> TurfData:
	return TurfData.load_packs(c.get("packs", []))

static func _dice(c: Dictionary) -> TTDice:
	return TTPlain.dice_from(c.dice)

static func _keep(c: Dictionary, d: TTDice) -> void:
	c["dice"] = TTPlain.dice_data(d)

static func save(c: Dictionary) -> String:
	return JSON.stringify(TTPlain.plain(c, false))

static func load_text(text: String) -> Dictionary:
	var p: Variant = JSON.parse_string(text)
	return TTPlain.unplain(p) if p is Dictionary else {}

## A new campaign: each gang id gets a random legal roster from budget (or pass rosters in
## opts "rosters"); three unclaimed holdings per gang. opts: "seed", "cycles", "packs",
## "budget", "humans" ([bool]).
static func start(gang_ids: Array, opts: Dictionary = {}) -> Dictionary:
	var seed_value := int(opts.get("seed", 1))
	var d := TTDice.new(seed_value)
	var c := {"version": VERSION, "seed": seed_value, "cycle": 0, "cycles": int(opts.get("cycles", 6)),
		"phase": "challenges", "packs": opts.get("packs", []), "gangs": [], "unclaimed": [], "pending": [],
		"next": 0, "log": [], "over": false, "winner": -1, "uid": 0}
	var data := _data(c)
	var budget := int(opts.get("budget", TurfGang.CAMPAIGN_BUDGET))
	var given: Array = opts.get("rosters", [])
	var humans: Array = opts.get("humans", [])
	for i in gang_ids.size():
		var r: Dictionary = given[i] if i < given.size() else TurfGang.random(str(gang_ids[i]), budget, d, data)
		r = r.duplicate(true)
		r["funds"] = budget - TurfGang.cost(r, data)
		r["holdings"] = []
		r["standing"] = 0
		r["wins"] = 0
		r["draws"] = 0
		r["losses"] = 0
		r["human"] = bool(humans[i]) if i < humans.size() else false
		r["find"] = 0
		for e in r.fighters:
			_fresh(e)
			e["uid"] = "%d-%s" % [i, e.uid]
		c.gangs.append(r)
	var kinds: Array = data.list("holdings").map(func(h): return h.id)
	for k in gang_ids.size() * HOLDINGS_PER_GANG:
		c.uid = int(c.uid) + 1
		c.unclaimed.append({"id": "h%d" % c.uid, "kind": d.pick(kinds)})
	_keep(c, d)
	return c

static func _fresh(e: Dictionary) -> void:
	for k in ["xp", "xp_total", "advances"]:
		if not e.has(k):
			e[k] = 0
	if not e.has("laid_up"):
		e["laid_up"] = false
	if not e.has("captive"):
		e["captive"] = -1
	for k in ["adv", "harm"]:
		if not e.has(k):
			e[k] = {}
	if not e.has("skills"):
		e["skills"] = []

## Takes one step (see the header). Returns what happened, for a log.
static func step(c: Dictionary) -> Dictionary:
	if bool(c.over):
		return {"over": true}
	match str(c.phase):
		"challenges":
			return challenges(c)
		"battles":
			return play_battle(c)
		"aftermath":
			return aftermath(c)
		"downtime":
			return downtime(c)
	return {"error": "unknown phase %s" % str(c.phase)}

## A whole cycle, every step.
static func cycle(c: Dictionary) -> Array:
	var out: Array = []
	var start_cycle := int(c.cycle)
	var guard := 0
	while not bool(c.over) and int(c.cycle) == start_cycle and guard < 100:
		guard += 1
		out.append(step(c))
	return out

# ── Challenges ───────────────────────────────────────────────────────────────

static func challenges(c: Dictionary) -> Dictionary:
	var d := _dice(c)
	var order: Array = []
	for i in c.gangs.size():
		order.append([int(c.gangs[i].standing), d.d6(), i])
	order.sort_custom(func(x, y): return x[0] > y[0] or (x[0] == y[0] and x[1] > y[1]) or (x[0] == y[0] and x[1] == y[1] and x[2] < y[2]))
	var pending: Array = []
	var bye := -1
	var i := 0
	while i < order.size():
		if i + 1 >= order.size():
			bye = order[i][2]
			c.gangs[bye].funds = int(c.gangs[bye].funds) + BYE_PAY
			break
		var a: int = order[i][2]
		var b: int = order[i + 1][2]
		var ch := b
		if int(c.gangs[a].standing) < int(c.gangs[b].standing):
			ch = a
		elif int(c.gangs[a].standing) == int(c.gangs[b].standing):
			ch = a if d.d6() >= 4 else b
		var other := a if ch == b else b
		var stake := {}
		if not (c.unclaimed as Array).is_empty():
			stake = c.unclaimed[0]
		elif not (c.gangs[other].holdings as Array).is_empty():
			stake = c.gangs[other].holdings[0]
		var sc: String = SCENARIO_ROLL[d.d6() - 1]
		var table: String = d.pick(TurfMatch.table_names())
		var seed_value := d.rng.randi_range(1, 1 << 30)
		pending.append({"challenger": ch, "other": other, "stake": stake, "scenario": sc, "table": table, "seed": seed_value})
		i += 2
	c["pending"] = pending
	c["next"] = 0
	c["phase"] = "battles" if not pending.is_empty() else "downtime"
	_keep(c, d)
	var out := {"step": "challenges", "cycle": c.cycle, "battles": pending.size(), "bye": bye}
	c.log.append(out)
	return out

# ── Battles ──────────────────────────────────────────────────────────────────

## The roster a gang takes into battle: fighters fit to fight (not laid up, not captive).
static func battle_roster(c: Dictionary, gi: int) -> Dictionary:
	var g: Dictionary = c.gangs[gi]
	var r := {"gang": g.gang, "name": g.name, "fighters": []}
	for e in g.fighters:
		if not bool(e.get("laid_up", false)) and int(e.get("captive", -1)) < 0:
			r.fighters.append(e.duplicate(true))
	return r

static func perks(c: Dictionary, gi: int) -> Array:
	var data := _data(c)
	var out: Array = []
	for h in c.gangs[gi].holdings:
		var p := str(data.holding(h.kind).get("perk", ""))
		if p != "" and not out.has(p):
			out.append(p)
	return out

## The next battle, set up for deployment (side 0 the challenger, who attacks). opts as
## TurfMatch.setup_match ("space", "humans", "crews").
static func begin_battle(c: Dictionary, opts: Dictionary = {}) -> TTBattle:
	var p: Dictionary = c.pending[int(c.next)]
	var gs: Array = [int(p.challenger), int(p.other)]
	var rosters: Array = [battle_roster(c, gs[0]), battle_roster(c, gs[1])]
	var o := opts.duplicate()
	o["table"] = p.table
	o["scenario"] = p.scenario
	o["attacker"] = 0
	o["packs"] = c.get("packs", [])
	o["perks"] = {0: perks(c, gs[0]), 1: perks(c, gs[1])}
	if not o.has("humans"):
		o["humans"] = [bool(c.gangs[gs[0]].get("human", false)), bool(c.gangs[gs[1]].get("human", false))]
	return TurfMatch.setup_match(rosters, 0, int(p.seed), o)

## Records how a battle went (for the aftermath) and moves on to the next.
static func finish_battle(c: Dictionary, b: TTBattle, refused: int = 0) -> Dictionary:
	var p: Dictionary = c.pending[int(c.next)]
	var gs: Array = [int(p.challenger), int(p.other)]
	var res := {"winner": -1, "sides": [], "rounds": b.round_no, "refused": refused}
	var w := b.rules.winner(b) if b.over else -1
	res["winner"] = gs[w] if w >= 0 else -1
	var quit: Array = b.state.get("quit", [])
	for s in 2:
		var fs := {}
		var outs := 0
		for u in b.units:
			var f := u as TurfFighter
			if f.side != s:
				continue
			var took := f.deployed or f.state != "up"
			outs += f.outs_caused.size()
			fs[f.uid] = {"state": f.state, "took_part": took, "downs": f.downs_caused.size(), "outs": f.outs_caused.size(),
				"work": f.work_scored, "left_down": f.state == "down"}
		res.sides.append({"gang": gs[s], "fighters": fs, "outs": outs, "quit": quit.has(s),
			"value": TurfGang.cost(battle_roster(c, gs[s]), _data(c))})
	p["result"] = res
	c["next"] = int(c.next) + 1
	if int(c.next) >= (c.pending as Array).size():
		c["phase"] = "aftermath"
	return {"step": "battle", "cycle": c.cycle, "winner": res.winner, "rounds": res.rounds, "scenario": p.scenario}

## Plays the next battle with the computer on both sides.
static func play_battle(c: Dictionary) -> Dictionary:
	var b := begin_battle(c)
	var refused := TurfMatch.play(b)
	var out := finish_battle(c, b, refused)
	out["refused"] = refused
	c.log.append(out)
	return out

# ── After the battle ─────────────────────────────────────────────────────────

static func _entry(g: Dictionary, uid: String) -> Dictionary:
	for e in g.fighters:
		if e.uid == uid:
			return e
	return {}

static func aftermath(c: Dictionary) -> Dictionary:
	var d := _dice(c)
	var data := _data(c)
	var notes: Array = []
	for p in c.pending:
		var res: Dictionary = p.get("result", {})
		if res.is_empty():
			continue
		var winner := int(res.winner)
		for side in res.sides:
			var gi := int(side.gang)
			var g: Dictionary = c.gangs[gi]
			var medic := 1 if perks(c, gi).has("clinic") or _has_doc(g, data) else 0
			# In id order: a save writes its keys sorted, so the dice must not follow any
			# other order.
			var uids: Array = (side.fighters as Dictionary).keys()
			uids.sort()
			for uid in uids:
				var fr: Dictionary = side.fighters[uid]
				var e := _entry(g, uid)
				if e.is_empty():
					continue
				var out := str(fr.state) == "out"
				# 1. Down at the end.
				if bool(fr.left_down):
					if bool(side.quit):
						out = true
					else:
						var r := d.d6()
						if r <= 2:
							out = true
				var dead := false
				if out:
					# 2. Lasting harm.
					var r := d.d6() + medic
					if r <= 1:
						dead = true
						notes.append("%s of %s is dead" % [e.name, g.name])
					elif r == 2:
						var h := d.d6()
						var stat: String = ["move", "aim", "fight", "body", "nerve", ""][h - 1]
						if stat != "":
							var hm: Dictionary = e.get("harm", {})
							hm[stat] = int(hm.get(stat, 0)) + 1
							e["harm"] = hm
						notes.append("%s: lasting harm (%s)" % [e.name, stat if stat != "" else "a scar"])
					elif r == 3:
						e["laid_up"] = true
					elif r >= 6:
						e["xp"] = int(e.xp) + 1
						e["xp_total"] = int(e.xp_total) + 1
					# 3. Captives.
					if not dead and winner >= 0 and winner != gi and d.d6() == 6:
						e["captive"] = winner
						notes.append("%s of %s is captured" % [e.name, g.name])
				if dead:
					g.fighters.erase(e)
					continue
				# 6. Experience.
				if bool(fr.took_part):
					var xp := 1 + int(fr.downs) + 2 * int(fr.outs) + int(fr.work) + (1 if winner == gi else 0)
					e["xp"] = int(e.xp) + xp
					e["xp_total"] = int(e.xp_total) + xp
			# 5. Pay.
			var pay := PAY_BASE + PAY_PER_OUT * int(side.outs) + (PAY_WIN if winner == gi else 0)
			for other in res.sides:
				if int(other.gang) != gi and int(other.value) > int(side.value):
					pay += int((int(other.value) - int(side.value)) / 10.0 / 5.0) * 5
			g.funds = int(g.funds) + pay
			# 7. Standing.
			if winner == gi:
				g.standing = int(g.standing) + 3
				g.wins = int(g.wins) + 1
			elif winner < 0:
				g.standing = int(g.standing) + 1
				g.draws = int(g.draws) + 1
			else:
				g.losses = int(g.losses) + 1
		# 4. The stake.
		if winner >= 0 and not (p.stake as Dictionary).is_empty():
			_take(c, winner, p.stake)
		# Fighters who were laid up before this battle and missed it are fit again.
		for side in res.sides:
			for e in c.gangs[int(side.gang)].fighters:
				if bool(e.get("laid_up", false)) and not (side.fighters as Dictionary).has(e.uid):
					e["laid_up"] = false
	c["phase"] = "downtime"
	_keep(c, d)
	var out := {"step": "aftermath", "cycle": c.cycle, "notes": notes}
	c.log.append(out)
	return out

static func _has_doc(g: Dictionary, data: TurfData) -> bool:
	for e in g.fighters:
		if str(e.type) == "doc" and not data.get_entry("outsiders", "doc").is_empty() and int(e.get("captive", -1)) < 0:
			return true
	return false

## The holding goes to gang gi from wherever it is.
static func _take(c: Dictionary, gi: int, h: Dictionary) -> void:
	for x in c.unclaimed:
		if x.id == h.id:
			c.unclaimed.erase(x)
			c.gangs[gi].holdings.append(x)
			return
	for k in c.gangs.size():
		for x in c.gangs[k].holdings:
			if x.id == h.id:
				if k == gi:
					return
				c.gangs[k].holdings.erase(x)
				c.gangs[gi].holdings.append(x)
				return

# ── Downtime ─────────────────────────────────────────────────────────────────

static func downtime(c: Dictionary) -> Dictionary:
	var d := _dice(c)
	var data := _data(c)
	var notes: Array = []
	# Captives: ransomed or sold.
	for gi in c.gangs.size():
		var g: Dictionary = c.gangs[gi]
		for e in g.fighters.duplicate():
			var captor := int(e.get("captive", -1))
			if captor < 0:
				continue
			var ransom := int(TurfGang.fighter_cost(g, e, data) / 2.0 / 5.0) * 5
			if int(g.funds) >= ransom and ransom <= 60:
				g.funds = int(g.funds) - ransom
				e["captive"] = -1
				notes.append("%s ransoms %s for %d" % [g.name, e.name, ransom])
			else:
				g.fighters.erase(e)
				notes.append("%s of %s is sold off" % [e.name, g.name])
			c.gangs[captor].funds = int(c.gangs[captor].funds) + ransom
	for gi in c.gangs.size():
		var nb := new_boss(c, gi)
		if nb != "":
			notes.append(nb)
	for gi in c.gangs.size():
		var g: Dictionary = c.gangs[gi]
		# A person's choices (gang "tasks": {uid: task}), else the computer's.
		var ai_tasks: Dictionary = g.get("tasks", {}) if not (g.get("tasks", {}) as Dictionary).is_empty() else ai_tasks_for(c, gi)
		g.erase("tasks")
		var find := 0
		var income := 0
		var gp := perks(c, gi)
		var task_ids: Array = ai_tasks.keys()
		task_ids.sort()
		for uid in task_ids:
			var e := _entry(g, uid)
			if e.is_empty():
				continue
			var task: Dictionary = ai_tasks[uid]
			match str(task.kind):
				"work":
					var h := data.holding(str(task.holding_kind))
					var inc: Dictionary = h.get("income", {})
					var v := int(inc.get("plus", 0))
					for k in int(inc.get("dice", 0)):
						v += d.d6() * int(inc.get("times", 1))
					income += v
				"trade":
					var r := d.d6() + (1 if gp.has("trade") else 0)
					find = maxi(find, r)
				"train":
					var n := 2 if gp.has("train") else 1
					e["xp"] = int(e.xp) + n
					e["xp_total"] = int(e.xp_total) + n
				"heal":
					if bool(e.get("laid_up", false)) and int(g.funds) >= HEALER:
						g.funds = int(g.funds) - HEALER
						e["laid_up"] = false
		g.find = find
		g.funds = int(g.funds) + income
		# Upkeep.
		for e in g.fighters.duplicate():
			var t := TurfGang.type_of(g, e, data)
			if str(t.get("role", "")) == "outsider":
				var up := int(t.get("upkeep", 0))
				if int(g.funds) >= up:
					g.funds = int(g.funds) - up
				else:
					g.fighters.erase(e)
					notes.append("%s leaves %s unpaid" % [e.name, g.name])
		# Advancement and promotion: the computer advances its own gangs' fighters; a
		# person's take their advances on the campaign screen.
		var person := bool(g.get("human", false))
		for e in g.fighters:
			if not person:
				ai_advance(c, gi, e, d)
			var t := TurfGang.type_of(g, e, data)
			if str(t.get("role", "")) == "greenhorn" and int(e.xp_total) >= PROMOTE_XP:
				var crew := data.type_for_role(str(g.gang), "crew")
				if not crew.is_empty():
					e["type"] = crew.id
					notes.append("%s becomes %s" % [e.name, crew.name])
		if not person:
			ai_market(c, gi)
	c["cycle"] = int(c.cycle) + 1
	c["phase"] = "challenges"
	c["pending"] = []
	if int(c.cycle) >= int(c.cycles):
		_finish(c)
	_keep(c, d)
	var out := {"step": "downtime", "cycle": int(c.cycle) - 1, "notes": notes}
	c.log.append(out)
	return out

## A gang whose Boss is gone: the Second with the most XP earned (else the fighter with the
## most, not an Outsider) takes the gang's Boss type, keeping everything else.
static func new_boss(c: Dictionary, gi: int) -> String:
	var g: Dictionary = c.gangs[gi]
	var data := _data(c)
	var best: Dictionary = {}
	var best_key: Array = []
	for e in g.fighters:
		var role := str(TurfGang.type_of(g, e, data).get("role", ""))
		if role == "boss":
			return ""
		if role == "outsider":
			continue
		var k: Array = [1 if role == "second" else 0, int(e.get("xp_total", 0)), str(e.uid)]
		if best.is_empty() or k > best_key:
			best = e
			best_key = k
	var boss := data.type_for_role(str(g.gang), "boss")
	if best.is_empty() or boss.is_empty():
		return ""
	best["type"] = boss.id
	var ok := TurfGang.allowed(g, boss, data)
	for gid in (best.get("gear", []) as Array).duplicate():
		if not ok.has(gid):
			best.gear.erase(gid)
			g.funds = int(g.funds) + int(int(data.item(gid).get("cost", 0)) / 2.0 / 5.0) * 5
	return "%s steps up to lead %s" % [best.name, g.name]

## The computer's tasks for a gang's fighters: {uid: {"kind", "holding_kind"}}. One worker a
## holding, one trader, the laid up see a healer when it is worth it, the rest train.
static func ai_tasks_for(c: Dictionary, gi: int) -> Dictionary:
	var g: Dictionary = c.gangs[gi]
	var data := _data(c)
	var out := {}
	var free: Array = []
	for e in g.fighters:
		if int(e.get("captive", -1)) >= 0:
			continue
		if bool(e.get("laid_up", false)):
			if int(g.funds) >= HEALER + 40 and TurfGang.fighter_cost(g, e, data) >= 60:
				out[e.uid] = {"kind": "heal"}
			continue
		free.append(e)
	free.sort_custom(func(x, y): return TurfGang.fighter_cost(g, x, data) < TurfGang.fighter_cost(g, y, data) or (TurfGang.fighter_cost(g, x, data) == TurfGang.fighter_cost(g, y, data) and str(x.uid) < str(y.uid)))
	var hi := 0
	var traded := false
	for e in free:
		if hi < (g.holdings as Array).size():
			out[e.uid] = {"kind": "work", "holding_kind": g.holdings[hi].kind}
			hi += 1
		elif not traded:
			out[e.uid] = {"kind": "trade"}
			traded = true
		else:
			out[e.uid] = {"kind": "train"}
	return out

static func advance_cost(e: Dictionary) -> int:
	return ADVANCE_BASE + ADVANCE_STEP * int(e.get("advances", 0))

## The advances a fighter could take now: [{"kind": "stat", "stat"} | {"kind": "skill",
## "skill"} | {"kind": "random", "family"}], with "cost".
static func advance_options(c: Dictionary, gi: int, e: Dictionary) -> Array:
	var g: Dictionary = c.gangs[gi]
	var data := _data(c)
	var t := TurfGang.type_of(g, e, data)
	var out: Array = []
	if str(t.get("role", "")) == "outsider":
		return out
	var cost := advance_cost(e)
	var s := TurfGang.stats_of(g, e, data)
	var adv: Dictionary = e.get("adv", {})
	for k in TurfData.STATS:
		if int(adv.get(k, 0)) >= STAT_MOST:
			continue
		var lim: int = STAT_LIMITS[k]
		var ok := int(s[k]) > lim if k in ["aim", "fight", "nerve"] else int(s[k]) < lim
		if ok:
			out.append({"kind": "stat", "stat": k, "cost": cost})
	var known: Array = (t.get("skills", []) as Array) + (e.get("skills", []) as Array)
	for fam in t.get("primary", []):
		for sk in data.family_skills(fam):
			if not known.has(sk):
				out.append({"kind": "skill", "skill": sk, "cost": cost})
	for fam in t.get("secondary", []):
		var left := false
		for sk in data.family_skills(fam):
			if not known.has(sk):
				left = true
		if left:
			out.append({"kind": "random", "family": fam, "cost": cost - RANDOM_SKILL_DISCOUNT})
	return out

## Takes an advance (one of advance_options). The random skill rolls the campaign dice.
static func take_advance(c: Dictionary, gi: int, e: Dictionary, opt: Dictionary, d: TTDice) -> String:
	if int(e.xp) < int(opt.cost):
		return ""
	var data := _data(c)
	e["xp"] = int(e.xp) - int(opt.cost)
	e["advances"] = int(e.get("advances", 0)) + 1
	match str(opt.kind):
		"stat":
			var adv: Dictionary = e.get("adv", {})
			adv[opt.stat] = int(adv.get(opt.stat, 0)) + 1
			e["adv"] = adv
			return str(opt.stat)
		"skill":
			e.skills.append(opt.skill)
			return str(opt.skill)
		"random":
			var list := data.family_skills(str(opt.family))
			var known: Array = (TurfGang.type_of(c.gangs[gi], e, data).get("skills", []) as Array) + (e.skills as Array)
			for k in 30:
				var r := d.d6()
				if r > list.size() or r > 4:
					continue
				if not known.has(list[r - 1]):
					e.skills.append(list[r - 1])
					return str(list[r - 1])
			for sk in list:
				if not known.has(sk):
					e.skills.append(sk)
					return str(sk)
	return ""

## The computer's advances: a skill from the first primary family it can, every other one a
## stat it uses (Aim for shooters, Fight for brawlers, else Health), while XP lasts.
static func ai_advance(c: Dictionary, gi: int, e: Dictionary, d: TTDice) -> void:
	var data := _data(c)
	var guard := 0
	while guard < 6:
		guard += 1
		var opts := advance_options(c, gi, e)
		if opts.is_empty():
			return
		var want := {}
		var shooter := false
		for gid in e.get("gear", []):
			if data.is_weapon(gid) and float(data.weapon(gid).get("long", 0)) > 6.0:
				shooter = true
		var prefer: Array = ["aim", "health", "nerve"] if shooter else ["fight", "health", "body"]
		if int(e.get("advances", 0)) % 2 == 0:
			for o in opts:
				if o.kind == "skill":
					want = o
					break
		if want.is_empty():
			for st in prefer:
				for o in opts:
					if o.kind == "stat" and o.stat == st:
						want = o
						break
				if not want.is_empty():
					break
		if want.is_empty():
			want = opts[0]
		if int(e.xp) < int(want.cost):
			return
		take_advance(c, gi, e, want, d)

## Can the gang buy this item for this fighter now (armoury, categories, the find, money,
## the carrying limits)? "" or why not.
static func buy_check(c: Dictionary, gi: int, e: Dictionary, item: String) -> String:
	var g: Dictionary = c.gangs[gi]
	var data := _data(c)
	var it := data.item(item)
	if it.is_empty():
		return "no such item"
	if int(it.get("rarity", 0)) > int(g.get("find", 0)):
		return "%s is not to be found this time" % it.name
	if int(g.funds) < int(it.cost):
		return "not enough %s" % str(data.info.get("money", "money"))
	var trial: Dictionary = g.duplicate(true)
	for f in trial.fighters:
		if f.uid == e.uid:
			f.gear.append(item)
	var why := TurfGang.check(trial, 0, data)
	for w in why:
		if str(w).begins_with(str(e.name) + ":"):
			return str(w)
	return ""

static func buy(c: Dictionary, gi: int, e: Dictionary, item: String) -> String:
	var why := buy_check(c, gi, e, item)
	if why != "":
		return why
	c.gangs[gi].funds = int(c.gangs[gi].funds) - int(_data(c).item(item).cost)
	e.gear.append(item)
	return ""

## Sells an item a fighter carries for half its cost (rounded down to 5).
static func sell(c: Dictionary, gi: int, e: Dictionary, item: String) -> String:
	if not (e.get("gear", []) as Array).has(item):
		return "%s does not carry that" % str(e.get("name", "?"))
	e.gear.erase(item)
	c.gangs[gi].funds = int(c.gangs[gi].funds) + int(int(_data(c).item(item).get("cost", 0)) / 2.0 / 5.0) * 5
	return ""

## Lets a fighter go (and everything they carry).
static func release(c: Dictionary, gi: int, uid: String) -> String:
	var e := _entry(c.gangs[gi], uid)
	if e.is_empty():
		return "no fighter %s" % uid
	c.gangs[gi].fighters.erase(e)
	return ""

static func recruit(c: Dictionary, gi: int, type_id: String) -> Dictionary:
	var g: Dictionary = c.gangs[gi]
	var data := _data(c)
	var t := data.fighter_type(str(g.gang), type_id)
	if t.is_empty():
		return {"error": "no fighter type %s" % type_id}
	var price := int(t.cost)
	if perks(c, gi).has("recruit"):
		price = maxi(10, price - 10)
	if int(g.funds) < price:
		return {"error": "not enough money"}
	c.uid = int(c.uid) + 1
	var e := {"uid": "%d-r%d" % [gi, c.uid], "type": t.id, "name": "%s %d" % [t.name, c.uid], "gear": [], "skills": [], "adv": {}, "harm": {}}
	_fresh(e)
	var trial: Dictionary = g.duplicate(true)
	trial.fighters.append(e)
	var why := _new_problems(TurfGang.check(g, 0, data), TurfGang.check(trial, 0, data))
	if not why.is_empty():
		return {"error": why[0]}
	g.funds = int(g.funds) - price
	g.fighters.append(e)
	return {"entry": e}

## The computer's shopping: fill the gang back up to eight with its cheapest rank and file,
## give fighters without a ranged weapon or armour the best they can afford, then spend
## what is left above a small reserve (_ai_spend).
## Reasons in after that were not in before (losses may leave a gang outside the limits;
## recruiting and buying may not take it further outside). Counts in a reason are ignored.
static func _new_problems(before: Array, after: Array) -> Array:
	var old := {}
	var re := RegEx.create_from_string("[0-9]+")
	for w in before:
		old[re.sub(str(w), "#", true)] = true
	var out: Array = []
	for w in after:
		if not old.has(re.sub(str(w), "#", true)):
			out.append(w)
	return out

## Rule problems a campaign gang has that losses can't explain: gear and the Boss.
static func roster_problems(c: Dictionary, gi: int) -> Array:
	var out: Array = []
	for w in TurfGang.check(c.gangs[gi], 0, _data(c)):
		var t := str(w)
		if t.contains(":") or t.contains("exactly one"):
			out.append(t)
	return out

static func ai_market(c: Dictionary, gi: int) -> void:
	var g: Dictionary = c.gangs[gi]
	var data := _data(c)
	var guard := 0
	while (g.fighters as Array).size() < 8 and guard < 10:
		guard += 1
		var crew := data.type_for_role(str(g.gang), "crew")
		var res := recruit(c, gi, str(crew.get("id", "")))
		if res.has("error"):
			var green := data.type_for_role(str(g.gang), "greenhorn")
			res = recruit(c, gi, str(green.get("id", "")))
			if res.has("error"):
				break
	for e in g.fighters:
		if int(e.get("captive", -1)) >= 0 or int(g.funds) < 40:
			continue
		var has_ranged := false
		var has_armour := false
		for gid in e.gear:
			var it := data.item(gid)
			if data.is_weapon(gid) and float(it.get("long", 0)) > 0.0:
				has_ranged = true
			if str(it.get("cat", "")) == "armour":
				has_armour = true
		var t := TurfGang.type_of(g, e, data)
		var allowed := TurfGang.allowed(g, t, data)
		if not has_ranged:
			var best := ""
			for id in allowed:
				var it := data.item(id)
				if data.is_weapon(id) and float(it.get("long", 0)) > 0.0 and int(it.cost) <= int(g.funds) - 20:
					if best == "" or int(it.cost) > int(data.item(best).cost):
						best = id
			if best != "":
				buy(c, gi, e, best)
		if not has_armour:
			for id in allowed:
				if str(data.item(id).get("cat", "")) == "armour" and buy(c, gi, e, id) == "":
					break
	_ai_spend(c, gi)

## What money the computer keeps back between battles.
const AI_RESERVE := 30
const AI_MOST_FIGHTERS := 10

## The computer spends what it has above a small reserve: more rank and file up to ten
## fighters, then for its costliest fighters first the dearest item each may still carry
## (a better weapon, armour, kit), one item a fighter a downtime. Uses no dice.
static func _ai_spend(c: Dictionary, gi: int) -> void:
	var g: Dictionary = c.gangs[gi]
	var data := _data(c)
	var guard := 0
	while (g.fighters as Array).size() < AI_MOST_FIGHTERS and guard < 10:
		guard += 1
		var crew := data.type_for_role(str(g.gang), "crew")
		if int(g.funds) - int(crew.get("cost", 0)) < AI_RESERVE or recruit(c, gi, str(crew.get("id", ""))).has("error"):
			break
	var order: Array = (g.fighters as Array).filter(func(e): return int(e.get("captive", -1)) < 0 and not bool(e.get("laid_up", false)))
	order.sort_custom(func(x, y): return TurfGang.fighter_cost(g, x, data) > TurfGang.fighter_cost(g, y, data) or (TurfGang.fighter_cost(g, x, data) == TurfGang.fighter_cost(g, y, data) and str(x.uid) < str(y.uid)))
	for e in order:
		var t := TurfGang.type_of(g, e, data)
		if str(t.get("role", "")) == "outsider":
			continue
		var best := ""
		for id in TurfGang.allowed(g, t, data):
			var it := data.item(str(id))
			if (e.gear as Array).has(id) or int(g.funds) - int(it.get("cost", 0)) < AI_RESERVE:
				continue
			if buy_check(c, gi, e, str(id)) != "":
				continue
			if best == "" or int(it.cost) > int(data.item(best).cost):
				best = str(id)
		if best != "":
			buy(c, gi, e, best)

static func _finish(c: Dictionary) -> void:
	var best := -1
	var key: Array = []
	var data := _data(c)
	for i in c.gangs.size():
		var g: Dictionary = c.gangs[i]
		var k: Array = [int(g.standing), (g.holdings as Array).size(), TurfGang.cost(g, data)]
		if best < 0 or k > key:
			best = i
			key = k
	c["over"] = true
	c["winner"] = best
