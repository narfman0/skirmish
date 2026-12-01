## Gangs on paper: rosters, their cost, the gang-building rules with reasons, random legal
## gangs at a budget, and fighters built from roster entries.
##
## A roster is plain data:
##   {"gang": gang id, "name": text, "fighters": [entry, ...]} (a campaign adds more keys)
## An entry:
##   {"uid": "f1", "type": fighter type id, "name": text, "gear": [weapon and gear ids],
##    "skills": [skill ids learned], "adv": {stat: steps better}, "harm": {stat: steps worse},
##    "xp": int, "advances": int}
## Outsiders are entries whose type is an outsider id; their gear is the outsider's kit.
class_name TurfGang
extends RefCounted

const ONE_OFF_BUDGET := 800
const CAMPAIGN_BUDGET := 1000
const MIN_FIGHTERS := 4
const MAX_FIGHTERS := 15
const MAX_WEAPONS := 3
## role -> the most of it a gang may have (-1: any).
const ROLE_MAX := {"boss": 1, "second": 2, "specialist": 2, "crew": -1, "greenhorn": -1, "outsider": 2}

static func _data(d: TurfData) -> TurfData:
	return d if d != null else TurfData.base()

static func type_of(roster: Dictionary, e: Dictionary, data: TurfData = null) -> Dictionary:
	return _data(data).fighter_type(str(roster.get("gang", "")), str(e.get("type", "")))

static func is_outsider(roster: Dictionary, e: Dictionary, data: TurfData = null) -> bool:
	return str(type_of(roster, e, data).get("role", "")) == "outsider"

## What a fighter costs: the type and the gear bought (an outsider's kit is in the type's
## cost).
static func fighter_cost(roster: Dictionary, e: Dictionary, data: TurfData = null) -> int:
	var d := _data(data)
	var t := type_of(roster, e, d)
	var c := int(t.get("cost", 0))
	if str(t.get("role", "")) == "outsider":
		return c
	for g in e.get("gear", []):
		c += int(d.item(str(g)).get("cost", 0))
	return c

static func cost(roster: Dictionary, data: TurfData = null) -> int:
	var c := 0
	for e in roster.get("fighters", []):
		c += fighter_cost(roster, e, data)
	return c

## The gear a fighter carries: bought, or an outsider's kit.
static func gear_of(roster: Dictionary, e: Dictionary, data: TurfData = null) -> Array:
	var t := type_of(roster, e, data)
	if str(t.get("role", "")) == "outsider":
		return (t.get("kit", []) as Array).duplicate()
	return (e.get("gear", []) as Array).duplicate()

## Items a fighter of this type may buy in this gang: in the gang's armoury and of a
## category the type may take.
static func allowed(roster: Dictionary, t: Dictionary, data: TurfData = null) -> Array:
	var d := _data(data)
	var g := d.gang(str(roster.get("gang", "")))
	var out: Array = []
	if str(t.get("role", "")) == "outsider":
		return out
	for id in g.get("armoury", []):
		var it := d.item(str(id))
		if not it.is_empty() and (t.get("gear", []) as Array).has(it.get("cat", "")):
			out.append(id)
	return out

## Why the roster breaks the gang-building rules ([] when it does not). budget 0: no limit.
static func check(roster: Dictionary, budget: int = 0, data: TurfData = null) -> Array:
	var d := _data(data)
	var why: Array = []
	var g := d.gang(str(roster.get("gang", "")))
	if g.is_empty():
		return ["no gang called '%s'" % str(roster.get("gang", ""))]
	var fighters: Array = roster.get("fighters", [])
	var counts := {}
	for r in TurfData.ROLES:
		counts[r] = 0
	var uids := {}
	for e in fighters:
		var t := type_of(roster, e, d)
		var label := str(e.get("name", e.get("type", "?")))
		if t.is_empty():
			why.append("%s: no fighter type '%s' in %s" % [label, str(e.get("type", "")), g.name])
			continue
		if uids.has(str(e.get("uid", ""))):
			why.append("%s: two fighters share the id '%s'" % [label, str(e.get("uid", ""))])
		uids[str(e.get("uid", ""))] = true
		counts[t.role] = int(counts.get(t.role, 0)) + 1
		if t.role == "outsider":
			if not (e.get("gear", []) as Array).is_empty():
				why.append("%s: outsiders carry their own kit and buy nothing" % label)
			continue
		var ok := allowed(roster, t, d)
		var seen := {}
		var nweap := 0
		var narm := 0
		for gid in e.get("gear", []):
			var it := d.item(str(gid))
			if it.is_empty():
				why.append("%s: no item called '%s'" % [label, str(gid)])
				continue
			if seen.has(gid):
				why.append("%s: carries two of %s" % [label, it.name])
			seen[gid] = true
			if not ok.has(gid):
				if not (g.get("armoury", []) as Array).has(gid):
					why.append("%s: %s is not in the %s armoury" % [label, it.name, g.name])
				else:
					why.append("%s: a %s may not take %s" % [label, t.name, it.name])
			if d.is_weapon(str(gid)):
				nweap += 1
			elif str(it.get("cat", "")) == "armour":
				narm += 1
		if nweap > MAX_WEAPONS:
			why.append("%s: %d weapons (at most %d)" % [label, nweap, MAX_WEAPONS])
		if narm > 1:
			why.append("%s: more than one armour" % label)
	for r in ROLE_MAX:
		var most: int = ROLE_MAX[r]
		if most >= 0 and int(counts[r]) > most:
			why.append("%d %s (at most %d)" % [counts[r], d.role_name(r), most])
	if int(counts.boss) != 1:
		why.append("a gang needs exactly one %s (has %d)" % [d.role_name("boss"), counts.boss])
	var n := fighters.size()
	if n < MIN_FIGHTERS or n > MAX_FIGHTERS:
		why.append("%d fighters (between %d and %d)" % [n, MIN_FIGHTERS, MAX_FIGHTERS])
	if int(counts.greenhorn) > n / 2:
		why.append("%d %s in a gang of %d (at most half)" % [counts.greenhorn, d.role_name("greenhorn"), n])
	if int(counts.crew) + int(counts.greenhorn) < int(counts.boss) + int(counts.second) + int(counts.specialist):
		why.append("fewer %s and %s than leaders and specialists" % [d.role_name("crew"), d.role_name("greenhorn")])
	var c := cost(roster, d)
	if budget > 0 and c > budget:
		why.append("costs %d, over the budget of %d" % [c, budget])
	return why

## The stat line of a roster entry: its type's, with advances and lasting harm, and
## gear (Full plate's Move).
static func stats_of(roster: Dictionary, e: Dictionary, data: TurfData = null) -> Dictionary:
	var d := _data(data)
	var t := type_of(roster, e, d)
	var base: Dictionary = t.get("stats", {})
	var adv: Dictionary = e.get("adv", {})
	var harm: Dictionary = e.get("harm", {})
	var s := {}
	for k in TurfData.STATS:
		var v := int(base.get(k, 0))
		var delta := int(adv.get(k, 0)) - int(harm.get(k, 0))
		if k in ["aim", "fight", "nerve"]:
			s[k] = clampi(v - delta, 2, 6)
		else:
			s[k] = v + delta
	for g in gear_of(roster, e, d):
		s.move += int(d.item(str(g)).get("move", 0))
	s.move = maxi(2, s.move)
	s.body = maxi(2, s.body)
	s.health = maxi(1, s.health)
	return s

## A fighter for the table from a roster entry.
static func build_fighter(roster: Dictionary, e: Dictionary, side: int, data: TurfData = null) -> TurfFighter:
	var d := _data(data)
	var t := type_of(roster, e, d)
	var f := TurfFighter.new()
	f.uid = str(e.get("uid", ""))
	f.name = str(e.get("name", t.get("name", "fighter")))
	f.side = side
	f.gang_id = str(roster.get("gang", ""))
	f.type_id = str(e.get("type", ""))
	f.role = str(t.get("role", "crew"))
	f.cost = fighter_cost(roster, e, d)
	var s := stats_of(roster, e, d)
	f.move = s.move
	f.aim = s.aim
	f.fight = s.fight
	f.body = s.body
	f.health_max = s.health
	f.health = s.health
	f.nerve = s.nerve
	for g in gear_of(roster, e, d):
		var id := str(g)
		if d.is_weapon(id):
			f.weapons.append({"id": id, "jammed": false, "used": 0})
		else:
			f.gear.append(id)
			var arm := int(d.gear_item(id).get("armour", 0))
			if arm > 0 and (f.armour == 0 or arm < f.armour):
				f.armour = arm
	var sk: Array = []
	for x in t.get("skills", []):
		if not sk.has(x):
			sk.append(x)
	for x in e.get("skills", []):
		if not sk.has(x):
			sk.append(x)
	for x in d.gang(f.gang_id).get("traits", []):
		if not sk.has(x):
			sk.append(x)
	f.skills = sk
	return f

# ── Random gangs ─────────────────────────────────────────────────────────────

## A random legal gang of this kind costing at most budget (dice: TTDice, its seed decides).
static func random(gang_id: String, budget: int, dice: TTDice, data: TurfData = null) -> Dictionary:
	var d := _data(data)
	var best: Dictionary = {}
	for attempt in 30:
		var r := _random_try(gang_id, budget, dice, d)
		if check(r, budget, d).is_empty():
			return r
		best = r
	return best

static func _random_try(gang_id: String, budget: int, dice: TTDice, d: TurfData) -> Dictionary:
	var roster := {"gang": gang_id, "name": d.gang(gang_id).get("name", gang_id), "fighters": []}
	var left := budget
	var plan: Array = ["boss"]
	for i in int(dice.pick([0, 1, 1, 2, 2])):
		plan.append("second")
	for i in int(dice.pick([0, 1, 1, 2])):
		plan.append("specialist")
	if dice.randf_range(0.0, 1.0) < 0.2:
		plan.append("outsider")
	var leaders := plan.size() - (1 if plan.has("outsider") else 0)
	for i in leaders:
		plan.append("crew")
	for role in plan:
		var e := _random_entry(roster, role, left, dice, d)
		if e.is_empty():
			continue
		left -= fighter_cost(roster, e, d)
		roster.fighters.append(e)
	# Fill with Crew and Greenhorns while money lasts.
	var guard := 0
	while guard < 30 and roster.fighters.size() < MAX_FIGHTERS:
		guard += 1
		var greens := _count(roster, "greenhorn", d)
		var role := "crew"
		if greens < (roster.fighters.size() + 1) / 2 and dice.randf_range(0.0, 1.0) < 0.35:
			role = "greenhorn"
		var e := _random_entry(roster, role, left, dice, d)
		if e.is_empty():
			e = _random_entry(roster, "greenhorn" if role == "crew" else "crew", left, dice, d)
		if e.is_empty() or (e.type == type_for(d, gang_id, "greenhorn") and _count(roster, "greenhorn", d) + 1 > (roster.fighters.size() + 1) / 2):
			break
		left -= fighter_cost(roster, e, d)
		roster.fighters.append(e)
	var n := 1
	for e in roster.fighters:
		e["uid"] = "f%d" % n
		n += 1
	_number_names(roster, d)
	return roster

static func type_for(d: TurfData, gang_id: String, role: String) -> String:
	return str(d.type_for_role(gang_id, role).get("id", ""))

static func _count(roster: Dictionary, role: String, d: TurfData) -> int:
	var n := 0
	for e in roster.fighters:
		if str(type_of(roster, e, d).get("role", "")) == role:
			n += 1
	return n

## Names fighters "<type> <n>" where a type appears more than once.
static func _number_names(roster: Dictionary, d: TurfData) -> void:
	var seen := {}
	for e in roster.fighters:
		seen[e.type] = int(seen.get(e.type, 0)) + 1
	var at := {}
	for e in roster.fighters:
		var tn := str(type_of(roster, e, d).get("name", e.type))
		if int(seen[e.type]) > 1:
			at[e.type] = int(at.get(e.type, 0)) + 1
			e["name"] = "%s %d" % [tn, at[e.type]]
		else:
			e["name"] = tn

static func _random_entry(roster: Dictionary, role: String, left: int, dice: TTDice, d: TurfData) -> Dictionary:
	var t: Dictionary
	if role == "outsider":
		var outs: Array = d.list("outsiders")
		if outs.is_empty():
			return {}
		t = dice.pick(outs)
	else:
		t = d.type_for_role(str(roster.gang), role)
	if t.is_empty() or int(t.cost) > left:
		return {}
	var e := {"uid": "", "type": t.id, "name": t.name, "gear": [], "skills": [], "adv": {}, "harm": {}, "xp": 0, "advances": 0}
	if role == "outsider":
		return e
	var spend := left - int(t.cost)
	# Leaders and specialists get more of the money than the rank and file.
	var share := {"boss": 0.45, "second": 0.35, "specialist": 0.45, "crew": 0.25, "greenhorn": 0.12}
	var cap := int(spend * float(share.get(role, 0.25)))
	cap = maxi(cap, 15)
	var allowed_ids := allowed(roster, t, d)
	var by_cat := {}
	for id in allowed_ids:
		var c := str(d.item(id).cat)
		if not by_cat.has(c):
			by_cat[c] = []
		by_cat[c].append(id)
	var order: Array = []
	if role == "specialist":
		order = ["heavy", "special", "basic", "pistol", "melee", "armour", "kit"]
	else:
		order = [dice.pick(["basic", "pistol", "melee"]), "basic", "pistol", "melee", "thrown", "armour", "kit"]
	var spent := 0
	var weapons := 0
	var cats_done := {}
	for c in order:
		if not by_cat.has(c) or cats_done.has(c):
			continue
		cats_done[c] = true
		if c == "thrown" and dice.randf_range(0.0, 1.0) < 0.6:
			continue
		if c == "kit" and dice.randf_range(0.0, 1.0) < 0.6:
			continue
		var options: Array = []
		for id in by_cat[c]:
			if spent + int(d.item(id).cost) <= cap:
				options.append(id)
		if options.is_empty():
			continue
		var pick: String = dice.pick(options)
		var is_w := d.is_weapon(pick)
		if is_w and weapons >= MAX_WEAPONS:
			continue
		e.gear.append(pick)
		spent += int(d.item(pick).cost)
		if is_w:
			weapons += 1
	return e
