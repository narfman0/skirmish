## Deployment (docs/turf_rules.md, section 12): the zones each gang sets up in, the order
## gangs place their fighters one at a time, Lurkers placed last, and late arrivals coming
## on at their gang's edge (the Enter action).
##
## b.state.zones[side] = {"rects": [[x, y, w, h], ...], "circle": [cx, cy, r] or [],
##   "edges": ["n" | "s" | "w" | "e"], "arrive": [x, y, w, h], "home": [x, y]}
## b.state.deploy = {"phases": [[sides], ...], "phase": int, "next": int,
##   "step": "place" | "lurk" | "done"}
class_name TurfDeploy
extends RefCounted

const EDGE_DEPTH := 6.0
const CORNER := 10.0
const AMBUSH_RING := 6.0
const AMBUSH_CORNER := 6.0
const RAID_KEEP_OFF := 8.0
const LURK := 10.0
const EDGE_TOUCH := 0.1

## Zones for every side. attacker: the attacking side in a two-gang scenario (or -1).
static func zones(kind: String, sides: int, size: Vector2, attacker: int) -> Array:
	var w := size.x
	var h := size.y
	var out: Array = []
	var south := {"rects": [[0, h - EDGE_DEPTH, w, EDGE_DEPTH]], "circle": [], "edges": ["s"],
		"arrive": [0, h - EDGE_DEPTH, w, EDGE_DEPTH], "home": [w / 2.0, h - EDGE_DEPTH / 2.0]}
	var north := {"rects": [[0, 0, w, EDGE_DEPTH]], "circle": [], "edges": ["n"],
		"arrive": [0, 0, w, EDGE_DEPTH], "home": [w / 2.0, EDGE_DEPTH / 2.0]}
	if sides > 2:
		var corners := [
			{"rects": [[0, h - CORNER, CORNER, CORNER]], "edges": ["s", "w"], "home": [CORNER / 2.0, h - CORNER / 2.0]},
			{"rects": [[w - CORNER, 0, CORNER, CORNER]], "edges": ["n", "e"], "home": [w - CORNER / 2.0, CORNER / 2.0]},
			{"rects": [[0, 0, CORNER, CORNER]], "edges": ["n", "w"], "home": [CORNER / 2.0, CORNER / 2.0]},
			{"rects": [[w - CORNER, h - CORNER, CORNER, CORNER]], "edges": ["s", "e"], "home": [w - CORNER / 2.0, h - CORNER / 2.0]},
		]
		for s in sides:
			var z: Dictionary = corners[s % 4].duplicate(true)
			z["circle"] = []
			z["arrive"] = z.rects[0]
			out.append(z)
		return out
	var att := attacker if attacker >= 0 else 0
	var def := 1 - att
	out = [{}, {}]
	out[att] = south
	out[def] = north
	match kind:
		"raid":
			var dz := {"rects": [[0, 0, w, minf(h / 2.0, h - EDGE_DEPTH - RAID_KEEP_OFF)]], "circle": [], "edges": ["n"],
				"arrive": [0, 0, w, EDGE_DEPTH], "home": [w / 2.0, EDGE_DEPTH / 2.0]}
			out[def] = dz
		"ambush":
			var c := size / 2.0
			out[def] = {"rects": [[c.x - AMBUSH_RING, c.y - AMBUSH_RING, AMBUSH_RING * 2, AMBUSH_RING * 2]],
				"circle": [c.x, c.y, AMBUSH_RING], "edges": ["n"], "arrive": [0, 0, w, EDGE_DEPTH], "home": [c.x, c.y]}
			out[att] = {"rects": [[0, h - AMBUSH_CORNER, AMBUSH_CORNER, AMBUSH_CORNER], [w - AMBUSH_CORNER, 0, AMBUSH_CORNER, AMBUSH_CORNER]],
				"circle": [], "edges": ["s", "w", "n", "e"], "arrive": [0, h - AMBUSH_CORNER, AMBUSH_CORNER, AMBUSH_CORNER],
				"home": [AMBUSH_CORNER / 2.0, h - AMBUSH_CORNER / 2.0]}
	return out

## Starts deployment: zones, then the order (defender first where the scenario says, else a
## roll-off: highest first, then seat order round from it).
static func setup(b: TTBattle) -> void:
	var sc: Dictionary = b.state.get("scenario", {})
	var att := int(sc.get("attacker", -1))
	b.state["zones"] = zones(str(sc.get("deploy", "edges")), b.sides, b.space.table_size(), att)
	var phases: Array = []
	if str(sc.get("kind", "")) in ["raid", "ambush", "night_run"] and b.sides == 2 and att >= 0:
		phases = [[1 - att], [att]]
	else:
		var first := roll_off(b, "deployment")
		var order: Array = []
		for k in b.sides:
			order.append((first + k) % b.sides)
		phases = [order]
	b.state["deploy"] = {"phases": phases, "phase": 0, "next": 0, "step": "place"}
	_settle(b)

## Each side rolls a D6, highest wins; ties roll again among themselves.
static func roll_off(b: TTBattle, what: String) -> int:
	var rolling: Array = []
	for s in b.sides:
		rolling.append(s)
	var rolls := {}
	var guard := 0
	while rolling.size() > 1 and guard < 20:
		guard += 1
		var best := -1
		var top: Array = []
		for s in rolling:
			var r := b.dice.d6()
			if not rolls.has(str(s)):
				rolls[str(s)] = []
			rolls[str(s)].append(r)
			if r > best:
				best = r
				top = [s]
			elif r == best:
				top.append(s)
		rolling = top
	b.record("roll_off", {"for": what, "rolls": rolls, "winner": rolling[0]})
	return rolling[0]

static func _d(b: TTBattle) -> Dictionary:
	return b.state.get("deploy", {"step": "done"})

static func done(b: TTBattle) -> bool:
	return str(_d(b).get("step", "done")) == "done"

static func step(b: TTBattle) -> String:
	return str(_d(b).get("step", "done"))

## The side whose placement is awaited, or -1.
static func turn(b: TTBattle) -> int:
	var d := _d(b)
	if str(d.get("step", "done")) == "done":
		return -1
	var order: Array = _order(b)
	if order.is_empty():
		return -1
	return order[int(d.next) % order.size()]

static func _order(b: TTBattle) -> Array:
	var d := _d(b)
	if d.step == "lurk":
		var all: Array = []
		for ph in d.phases:
			for s in ph:
				if not all.has(s):
					all.append(s)
		return all
	return d.phases[int(d.phase)] if int(d.phase) < (d.phases as Array).size() else []

## Fighters of a side still to place in this step.
static func waiting(b: TTBattle, side: int) -> Array:
	var d := _d(b)
	var out: Array = []
	for u in b.units:
		if u.side != side or u.deployed or u.removed or u.benched or u.late or u.arriving:
			continue
		if d.get("step", "") == "lurk":
			if u.lurking:
				out.append(u)
		elif not u.lurking:
			out.append(u)
	return out

## Moves the turn on to the next side with something to place; on to the next phase or step.
static func _settle(b: TTBattle) -> void:
	var d := _d(b)
	var guard := 0
	while d.step != "done" and guard < 50:
		guard += 1
		var order := _order(b)
		var found := false
		for k in order.size():
			var i := (int(d.next) + k) % order.size()
			if not waiting(b, order[i]).is_empty():
				d["next"] = i
				found = true
				break
		if found:
			return
		d["next"] = 0
		if d.step == "place" and int(d.phase) + 1 < (d.phases as Array).size():
			d["phase"] = int(d.phase) + 1
		elif d.step == "place":
			d["step"] = "lurk"
		else:
			d["step"] = "done"
	b.state["deploy"] = d

static func zone(b: TTBattle, side: int) -> Dictionary:
	var zs: Array = b.state.get("zones", [])
	return zs[side] if side < zs.size() else {}

static func rect(a: Array) -> Rect2:
	return Rect2(float(a[0]), float(a[1]), float(a[2]), float(a[3]))

static func in_zone(b: TTBattle, side: int, at: Vector2) -> bool:
	var z := zone(b, side)
	var inside := false
	for r in z.get("rects", []):
		if rect(r).grow(-TTFlatSpace.BASE_RADIUS + 0.001).has_point(at):
			inside = true
	var c: Array = z.get("circle", [])
	if inside and not c.is_empty():
		inside = at.distance_to(Vector2(float(c[0]), float(c[1]))) <= float(c[2]) - TTFlatSpace.BASE_RADIUS + 0.001
	return inside

static func home(b: TTBattle, side: int) -> Vector2:
	var hm: Array = zone(b, side).get("home", [b.space.table_size().x / 2.0, b.space.table_size().y / 2.0])
	return Vector2(float(hm[0]), float(hm[1]))

## Why this fighter can't be placed here now, or "".
static func check(b: TTBattle, u: TurfFighter, at: Vector2, z: float = -1.0) -> String:
	if done(b):
		return "deployment is over"
	if u.side != turn(b):
		return "it is another gang's placement"
	if not waiting(b, u.side).has(u):
		return "%s is not waiting to be placed" % u.name
	if step(b) == "lurk":
		for o in b.units:
			if o.side != u.side and o.on_table() and b.space.distance_if_at(u, at, o, z) < LURK:
				return "a Lurker sets up at least %d\" from every enemy" % int(LURK)
		# Only where a fighter could walk to from the ground: by stairs, ramps, ladders and
		# doors, no jump (section 12); never on a piece with no way up.
		if not b.space.from_ground(u, at, z, (b.rules as TurfRules).move_opts(u, {"no_jumps": true})):
			return "a Lurker sets up only where a fighter could walk to from the ground"
	elif not in_zone(b, u.side, at):
		return "outside the gang's deployment zone"
	if not b.space.can_stand(u, at, z):
		return "no room to stand there"
	return ""

static func place(b: TTBattle, u: TurfFighter, at: Vector2, z: float = -1.0) -> Dictionary:
	var why := check(b, u, at, z)
	if why != "":
		return {"error": why}
	b.space.place(u, at, z)
	u.deployed = true
	u.lurking = false
	b.record("deploy", {"unit": u.id, "name": u.name, "side": u.side, "at": u.pos, "z": u.elev})
	var d := _d(b)
	var order := _order(b)
	d["next"] = (order.find(u.side) + 1) % maxi(1, order.size())
	_settle(b)
	return {"placed": u.id}

## A Lurker held back to set up after everyone else.
static func set_aside(b: TTBattle, u: TurfFighter) -> Dictionary:
	if step(b) != "place" or u.side != turn(b) or not waiting(b, u.side).has(u):
		return {"error": "%s can't be held back now" % u.name}
	if not u.has_skill("lurker"):
		return {"error": "only a Lurker sets up later"}
	u.lurking = true
	b.record("set_aside", {"unit": u.id, "name": u.name})
	_settle(b)
	return {"held": u.id}

## Is the point touching the gang's table edge, inside its arrival zone?
static func on_edge(b: TTBattle, side: int, at: Vector2) -> bool:
	var z := zone(b, side)
	var size := b.space.table_size()
	if not rect(z.get("arrive", [0, 0, size.x, size.y])).grow(0.001).has_point(at):
		return false
	var r := TTFlatSpace.BASE_RADIUS + EDGE_TOUCH
	for e in z.get("edges", []):
		match str(e):
			"n":
				if at.y <= r:
					return true
			"s":
				if at.y >= size.y - r:
					return true
			"w":
				if at.x <= r:
					return true
			"e":
				if at.x >= size.x - r:
					return true
	return false

static func enter_check(b: TTBattle, u: TurfFighter, at: Vector2, z: float) -> String:
	if not u.arriving:
		return "%s is not arriving" % u.name
	if not on_edge(b, u.side, at):
		return "an arriving fighter comes on touching the gang's own table edge"
	if not b.space.can_stand(u, at, z):
		return "no room to come on there"
	return ""

static func enter(b: TTBattle, u: TurfFighter, at: Vector2, z: float) -> void:
	b.space.place(u, at, z)
	u.deployed = true
	u.arriving = false
	b.record("enter", {"unit": u.id, "name": u.name, "side": u.side, "at": u.pos, "z": u.elev})

## Spots on the gang's edge an arriving fighter could come on at.
static func edge_spots(b: TTBattle, u: TurfFighter) -> Array:
	var z := zone(b, u.side)
	var size := b.space.table_size()
	var ar := rect(z.get("arrive", [0, 0, size.x, size.y]))
	var out: Array = []
	var r := TTFlatSpace.BASE_RADIUS + 0.02
	for e in z.get("edges", []):
		for k in 24:
			var f := (k + 0.5) / 24.0
			var p := Vector2.ZERO
			match str(e):
				"n":
					p = Vector2(lerpf(ar.position.x, ar.end.x, f), r)
				"s":
					p = Vector2(lerpf(ar.position.x, ar.end.x, f), size.y - r)
				"w":
					p = Vector2(r, lerpf(ar.position.y, ar.end.y, f))
				"e":
					p = Vector2(size.x - r, lerpf(ar.position.y, ar.end.y, f))
			if ar.grow(0.001).has_point(p) and b.space.can_stand(u, p, 0.0):
				out.append(p)
	return out
