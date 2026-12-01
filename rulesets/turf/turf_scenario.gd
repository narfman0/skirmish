## Scenarios (docs/turf_rules.md, section 12): crews, objectives, Work, scoring at the end
## step, late arrivals, instant wins and who wins at the end. The scenario's data
## (packs/*/scenarios.json) gives names and numbers; its "kind" picks the code here.
##
## b.state.scenario = the data entry plus "attacker" (side, or -1).
## b.state.objectives = [{"id", "kind": "crate" | "marker" | "cache", "at": Vector2, "z",
##   "carrier": fighter id or 0, "banked": side or -1, "work": int, "wrecked": bool}]
## b.state.score = [per side]; b.state.escaped = [per side]; b.state.mark = fighter id.
class_name TurfScenario
extends RefCounted

const KINDS: Array[String] = ["scrap", "grab", "hold", "raid", "night_run", "ambush"]
## An objective is a marker 1" across: base contact is the base within its half inch.
const OBJECTIVE_REACH := 0.55
const ESCAPE_EDGE := 1.0
const CACHE_IN := 9.0
## An objective is set on the ground: the lowest level where it lands is no higher than this.
const GROUND := 0.05

## Scenario ids that may be played with this many gangs.
static func for_sides(n: int, data: TurfData = null) -> Array:
	var d := data if data != null else TurfData.base()
	var out: Array = []
	for s in d.list("scenarios"):
		var sides: Variant = s.get("sides", "any")
		if str(sides) == "any" or int(sides) == n:
			out.append(s.id)
	return out

# ── Crews ────────────────────────────────────────────────────────────────────

## Who takes part. rosters: [roster per side]; chosen: {side: [uids] picked by the player}
## (missing: picked for them, most costly first, the Boss always); dice decides the chance
## picks. Returns [{"crew": [uids], "late": [uids]} per side].
static func crews(sc: Dictionary, rosters: Array, attacker: int, chosen: Dictionary, dice: TTDice, data: TurfData) -> Array:
	var out: Array = []
	for side in rosters.size():
		var roster: Dictionary = rosters[side]
		var spec: Dictionary = {}
		var c: Dictionary = sc.get("crew", {})
		if c.has("all"):
			spec = c.all
		elif attacker >= 0:
			spec = c.get("attacker" if side == attacker else "defender", {})
		else:
			spec = c.get("attacker", {})
		var pool: Array = []
		for e in roster.get("fighters", []):
			if not bool(e.get("laid_up", false)) and int(e.get("captive", -1)) < 0 and not bool(e.get("dead", false)):
				pool.append(e)
		var crew: Array = []
		var n_choose := int(spec.get("choose", 0))
		if n_choose > 0:
			var mine: Array = chosen.get(side, chosen.get(str(side), []))
			if mine.is_empty():
				mine = pick_best(roster, pool, n_choose, data)
			for uid in mine:
				for e in pool:
					if e.uid == uid and not crew.has(uid) and crew.size() < n_choose:
						crew.append(uid)
		if spec.get("chance") is Dictionary:
			var ch: Dictionary = spec.chance
			var n := int(ch.get("plus", 0))
			for k in int(ch.get("dice", 0)):
				var r := dice.d6()
				n += ceili(r / 2.0) if int(ch.get("sides", 6)) == 3 else r
			var rest: Array = []
			for e in pool:
				if not crew.has(e.uid):
					rest.append(e.uid)
			for k in n:
				if rest.is_empty():
					break
				var pick: String = dice.pick(rest)
				rest.erase(pick)
				crew.append(pick)
		if n_choose == 0 and not (spec.get("chance") is Dictionary):
			for e in pool:
				crew.append(e.uid)
		var late: Array = []
		if bool(spec.get("late", false)):
			for e in pool:
				if not crew.has(e.uid):
					late.append(e.uid)
		out.append({"crew": crew, "late": late})
	return out

## The n fighters a player would most likely bring: the Boss, then the most costly.
static func pick_best(roster: Dictionary, pool: Array, n: int, data: TurfData) -> Array:
	var scored: Array = []
	for e in pool:
		var t := TurfGang.type_of(roster, e, data)
		var v := TurfGang.fighter_cost(roster, e, data) + (1000 if str(t.get("role", "")) == "boss" else 0)
		scored.append([v, e.uid])
	scored.sort_custom(func(a, b): return a[0] > b[0] or (a[0] == b[0] and str(a[1]) < str(b[1])))
	var out: Array = []
	for s in scored:
		if out.size() >= n:
			break
		out.append(s[1])
	return out

# ── Setting up ───────────────────────────────────────────────────────────────

## Objectives and counters, after the fighters are added and the zones drawn.
static func setup(b: TTBattle, _rules: TurfRules) -> void:
	var sc: Dictionary = b.state.scenario
	var size := b.space.table_size()
	var c := size / 2.0
	var objs: Array = []
	var score: Array = []
	var esc: Array = []
	for s in b.sides:
		score.append(0)
		esc.append(0)
	b.state["score"] = score
	b.state["escaped"] = esc
	match str(sc.kind):
		"grab":
			var spec: Dictionary = sc.get("loot", {"dice": 1, "sides": 3, "plus": 2})
			var n := int(spec.get("plus", 0))
			for k in int(spec.get("dice", 0)):
				var r := b.dice.d6()
				n += ceili(r / 2.0) if int(spec.get("sides", 6)) == 3 else r
			var toward := (TurfDeploy.home(b, 0) - c).normalized()
			if toward.length() < 0.5:
				toward = Vector2(0, 1)
			objs.append(_objective(b, "crate1", "crate", c))
			for i in range(1, n):
				var dir := b.dice.d6()
				var dist := b.dice.d6() + 3
				var p := c + toward.rotated(TAU * (dir - 1) / 6.0) * dist
				objs.append(_objective(b, "crate%d" % (i + 1), "crate", p))
		"hold":
			objs.append(_objective(b, "marker", "marker", c))
		"raid":
			var att := int(sc.get("attacker", 0))
			var def_north := (TurfDeploy.zone(b, 1 - att).get("edges", ["n"]) as Array).has("n")
			var y := CACHE_IN if def_north else size.y - CACHE_IN
			objs.append(_objective(b, "cache1", "cache", Vector2(size.x / 3.0, y)))
			objs.append(_objective(b, "cache2", "cache", Vector2(size.x * 2.0 / 3.0, y)))
		"ambush":
			var att := int(sc.get("attacker", 0))
			var mark: TurfFighter = null
			for u in b.units:
				if u.side != 1 - att or u.late:
					continue
				if u.role == "boss":
					mark = u
					break
				if mark == null or u.cost > mark.cost:
					mark = u
			b.state["mark"] = mark.id if mark != null else 0
	b.state["objectives"] = objs

## An objective at the nearest point to p where a fighter could stand on the ground.
static func _objective(b: TTBattle, id: String, kind: String, p: Vector2) -> Dictionary:
	var spot := stand_spot(b, p)
	return {"id": id, "kind": kind, "at": spot[0], "z": spot[1], "carrier": 0, "banked": -1, "work": 0, "wrecked": false}

## The nearest point to p, outward in half-inch rings, where a fighter could stand on the
## ground (section 12, Objectives): never on top of something raised, which may have no way
## up. [point, height].
static func stand_spot(b: TTBattle, p: Vector2) -> Array:
	var probe := TurfFighter.new()
	probe.deployed = false
	var size := b.space.table_size()
	for ring in 25:
		var r := ring * 0.5
		var n := 1 if ring == 0 else 8 + ring * 2
		for k in n:
			var q := p + Vector2.RIGHT.rotated(TAU * k / n) * r
			q = Vector2(clampf(q.x, 1.0, size.x - 1.0), clampf(q.y, 1.0, size.y - 1.0))
			var lv: Array = b.space.levels_at(q)
			# Ground only, and not against a building's wall, where only its roof has room.
			if lv.is_empty() or float(lv[0]) > GROUND or b.space.by_wall(q, 0.0):
				continue
			if b.space.can_stand(probe, q, float(lv[0])):
				return [q, float(lv[0])]
	return [p, 0.0]

static func objectives(b: TTBattle) -> Array:
	return b.state.get("objectives", [])

static func objective(b: TTBattle, id: String) -> Dictionary:
	for o in objectives(b):
		if o.id == id:
			return o
	return {}

static func touching(b: TTBattle, u: TurfFighter, o: Dictionary) -> bool:
	return b.space.distance_to_point(u, o.at, float(o.z)) <= OBJECTIVE_REACH

# ── Work ─────────────────────────────────────────────────────────────────────

## The objective a Work action would act on, or {}.
static func work_target(b: TTBattle, rules: TurfRules, u: TurfFighter, params: Dictionary) -> Dictionary:
	var kind := str(rules.scenario(b).get("kind", ""))
	var want := str(params.get("objective", ""))
	if kind == "grab" and u.carrying != "":
		if TurfDeploy.in_zone(b, u.side, u.pos):
			return objective(b, u.carrying)
		return {}
	for o in objectives(b):
		if want != "" and o.id != want:
			continue
		if not touching(b, u, o):
			continue
		match str(o.kind):
			"crate":
				if int(o.carrier) == 0 and int(o.banked) < 0 and u.carrying == "":
					return o
			"cache":
				if not bool(o.wrecked) and u.side == int(rules.scenario(b).get("attacker", 0)):
					return o
	return {}

static func work_check(b: TTBattle, rules: TurfRules, u: TurfFighter, params: Dictionary) -> String:
	if work_target(b, rules, u, params).is_empty():
		if u.carrying != "":
			return "bank a crate in the gang's own deployment zone"
		return "nothing to work on in base contact"
	return ""

static func work(b: TTBattle, rules: TurfRules, u: TurfFighter, params: Dictionary) -> Dictionary:
	var o := work_target(b, rules, u, params)
	var sc := rules.scenario(b)
	match str(o.kind):
		"crate":
			if u.carrying == o.id:
				o["carrier"] = 0
				o["banked"] = u.side
				u.carrying = ""
				u.work_scored += 1
				b.record("work", {"unit": u.id, "name": u.name, "objective": o.id, "did": "banked"})
			else:
				o["carrier"] = u.id
				u.carrying = o.id
				b.record("work", {"unit": u.id, "name": u.name, "objective": o.id, "did": "picked_up"})
		"cache":
			o["work"] = int(o.work) + 1
			var need := int(sc.get("work", 2))
			if int(o.work) >= need:
				o["wrecked"] = true
				u.work_scored += 1
			b.record("work", {"unit": u.id, "name": u.name, "objective": o.id, "did": "wrecked" if o.wrecked else "worked", "work": o.work})
			var wrecked := 0
			for x in objectives(b):
				if bool(x.get("wrecked", false)):
					wrecked += 1
			if wrecked >= int(sc.get("targets", 2)):
				rules.end_battle(b, u.side, "both caches wrecked")
	return {"objective": o.id}

## A carrier who goes Down or Out (or leaves) drops the crate where they are.
static func drop(b: TTBattle, u: TurfFighter) -> void:
	var o := objective(b, u.carrying)
	u.carrying = ""
	if o.is_empty():
		return
	o["carrier"] = 0
	o["at"] = u.pos
	o["z"] = u.elev
	b.record("drop", {"unit": u.id, "name": u.name, "objective": o.id, "at": u.pos, "z": u.elev})

## After a fighter moves: a carried crate goes along; in a Night run, an attacker at the
## defender's edge escapes.
static func after_move(b: TTBattle, rules: TurfRules, u: TurfFighter) -> void:
	if u.carrying != "":
		var o := objective(b, u.carrying)
		if not o.is_empty():
			o["at"] = u.pos
			o["z"] = u.elev
	var sc := rules.scenario(b)
	if str(sc.get("kind", "")) != "night_run" or u.side != int(sc.get("attacker", 0)) or not u.is_up():
		return
	var size := b.space.table_size()
	var reach := TTFlatSpace.BASE_RADIUS + ESCAPE_EDGE + 1e-4
	var edges: Array = TurfDeploy.zone(b, 1 - u.side).get("edges", ["n"])
	var out := false
	for e in edges:
		match str(e):
			"n":
				out = out or u.pos.y <= reach
			"s":
				out = out or u.pos.y >= size.y - reach
	if not out:
		return
	u.state = "escaped"
	u.removed = true
	b.state.escaped[u.side] = int(b.state.escaped[u.side]) + 1
	u.work_scored += 1
	b.record("escape", {"unit": u.id, "name": u.name, "side": u.side, "escaped": b.state.escaped[u.side]})
	if int(b.state.escaped[u.side]) >= int(sc.get("escape", 2)):
		rules.end_battle(b, u.side, "escaped")

static func on_out(b: TTBattle, rules: TurfRules, t: TurfFighter) -> void:
	var sc := rules.scenario(b)
	if str(sc.get("kind", "")) == "ambush" and int(b.state.get("mark", 0)) == t.id:
		rules.end_battle(b, int(sc.get("attacker", 0)), "the mark is Out")

# ── End step and the end ─────────────────────────────────────────────────────

static func end_step(b: TTBattle, rules: TurfRules) -> void:
	var sc := rules.scenario(b)
	if str(sc.kind) == "hold" and b.round_no >= int(sc.get("from_round", 2)):
		var mk: Dictionary = objectives(b)[0]
		var counts := {}
		for u in rules.on_table(b):
			if u.is_up() and b.space.distance_to_point(u, mk.at, float(mk.z)) <= float(sc.get("radius", 3)):
				counts[u.side] = int(counts.get(u.side, 0)) + 1
		var best := 0
		var who := -1
		for s in counts:
			if int(counts[s]) > best:
				best = counts[s]
				who = s
			elif int(counts[s]) == best:
				who = -1
		if who >= 0:
			b.state.score[who] = int(b.state.score[who]) + 1
		b.record("score", {"kind": "hold", "counts": TTPlain.plain(counts), "scored": who, "score": b.state.score.duplicate()})
	# Late arrivals.
	var on := int(sc.get("late_on", 4))
	for u in b.units:
		if not u.late or u.removed:
			continue
		var need := on - int((b.state.get("late_bonus", {}) as Dictionary).get(str(u.side), 0))
		need = clampi(need, 2, 6)
		var r := b.dice.d6()
		var ok := r >= need
		if ok:
			u.late = false
			u.arriving = true
		b.record("arrival", {"unit": u.id, "name": u.name, "roll": r, "need": need, "arrives": ok})

## The scores the scenario counts, per side.
static func score(b: TTBattle, rules: TurfRules) -> Array:
	var sc := rules.scenario(b)
	var out: Array = []
	for s in b.sides:
		out.append(0)
	match str(sc.get("kind", "")):
		"scrap":
			for u in b.units:
				out[u.side] += u.outs_caused.size()
		"grab":
			for o in objectives(b):
				if int(o.banked) >= 0:
					out[int(o.banked)] += 1
				elif int(o.carrier) != 0:
					var c := TurfRules.fighter_by_id(b, int(o.carrier))
					if c != null and c.is_up() and c.on_table():
						out[c.side] += 1
		"hold":
			out = (b.state.score as Array).duplicate()
		"raid":
			var att := int(sc.get("attacker", 0))
			for o in objectives(b):
				if bool(o.wrecked):
					out[att] += 1
		"night_run":
			out = (b.state.escaped as Array).duplicate()
	return out

## Who won, when the battle runs out of rounds or gangs.
static func final(b: TTBattle, rules: TurfRules) -> void:
	var sc := rules.scenario(b)
	var left := rules.gangs_in(b)
	var w := -1
	var kind := str(sc.get("kind", "scrap"))
	var att := int(sc.get("attacker", 0))
	if left.size() == 1:
		w = left[0]
		if kind == "grab":
			for o in objectives(b):
				if int(o.banked) < 0 and int(o.carrier) == 0:
					o["banked"] = w
	elif left.is_empty():
		w = -1
	else:
		match kind:
			"raid":
				var n: int = score(b, rules)[att]
				w = att if n >= int(sc.get("targets", 2)) else (-1 if n >= 1 else 1 - att)
			"night_run":
				var n: int = int(b.state.escaped[att])
				w = att if n >= int(sc.get("escape", 2)) else (-1 if n >= 1 else 1 - att)
			"ambush":
				w = 1 - att
			_:
				var s := score(b, rules)
				var best := -1
				for side in left:
					if int(s[side]) > best:
						best = s[side]
						w = side
					elif int(s[side]) == best:
						w = -1
	b.state["over"] = true
	b.state["winner"] = w
	b.state["final_score"] = score(b, rules)
