## The table space every battle measures on: one point per unit, standing on one of the
## stacked surfaces of a TTTerrain (the ground, roofs, decks, floors, ramps). Headless and
## deterministic; the 3D client's TableSpace extends it and adds only what the screen needs,
## so both answer every rules question the same way.
##
## It measures and paths; what a trait means is the ruleset's business, except the geometric
## ones TTTerrain reads (impassable, elevated, blocks_sight, ladder, and the floors, slope
## and base keys), and "cover" (standing in it is cover).
##   distances   edge to edge between bases, in three dimensions
##   moves       a search over surface cells joined by walking, climbing, dropping and
##               gaps (TTTerrain's graph), round impassable terrain and other units' bases,
##               then pulled straight; the rules' numbers come in through plan_move's opts
##   sight       nine rays from the firer's eye (an inch over its base) to the centre and
##               both edges of the target's base at three heights, stopped by sight
##               blockers and by floors; any clear ray is line of sight
##   cover       inside a cover piece, or most of the nine rays stopped ("behind")
##   doors       a wall is crossed only through a doorway; a door is open or shut for this
##               battle (door_state, set by the rules), and a move goes through a shut one
##               only if its opts say what opening costs ("door_cost"), opening it
## A layout is plain data (see load_terrain); docs/layouts.md describes it.
class_name TTFlatSpace
extends TTSpace

## Half the width of a base, in inches (25 mm bases are about 1 inch across).
const BASE_RADIUS := 0.5
## Units keep this far from each other unless one is charging.
const CLEARANCE := 1.0
## Path grid cell, inches.
const CELL := TTTerrain.CELL
## How finely a path is walked to see what it crosses, inches.
const STEP := 0.25
## A model's eye over its base, and the points on a target model sight looks for.
const EYE := 1.0
const BODY: Array[float] = [0.25, 0.6, 0.95]
const BODY_SIDE := 0.45
## Of the nine rays to a target, this many stopped hides most of it.
const HIDDEN := 5
## Heights within this are one level.
const LEVEL := TTTerrain.STEP

var terrain: TTTerrain = TTTerrain.empty()
## Plain rectangles of cover (kept for simple tests; terrain pieces are the full model).
var cover: Array[Rect2] = []
## The layout as given to load_terrain.
var layout: Dictionary = {"size": [48, 48], "pieces": []}
## Doors this battle has opened or shut: door id -> open (a door not here is as the table
## set it). The rules keep it (set_door, set_doors); sight and paths read it.
var door_state: Dictionary = {}
var _shut_cache: Variant = null
## ground_reach's answers, by terrain, options and door state (the space's, not the terrain's).
var _ground_cache: Dictionary = {}

## Terrain pieces as TTTerrain parsed them ({"id", "kind", "traits", "height", "poly", ...}).
var pieces: Array:
	get: return terrain.pieces

var size: Vector2:
	get: return terrain.size
	set(v):
		if v != terrain.size:
			layout = layout.duplicate()
			layout["size"] = [v.x, v.y]
			terrain = TTTerrain.of(layout)
			_shut_cache = null

## Loads a layout: {"size": [w, h], "pieces": [...]}, see TTTerrain.
func load_terrain(l: Dictionary) -> void:
	layout = l.duplicate()
	if not layout.has("size"):
		layout["size"] = [terrain.size.x, terrain.size.y]
	if not layout.has("pieces"):
		layout["pieces"] = []
	terrain = TTTerrain.of(layout)
	_shut_cache = null

## The outline of a layout piece in table inches.
static func shape_polygon(p: Dictionary) -> PackedVector2Array:
	return TTTerrain.shape_polygon(p)

func table_size() -> Vector2:
	return terrain.size

# ── Distances ────────────────────────────────────────────────────────────────

static func _edge(flat: float, dz: float) -> float:
	var f := maxf(0.0, flat)
	if absf(dz) < 1e-6:
		return f
	return sqrt(f * f + dz * dz)

func distance(a: TTUnit, b: TTUnit) -> float:
	return _edge(a.pos.distance_to(b.pos) - 2.0 * BASE_RADIUS, a.elev - b.elev)

func distance_to_point(a: TTUnit, p: Vector2, z: float = 0.0) -> float:
	return _edge(a.pos.distance_to(p) - BASE_RADIUS, a.elev - z)

func distance_if_at(a: TTUnit, at: Vector2, b: TTUnit, at_z: float = -1.0) -> float:
	var z := at_z if at_z >= 0.0 else height_at(at, a.elev)
	return _edge(at.distance_to(b.pos) - 2.0 * BASE_RADIUS, z - b.elev)

# ── Terrain queries ──────────────────────────────────────────────────────────

func traits_at(at: Vector2, z: float = -1.0) -> Array:
	if terrain.is_open():
		return []
	return terrain.traits_at(at, z if z >= 0.0 else height_at(at, -1.0))

func height_at(at: Vector2, z: float = -1.0) -> float:
	if terrain.is_open():
		return 0.0
	var s := terrain.stand_at(at, z)
	return float(s[0]) if not s.is_empty() else maxf(z, 0.0)

func levels_at(at: Vector2) -> Array:
	return terrain.levels_at(at)

# ── Doors ────────────────────────────────────────────────────────────────────

func door_list() -> Array:
	var out: Array = []
	for d in terrain.doors:
		out.append({"id": str(d.id), "at": d.mid, "z": float(d.lo), "top": float(d.hi), "a": d.a, "b": d.b,
			"wall": str(terrain.pieces[int(d.wall)].id), "opening": bool(d.opening), "open": door_open(str(d.id))})
	return out

func door_open(id: String) -> bool:
	if not terrain.door_index.has(id):
		return true
	var d: Dictionary = terrain.doors[int(terrain.door_index[id])]
	return bool(d.opening) or bool(door_state.get(id, d.open))

func set_door(id: String, open: bool) -> void:
	door_state[id] = open
	_shut_cache = null

func set_doors(state: Dictionary) -> void:
	door_state = state.duplicate()
	_shut_cache = null

func by_wall(at: Vector2, z: float = 0.0) -> bool:
	return terrain.by_wall(at, z)

func at_door(id: String, at: Vector2, z: float, within: float = 1.0) -> bool:
	if not terrain.door_index.has(id):
		return false
	var d: Dictionary = terrain.doors[int(terrain.door_index[id])]
	if absf(z - float(d.lo)) > LEVEL:
		return false
	var foot := Geometry2D.get_closest_point_to_segment(at, d.a, d.b)
	return foot.distance_to(at) - BASE_RADIUS <= within + 1e-3

## {door index: shut now} for every door (for sight).
func _shut() -> Dictionary:
	if _shut_cache == null:
		var out := {}
		for di in terrain.doors.size():
			out[di] = not door_open(str(terrain.doors[di].id))
		_shut_cache = out
	return _shut_cache

## Line of sight: any of the nine rays from the firer's eye to the target is clear.
func has_los(a: TTUnit, b: TTUnit) -> bool:
	return _rays_clear(a, b, true) > 0

## How many of the nine rays from a's eye to b's base (centre and both edges, three
## heights) no terrain stops. first: stop counting at the first clear one.
func _rays_clear(a: TTUnit, b: TTUnit, first: bool = false) -> int:
	if terrain.sight.is_empty():
		return 9
	var d := b.pos - a.pos
	var side := Vector2(-d.y, d.x).normalized() * BODY_SIDE if d.length() > 0.001 else Vector2.ZERO
	var eye := Vector3(a.pos.x, a.pos.y, a.elev + EYE)
	var ex_a := Vector3(a.pos.x, a.pos.y, a.elev)
	var ex_b := Vector3(b.pos.x, b.pos.y, b.elev)
	var n := 0
	for end in [b.pos, b.pos + side, b.pos - side]:
		for h in BODY:
			if not terrain.ray_blocked_doors(eye, Vector3(end.x, end.y, b.elev + h), ex_a, ex_b, _shut()):
				n += 1
				if first:
					return n
	return n

func in_cover(target: TTUnit, from: TTUnit) -> bool:
	return cover_kind(target, from) != ""

## "inside" when the target stands in a cover piece on its level, "behind" when most of
## the nine rays to it are stopped by a sight blocker or a floor.
func cover_kind(target: TTUnit, from: TTUnit) -> String:
	for r in cover:
		if r.has_point(target.pos):
			return "inside"
	if terrain.is_open():
		return ""
	if terrain.traits_at(target.pos, target.elev).has("cover"):
		return "inside"
	if not terrain.sight.is_empty() and 9 - _rays_clear(from, target) >= HIDDEN:
		return "behind"
	return ""

func near_terrain(u: TTUnit, inches: float) -> bool:
	for p in terrain.pieces:
		var d := TTTerrain.distance_to_poly(u.pos, p.poly)
		var dz := 0.0
		if u.elev < p.base - 0.01:
			dz = p.base - u.elev
		elif u.elev > p.height + 0.01:
			dz = u.elev - p.height
		if _edge(d, dz) <= inches + BASE_RADIUS:
			return true
	return false

func can_stand(u: TTUnit, at: Vector2, z: float = -1.0) -> bool:
	if not terrain.on_table(at):
		return false
	var s := terrain.stand_at(at, z)
	if s.is_empty() or (z >= 0.0 and absf(float(s[0]) - z) > LEVEL):
		return false
	return not _crowded(u, at, float(s[0]))

func within_area(_u: TTUnit, at: Vector2, area: Rect2, margin: float) -> bool:
	return area.grow(margin - BASE_RADIUS).has_point(at)

func place(u: TTUnit, at: Vector2, z: float = -1.0) -> void:
	var p := _on_table(at)
	u.pos = p
	var s := terrain.stand_at(p, z)
	u.elev = float(s[0]) if not s.is_empty() else maxf(z, 0.0)

func fall_spot(u: TTUnit, at: Vector2, bottom: Vector2) -> Vector2:
	return landing(u, at, bottom, height_at(at, u.elev)).at

## Within 2" of the bottom of the edge, on the first surface below the fall, clear of
## other units: the bottom itself if it can, then rings round it.
func landing(u: TTUnit, at: Vector2, bottom: Vector2, from_z: float) -> Dictionary:
	var dir := (bottom - at).normalized() if bottom.distance_to(at) > 0.001 else Vector2.DOWN
	for ring in 9:
		var r := ring * 0.25
		var n := 1 if ring == 0 else 8 + ring * 2
		for k in n:
			var idx := (k + 1) / 2 * (1 if k % 2 == 1 else -1)
			var p := _on_table(bottom + dir.rotated(TAU * idx / n) * r) if ring > 0 else _on_table(bottom)
			var below := -1.0
			for h in terrain.levels_at(p):
				if h <= from_z - LEVEL + 1e-4:
					below = h
			if below >= 0.0 and not _crowded(u, p, below):
				return {"at": p, "z": below}
	var b := _on_table(bottom)
	return {"at": b, "z": height_at(b, 0.0)}

# ── Moving ───────────────────────────────────────────────────────────────────

func move_toward(u: TTUnit, dest: Vector2, max_inches: float) -> float:
	var plan := plan_move(u, dest, max_inches)
	var from := u.pos
	var from_z := u.elev
	place(u, plan.end, plan.end_z)
	return plan.inches if (plan.end != from or absf(plan.end_z - from_z) > 1e-4) else 0.0

func move_into_contact(u: TTUnit, target: TTUnit, max_inches: float) -> bool:
	var plan := plan_charge(u, target, max_inches)
	if plan.ok:
		place(u, plan.end, plan.end_z)
	return plan.ok

func separate(u: TTUnit, from: TTUnit, gap: float) -> void:
	var away := u.pos - from.pos
	if away.length() < 0.001:
		away = Vector2(0, -1 if u.side == 0 else 1)
	var want := 2.0 * BASE_RADIUS + gap
	if away.length() >= want or absf(u.elev - from.elev) > LEVEL:
		return
	for k in 24:
		var idx := (k + 1) / 2 * (1 if k % 2 == 1 else -1)
		var spot := _on_table(from.pos + away.normalized().rotated(TAU * idx / 24.0) * want)
		if can_stand(u, spot, u.elev):
			place(u, spot, u.elev)
			return

func plan_move(u: TTUnit, dest: Vector2, max_inches: float, opts: Dictionary = {}) -> Dictionary:
	dest = _on_table(dest)
	var dz: float = float(opts.get("dest_z", -1.0))
	if opts.get("fly", false):
		return _fly(u, dest, dz, max_inches, null)
	if opts.get("straight", false):
		return _shove(u, dest, max_inches)
	var legs := _route(u, dest, dz, opts, null)
	return _walk(u, legs, max_inches, opts, null)

func plan_charge(u: TTUnit, target: TTUnit, max_inches: float, opts: Dictionary = {}) -> Dictionary:
	if opts.get("fly", false):
		return _fly(u, target.pos, target.elev, max_inches, target)
	var legs := _route(u, target.pos, target.elev, opts, target)
	return _walk(u, legs, max_inches, opts, target)

# ── Routes: the search, pulled straight ──────────────────────────────────────

## The legs from the unit to dest: [{"kind": "walk", "s": surface id or -1, "a", "ah", "b",
## "bh"} | {"kind": "up" | "down", ..., "d"} | {"kind": "gap", ..., "g"}].
func _route(u: TTUnit, dest: Vector2, dz: float, opts: Dictionary, target: TTUnit) -> Array:
	var t := terrain
	var p0 := u.pos
	var h0 := u.elev
	var s0: Array = t.stand_at(p0, h0)
	var sid0: int = s0[1] if not s0.is_empty() and absf(float(s0[0]) - h0) <= LEVEL else 0
	var goal: Array = t.stand_at(dest, target.elev if target != null else (dz if dz >= 0.0 else h0))
	var ctx := _context(u, dest, goal, opts, target)
	if not goal.is_empty() and int(goal[1]) == sid0 and _seg_ok(sid0, p0, dest, ctx):
		return [{"kind": "walk", "s": sid0, "a": p0, "ah": h0, "b": dest, "bh": float(goal[0])}]
	var start := t.node_at(p0, h0)
	if start < 0:
		return []
	var gh: float = float(goal[0]) if not goal.is_empty() else (dz if dz >= 0.0 else 0.0)
	var end := t.node_at(dest, gh)
	if end < 0:
		end = _nearest_node(dest)
	if end < 0:
		return []
	var off := _switch_off(u, ctx, opts, target, start)
	var ids := t.astar.get_id_path(start, end, true) if start != end else PackedInt64Array([start])
	for id in off:
		t.astar.set_point_disabled(id, false)
	if ids.is_empty():
		return []
	# Waypoints: the exact start, the nodes, the exact destination when it was reached.
	var wp: Array = [{"p": p0, "h": h0, "s": sid0, "link": -1}]
	for i in range(1, ids.size()):
		var id: int = ids[i]
		if t.links.has(id):
			wp.append({"p": Vector2.ZERO, "h": 0.0, "s": -2, "link": id})
		else:
			wp.append({"p": t.node_xy[id], "h": t.node_h[id], "s": t.node_s[id], "link": -1})
	if int(ids[ids.size() - 1]) == end and not goal.is_empty() and t.node_s[end] == int(goal[1]):
		if wp.size() > 1 and wp[-1].link < 0 and wp[-1].p.distance_to(dest) < CELL * 1.5:
			wp[-1] = {"p": dest, "h": float(goal[0]), "s": int(goal[1]), "link": -1}
		elif wp[-1].link < 0:
			wp.append({"p": dest, "h": float(goal[0]), "s": int(goal[1]), "link": -1})
	return _legs(wp, ctx)

## What a route keeps clear of: other units' bases on their levels, and pieces with an
## avoided trait (except one the destination is in).
func _context(u: TTUnit, dest: Vector2, goal: Array, opts: Dictionary, target: TTUnit) -> Dictionary:
	var discs: Array = []
	for o in units:
		if o == u or o == target or o.removed or not o.deployed:
			continue
		discs.append({"pos": o.pos, "h": o.elev, "r": 2.0 * BASE_RADIUS})
	var avoid: Array = []
	var gz: float = float(goal[0]) if not goal.is_empty() else 0.0
	for tr in opts.get("avoid", []):
		for i in terrain.pieces.size():
			var pc: Dictionary = terrain.pieces[i]
			if not pc.traits.has(tr) or avoid.has(i):
				continue
			if Geometry2D.is_point_in_polygon(dest, pc.poly) and gz >= pc.base - 0.01 and gz <= pc.height + 0.01:
				continue
			avoid.append(i)
	return {"discs": discs, "avoid": avoid}

## Switches off the graph nodes a query may not use; returns them, to switch back on.
func _switch_off(u: TTUnit, ctx: Dictionary, opts: Dictionary, _target: TTUnit, start: int) -> Array:
	var t := terrain
	var off: Array = []
	for d in ctx.discs:
		var c: Vector2 = d.pos
		var r: float = d.r
		var x0 := clampi(floori((c.x - r) / CELL), 0, t.cols - 1)
		var x1 := clampi(floori((c.x + r) / CELL), 0, t.cols - 1)
		var y0 := clampi(floori((c.y - r) / CELL), 0, t.rows - 1)
		var y1 := clampi(floori((c.y + r) / CELL), 0, t.rows - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				for n in t.cell_nodes[y * t.cols + x]:
					if n != start and absf(t.node_h[n] - float(d.h)) < 2.0 * BASE_RADIUS and t.node_xy[n].distance_to(c) < r - 1e-4:
						off.append(n)
	for i in ctx.avoid:
		for n in t.piece_nodes[i]:
			if n != start:
				off.append(n)
	var free_drop: float = float(opts.get("free_drop", INF))
	var max_jump: float = float(opts.get("max_jump", INF))
	var free_gap: float = float(opts.get("free_gap", 0.0))
	var max_gap: float = float(opts.get("max_gap", 0.0))
	if not opts.get("jumps", true):
		max_jump = minf(max_jump, free_drop)
		max_gap = minf(max_gap, free_gap)
	for e in t.downs:
		if float(e[0]) <= max_jump + 1e-4:
			break
		off.append(e[1])
	for e in t.gaps:
		if float(e[0]) <= max_gap + 1e-4:
			break
		off.append(e[1])
	# No face climbs: up only by stairs, ramps and ladders.
	if not bool(opts.get("climb_faces", true)):
		off.append_array(t.climbs)
	# Doors: an open one is walked through; a shut one is opened on the way when the rules
	# say what that costs, else it is wall.
	var can_open := float(opts.get("door_cost", -1.0)) >= 0.0
	for di in t.doors.size():
		var d: Dictionary = t.doors[di]
		if d.opening:
			continue
		if door_open(str(d.id)):
			off.append_array(d.shut_links)
		else:
			off.append_array(d.open_links)
			if not can_open:
				off.append_array(d.shut_links)
				off.append_array(d.through)
	for id in off:
		t.astar.set_point_disabled(id, true)
	return off

func _nearest_node(p: Vector2) -> int:
	var t := terrain
	var cx := clampi(floori(p.x / CELL), 0, t.cols - 1)
	var cy := clampi(floori(p.y / CELL), 0, t.rows - 1)
	for r in range(0, 12):
		var best := -1
		var bd := INF
		for y in range(cy - r, cy + r + 1):
			for x in range(cx - r, cx + r + 1):
				if x < 0 or y < 0 or x >= t.cols or y >= t.rows:
					continue
				for n in t.cell_nodes[y * t.cols + x]:
					var d := t.node_xy[n].distance_to(p) + t.node_h[n] * 0.01
					if d < bd:
						bd = d
						best = n
		if best >= 0:
			return best
	return -1

## Waypoints into legs: climbs, drops and gaps where the search went through a connector,
## walks between, pulled straight along each surface.
func _legs(wp: Array, ctx: Dictionary) -> Array:
	var t := terrain
	var legs: Array = []
	var run: Array = [wp[0]]
	var i := 1
	while i < wp.size():
		var w: Dictionary = wp[i]
		if w.link >= 0:
			var info: Dictionary = t.links[w.link]
			var a: Dictionary = run[-1]
			# Through a doorway: past the connector (and its pad) to the place beyond.
			var j := i + 1
			while info.kind == "door" and j < wp.size() and wp[j].link >= 0 and t.links[wp[j].link].kind == "door_pad":
				j += 1
			var nxt: Dictionary = wp[j] if j < wp.size() else {}
			if nxt.is_empty() or nxt.link >= 0:
				break
			_flush(run, legs, ctx)
			var leg := {"kind": info.kind, "a": a.p, "ah": a.h, "b": nxt.p, "bh": nxt.h, "d": info.d, "g": info.g,
				"sa": a.s, "sb": nxt.s, "ladder": bool(info.get("ladder", false)), "doors": info.get("doors", [])}
			if info.kind == "door":
				var dd: Dictionary = t.doors[int(info.door)]
				leg["door"] = int(info.door)
				leg["mid"] = dd.mid
				leg["mz"] = float(dd.lo)
			legs.append(leg)
			run = [{"p": leg.b, "h": nxt.h, "s": nxt.s, "link": -1}]
			i = j + 1
			continue
		run.append(w)
		i += 1
	_flush(run, legs, ctx)
	_straighten(legs, ctx)
	return legs

## Each climb or drop crosses the edge where the straight line from the point before it to
## the point after it does, when that line is clear; else at the edges nearest the cells
## the search went through.
func _straighten(legs: Array, ctx: Dictionary) -> void:
	var i := 0
	while i < legs.size():
		var leg: Dictionary = legs[i]
		if leg.kind == "gap":
			_straighten_gap(legs, i, ctx)
			i += 1
			continue
		if leg.kind != "up" and leg.kind != "down":
			i += 1
			continue
		var prev: Dictionary = legs[i - 1] if i > 0 and legs[i - 1].kind == "walk" else {}
		var nxt: Dictionary = legs[i + 1] if i + 1 < legs.size() and legs[i + 1].kind == "walk" else {}
		var done := false
		if not prev.is_empty() and not nxt.is_empty() and prev.s >= 0 and nxt.s >= 0:
			var cross := _crossing(prev.a, nxt.b, leg)
			if not cross.is_empty() and _seg_ok(leg.sa, prev.a, cross[0], ctx) and _seg_ok(leg.sb, cross[1], nxt.b, ctx):
				prev.b = cross[0]
				leg.a = cross[0]
				leg.b = cross[1]
				nxt.a = cross[1]
				done = true
		if not done:
			var was_a: Vector2 = leg.a
			var was_b: Vector2 = leg.b
			_tighten(leg, leg.sa, leg.sb)
			if not prev.is_empty() and (leg.a as Vector2).distance_to(was_a) > 1e-4:
				legs.insert(i, {"kind": "walk", "s": leg.sa, "a": was_a, "ah": leg.ah, "b": leg.a, "bh": leg.ah})
				i += 1
			elif prev.is_empty() and (leg.a as Vector2).distance_to(was_a) > 1e-4:
				legs.insert(i, {"kind": "walk", "s": leg.sa, "a": was_a, "ah": leg.ah, "b": leg.a, "bh": leg.ah})
				i += 1
			if (leg.b as Vector2).distance_to(was_b) > 1e-4:
				legs.insert(i + 1, {"kind": "walk", "s": leg.sb, "a": leg.b, "ah": leg.bh, "b": was_b, "bh": leg.bh})
		i += 1

## A jump across a gap takes off and lands where the straight line from the point before it
## to the point after it leaves the one surface and reaches the other, when that line is
## clear; the gap is then measured along it.
func _straighten_gap(legs: Array, i: int, ctx: Dictionary) -> void:
	var leg: Dictionary = legs[i]
	if i == 0 or i + 1 >= legs.size() or legs[i - 1].kind != "walk" or legs[i + 1].kind != "walk":
		return
	var prev: Dictionary = legs[i - 1]
	var nxt: Dictionary = legs[i + 1]
	if prev.s < 0 or nxt.s < 0:
		return
	var a: Vector2 = prev.a
	var b: Vector2 = nxt.b
	var n := ceili(a.distance_to(b) / 0.05)
	if n <= 0:
		return
	var last_a := -1
	for k in n + 1:
		if _on_level(a.lerp(b, float(k) / n), leg.sa, leg.ah):
			last_a = k
		elif last_a >= 0:
			break
	if last_a < 0 or last_a >= n:
		return
	for k in range(last_a + 1, n + 1):
		var q := a.lerp(b, float(k) / n)
		if _on_level(q, leg.sb, leg.bh):
			var off := a.lerp(b, float(last_a) / n)
			var g := off.distance_to(q)
			if g > TTTerrain.GAP_SCAN or not _seg_ok(leg.sa, a, off, ctx) or not _seg_ok(leg.sb, q, b, ctx):
				return
			prev.b = off
			leg.a = off
			leg.b = q
			leg.g = g
			nxt.a = q
			return
		if _on_level(q, leg.sa, leg.ah):
			return

## Where the line a-b crosses the edge of the higher surface of a climb or drop:
## [point on the first surface, point on the second], or [] if the line does not cross
## that edge within a couple of inches, or crosses it where no climb is allowed. Up: the
## first point on the high surface and the last on the low one before it. Down: the last
## point on the high surface and the first on the low one after it (the low one may run on
## underneath, as the ground under a deck does).
func _crossing(a: Vector2, b: Vector2, leg: Dictionary) -> Array:
	var n := ceili(a.distance_to(b) / 0.05)
	if n <= 0:
		return []
	var step := a.distance_to(b) / n
	var up: bool = leg.kind == "up"
	var lo_s: int = leg.sa if up else leg.sb
	var lo_h: float = leg.ah if up else leg.bh
	var hi_s: int = leg.sb if up else leg.sa
	var hi_h: float = leg.bh if up else leg.ah
	var on_lo: Array = []
	var on_hi: Array = []
	for k in n + 1:
		var q := a.lerp(b, float(k) / n)
		on_lo.append(_on_level(q, lo_s, lo_h))
		on_hi.append(_on_level(q, hi_s, hi_h))
	if up:
		var kh := on_hi.find(true)
		if kh <= 0:
			return []
		var kl := -1
		for k in range(kh - 1, -1, -1):
			if on_lo[k]:
				kl = k
				break
		if kl < 0 or (kh - kl) * step > 2.0:
			return []
		var low := a.lerp(b, float(kl) / n)
		var high := a.lerp(b, float(kh) / n)
		# A climb the search made by a ladder stays on the ladder: no face elsewhere instead.
		if not terrain.can_climb(low, high, hi_s, lo_h, hi_h, not bool(leg.get("ladder", false))):
			return []
		return [low, high]
	var last_hi := -1
	for k in n + 1:
		if on_hi[k]:
			last_hi = k
		elif last_hi >= 0:
			break
	if last_hi < 0 or last_hi >= n:
		return []
	for k in range(last_hi + 1, n + 1):
		if (k - last_hi) * step > 2.0:
			return []
		if on_lo[k]:
			var top := a.lerp(b, float(last_hi) / n)
			var foot := a.lerp(b, float(k) / n)
			# Down a ladder is climbed where the ladder is, not off an edge beside it.
			if bool(leg.get("ladder", false)) and not terrain.can_climb(foot, top, hi_s, lo_h, hi_h, false):
				return []
			return [top, foot]
		if on_hi[k]:
			return []
	return []

func _on_level(q: Vector2, sid: int, h: float) -> bool:
	var s := terrain.stand_at(q, h)
	return not s.is_empty() and int(s[1]) == sid and absf(float(s[0]) - h) <= LEVEL

## A climb or drop between two cell centres, moved to the very edges: the low end where a
## base just fits beside the wall, the high end just over the top's edge.
func _tighten(leg: Dictionary, sa: int, sb: int) -> void:
	var t := terrain
	var low_first: bool = leg.ah < leg.bh
	var lo_p: Vector2 = leg.a if low_first else leg.b
	var hi_p: Vector2 = leg.b if low_first else leg.a
	var lo_h: float = leg.ah if low_first else leg.bh
	var hi_s: int = sb if low_first else sa
	var lo_s: int = sa if low_first else sb
	var dir := hi_p - lo_p
	var n := ceili(dir.length() / 0.05)
	if n <= 0:
		return
	var best_lo := lo_p
	for k in range(1, n + 1):
		var q := lo_p.lerp(hi_p, float(k) / n)
		var s := t.stand_at(q, lo_h)
		if s.is_empty() or int(s[1]) != lo_s or absf(float(s[0]) - lo_h) > LEVEL:
			break
		best_lo = q
	var best_hi := hi_p
	if hi_s >= 0:
		var poly: PackedVector2Array = t.surfaces[hi_s].poly
		for k in range(n, -1, -1):
			var q := lo_p.lerp(hi_p, float(k) / n)
			if TTTerrain.distance_to_poly(q, poly) > 1e-3:
				break
			best_hi = q
	if low_first:
		leg.a = best_lo
		leg.b = best_hi
	else:
		leg.a = best_hi
		leg.b = best_lo

## Turns a run of waypoints on surfaces into walk legs, pulling each stretch on one surface
## tight: from each point, on to the furthest later one in a straight line.
func _flush(run: Array, legs: Array, ctx: Dictionary) -> void:
	var k := 0
	while k < run.size() - 1:
		var a: Dictionary = run[k]
		var best := k + 1
		if a.s >= 0:
			var j := k + 2
			var misses := 0
			while j < run.size() and misses < 6:
				if run[j].s == a.s and _same_surface(run, k, j) and _seg_ok(a.s, a.p, run[j].p, ctx):
					best = j
					misses = 0
				else:
					misses += 1
				j += 1
		var b: Dictionary = run[best]
		legs.append({"kind": "walk", "s": a.s if a.s == b.s else -1, "a": a.p, "ah": a.h, "b": b.p, "bh": b.h})
		k = best

func _same_surface(run: Array, from: int, to: int) -> bool:
	for i in range(from + 1, to + 1):
		if run[i].s != run[from].s:
			return false
	return true

## Can a base slide straight from a to b on surface sid, clear of what blocks it there?
func _seg_ok(sid: int, a: Vector2, b: Vector2, ctx: Dictionary) -> bool:
	var t := terrain
	var box := Rect2(a, Vector2.ZERO).expand(b)
	var s: Dictionary = t.surfaces[sid]
	var lo_h: float = s.h
	var hi_h: float = s.h
	if sid == 0:
		for i in t.ground_block:
			var pc: Dictionary = t.pieces[i]
			if not (pc.gbbox as Rect2).intersects(box, true):
				continue
			if not _clear_of(a, b, pc.poly, 0.0 if not pc.slope.is_empty() else BASE_RADIUS):
				return false
	else:
		var poly: PackedVector2Array = s.poly
		if TTTerrain.distance_to_poly(a, poly) > 1e-3 or TTTerrain.distance_to_poly(b, poly) > 1e-3:
			return false
		if t.pieces[s.piece].shape == "polygon":
			for i in poly.size():
				var hit: Variant = Geometry2D.segment_intersects_segment(a, b, poly[i], poly[(i + 1) % poly.size()])
				if hit != null and (hit as Vector2).distance_to(a) > 1e-3 and (hit as Vector2).distance_to(b) > 1e-3:
					return false
		if s.kind == "slope":
			lo_h = minf(t.surface_height(s, a), t.surface_height(s, b))
			hi_h = maxf(t.surface_height(s, a), t.surface_height(s, b))
		for i in s.obst:
			if (t.pieces[i].gbbox as Rect2).intersects(box, true) and not _clear_of(a, b, t.pieces[i].poly, BASE_RADIUS):
				return false
	if not t.walled.is_empty() and not _walls_clear(a, b, lo_h, hi_h, box):
		return false
	for d in ctx.discs:
		var h: float = d.h
		if h < lo_h - 2.0 * BASE_RADIUS or h > hi_h + 2.0 * BASE_RADIUS:
			continue
		var c: Vector2 = d.pos
		var r: float = d.r
		var near := Geometry2D.get_closest_point_to_segment(c, a, b)
		if near.distance_to(c) < r - 1e-4 and not (a.distance_to(c) < r and near.is_equal_approx(a)):
			return false
	for i in ctx.avoid:
		var pc: Dictionary = t.pieces[i]
		if hi_h < pc.base - 0.01 or lo_h > pc.height + 0.01:
			continue
		if (pc.bbox as Rect2).intersects(box, true) and TTTerrain.segment_hits(a, b, pc.poly):
			return false
	return true

## Does a base sliding from a to b on a level from lo_h to hi_h keep clear of every wall
## (doorways too: a move goes through a doorway only by its connector)?
func _walls_clear(a: Vector2, b: Vector2, lo_h: float, hi_h: float, box: Rect2) -> bool:
	var t := terrain
	for i in t.walled:
		var pc: Dictionary = t.pieces[i]
		if not (pc.gbbox as Rect2).grow(TTTerrain.WALL_GAP).intersects(box, true):
			continue
		if pc.height <= lo_h + TTTerrain.STEP or pc.base >= hi_h + TTTerrain.HEADROOM - 1e-4:
			continue
		var poly: PackedVector2Array = pc.poly
		var near := INF
		for k in poly.size():
			var cp := Geometry2D.get_closest_points_between_segments(a, b, poly[k], poly[(k + 1) % poly.size()])
			near = minf(near, (cp[0] as Vector2).distance_to(cp[1]))
		if near >= TTTerrain.WALL_GAP - 1e-4:
			continue
		# One that starts nearer may slide along or away, never nearer, never across.
		var da := TTTerrain._distance_to_outline(a, poly)
		if near < 1e-4 or near < da - 1e-4 or TTTerrain._distance_to_outline(a.lerp(b, 0.05), poly) < da - 1e-4:
			return false
	return true

## Does a base sliding from a to b keep r clear of the polygon? One that starts closer (at
## the edge of a piece) may slide along or away, never closer.
static func _clear_of(a: Vector2, b: Vector2, poly: PackedVector2Array, r: float) -> bool:
	var d := TTTerrain.segment_distance(a, b, poly)
	if r <= 0.0:
		return d > 0.0 or (Geometry2D.is_point_in_polygon(a, poly) and false)
	if d >= r - 1e-4:
		return true
	var da := TTTerrain.distance_to_poly(a, poly)
	return da < r and d >= da - 1e-4 and TTTerrain.distance_to_poly(a.lerp(b, 0.05), poly) >= da - 1e-4

# ── Walking a route, by the rules' numbers ───────────────────────────────────

## Follows legs up to max_inches, measuring what they cross. Climbing counts across plus
## up; a drop up to free_drop counts across plus down, beyond it (to max_jump) it is a jump
## that costs only the way across if made; a gap up to free_gap is walked, beyond it (to
## max_gap) jumped. Entering a cap_trait piece caps the whole move. A move that would end
## too close to another unit backs off in quarter inches.
func _walk(u: TTUnit, legs: Array, max_inches: float, opts: Dictionary, target: TTUnit) -> Dictionary:
	var t := terrain
	var ignore: Array = opts.get("ignore", [])
	var cap_trait: String = opts.get("cap_trait", "")
	var cap: float = float(opts.get("cap", INF))
	var free_drop: float = float(opts.get("free_drop", INF))
	var max_jump: float = float(opts.get("max_jump", INF))
	var free_gap: float = float(opts.get("free_gap", 0.0))
	var max_gap: float = float(opts.get("max_gap", 0.0))
	var door_cost: float = float(opts.get("door_cost", -1.0))
	var use_cap := cap_trait != "" and not ignore.has(cap_trait)
	var limit := max_inches
	var p0 := u.pos
	var h0 := u.elev
	if use_cap and traits_at(p0, h0).has(cap_trait):
		limit = minf(limit, cap)
	# Samples walked: point, height, cost so far, traits there, and whether it can be
	# backed off to smoothly from the next one (same walk).
	var pts: Array = [p0]
	var hs: Array = [h0]
	var cum: Array = [0.0]
	var trs: Array = [[]]
	var smooth: Array = [false]
	var jumps: Array = []
	var jump_at: Array = []
	var steps: Array = []
	var step_at: Array = []
	# Doors opened on the way, and where in the walk.
	var opened: Array = []
	var opened_at: Array = []
	var spent := 0.0
	var at := p0
	var ah := h0
	var contact := target != null and _touching(p0, h0, target)
	var stop := contact
	for leg in legs:
		if stop:
			break
		match str(leg.kind):
			"walk":
				var a: Vector2 = leg.a
				var b: Vector2 = leg.b
				var t_end := 1.0
				if target != null:
					var tc := _contact_t(a, b, target)
					if tc >= 0.0:
						t_end = tc
				var n := maxi(1, ceili(a.distance_to(b) * t_end / STEP))
				for k in range(1, n + 1):
					var f := t_end * k / n
					var q := a.lerp(b, f)
					var qh := _height_on(leg, q, f)
					var cost := _len3(at, ah, q, qh)
					var tr := traits_at(q, qh)
					if use_cap and tr.has(cap_trait) and limit > cap:
						if spent + cost > cap + 0.001:
							stop = true
							break
						limit = cap
					if spent + cost > limit + 0.001:
						var frac := (limit - spent) / cost if cost > 1e-6 else 0.0
						if frac > 1e-4:
							q = at.lerp(q, frac)
							qh = lerpf(ah, qh, frac)
							pts.append(q)
							hs.append(qh)
							cum.append(limit)
							trs.append(traits_at(q, qh))
							smooth.append(true)
							spent = limit
							at = q
							ah = qh
						stop = true
						break
					spent += cost
					at = q
					ah = qh
					pts.append(q)
					hs.append(qh)
					cum.append(spent)
					trs.append(tr)
					smooth.append(true)
					if target != null and k == n and t_end < 1.0:
						contact = true
						stop = true
			"up":
				var shut_doors := _shut_on(leg, opened)
				var cost := (leg.a as Vector2).distance_to(leg.b) + float(leg.d) + maxf(door_cost, 0.0) * shut_doors.size()
				if spent + cost > limit + 0.001:
					stop = true
				else:
					spent += cost
					_open_on(shut_doors, opened, opened_at, pts.size())
					steps.append({"kind": "climb", "at": leg.a, "z": leg.ah, "to": leg.b, "to_z": leg.bh, "height": leg.d, "cost": cost})
					step_at.append(pts.size())
					at = leg.b
					ah = leg.bh
					_sample(pts, hs, cum, trs, smooth, at, ah, spent)
			"down":
				var d: float = leg.d
				var across := (leg.a as Vector2).distance_to(leg.b)
				var cost := across + d
				var jump := {}
				var by_ladder: bool = leg.get("ladder", false)
				var shut_doors := _shut_on(leg, opened)
				if d > max_jump + 1e-4 and not by_ladder:
					stop = true
				else:
					if d > free_drop + 1e-4 and not by_ladder:
						cost = across
						jump = {"kind": "drop", "at": leg.a, "at_z": leg.ah, "bottom": leg.b, "bottom_z": leg.bh, "height": d, "length": d}
					cost += maxf(door_cost, 0.0) * shut_doors.size()
					if spent + cost > limit + 0.001:
						stop = true
					else:
						spent += cost
						_open_on(shut_doors, opened, opened_at, pts.size())
						if not jump.is_empty():
							jumps.append(jump)
							jump_at.append(pts.size())
						var sk := "jump" if not jump.is_empty() else ("climb_down" if by_ladder and d > free_drop + 1e-4 else "drop")
						steps.append({"kind": sk, "at": leg.a, "z": leg.ah,
							"to": leg.b, "to_z": leg.bh, "height": d, "cost": cost})
						step_at.append(pts.size())
						at = leg.b
						ah = leg.bh
						_sample(pts, hs, cum, trs, smooth, at, ah, spent)
			"gap":
				var g: float = leg.g
				var across := (leg.a as Vector2).distance_to(leg.b)
				var cost := across
				var jump := {}
				if g > max_gap + 1e-4 and g > free_gap + 1e-4:
					stop = true
				else:
					if g > free_gap + 1e-4:
						cost = maxf(0.0, across - g)
						var mid := (leg.a as Vector2).lerp(leg.b, 0.5)
						var under := -1.0
						for lv in t.levels_at(mid):
							if lv < float(leg.ah) - LEVEL:
								under = lv
						jump = {"kind": "gap", "at": leg.a, "at_z": leg.ah, "land": leg.b, "land_z": leg.bh,
							"bottom": mid, "bottom_z": maxf(under, 0.0), "height": float(leg.ah) - maxf(under, 0.0), "length": g}
					var shut_doors := _shut_on(leg, opened)
					cost += maxf(door_cost, 0.0) * shut_doors.size()
					if spent + cost > limit + 0.001:
						stop = true
					else:
						spent += cost
						_open_on(shut_doors, opened, opened_at, pts.size())
						if not jump.is_empty():
							jumps.append(jump)
							jump_at.append(pts.size())
						steps.append({"kind": "leap" if not jump.is_empty() else "gap", "at": leg.a, "z": leg.ah,
							"to": leg.b, "to_z": leg.bh, "height": g, "cost": cost})
						step_at.append(pts.size())
						at = leg.b
						ah = leg.bh
						_sample(pts, hs, cum, trs, smooth, at, ah, spent)
			"door":
				# Through a doorway, by its middle; a shut door is opened on the way, for
				# door_cost more, and only whole.
				var mid: Vector2 = leg.mid
				var mz: float = leg.mz
				var b: Vector2 = leg.b
				var bh: float = leg.bh
				var half := _len3(at, ah, mid, mz)
				var cost := half + _len3(mid, mz, b, bh)
				var shut_doors := _shut_on({"doors": [int(leg.door)]}, opened)
				if not shut_doors.is_empty() and door_cost < 0.0:
					stop = true
				else:
					cost += maxf(door_cost, 0.0) * shut_doors.size()
					if spent + cost > limit + 0.001:
						stop = true
					else:
						_open_on(shut_doors, opened, opened_at, pts.size())
						steps.append({"kind": "door", "at": mid, "z": mz, "to": b, "to_z": bh, "door": str(t.doors[int(leg.door)].id),
							"opens": not shut_doors.is_empty(), "height": 0.0, "cost": cost})
						step_at.append(pts.size())
						spent += cost
						_sample(pts, hs, cum, trs, smooth, mid, mz, spent - (cost - half))
						at = b
						ah = bh
						_sample(pts, hs, cum, trs, smooth, at, ah, spent)
	var end_i := pts.size() - 1
	var end_p: Vector2 = pts[end_i]
	var end_h: float = hs[end_i]
	var end_c: float = cum[end_i]
	if target != null:
		if not contact:
			end_i = 0
			end_p = p0
			end_h = h0
			end_c = 0.0
	elif not _can_end(u, end_p, end_h):
		# Back off along the way walked, a quarter inch at a time; past a climb, drop or
		# jump, to the point before it.
		var found := false
		var i := end_i
		var off := 0.25
		while i > 0 and not found:
			var a: Vector2 = pts[i - 1]
			var b: Vector2 = pts[i]
			if smooth[i]:
				var seg := a.distance_to(b)
				while off <= seg + 1e-6:
					var f := 1.0 - off / seg if seg > 1e-9 else 0.0
					var q := a.lerp(b, f)
					var qh := lerpf(hs[i - 1], hs[i], f)
					if _can_end(u, q, qh):
						end_i = i - 1
						end_p = q
						end_h = qh
						end_c = lerpf(cum[i - 1], cum[i], f)
						found = true
						break
					off += 0.25
				off -= seg
			else:
				if _can_end(u, a, hs[i - 1]):
					end_i = i - 1
					end_p = a
					end_h = hs[i - 1]
					end_c = cum[i - 1]
					found = true
				off = 0.25
			i -= 1
		if not found:
			end_i = 0
			end_p = p0
			end_h = h0
			end_c = 0.0
	var path: Array = []
	var heights: Array = []
	var crossed: Array = []
	for k in end_i + 1:
		path.append(pts[k])
		heights.append(hs[k])
		if k > 0:
			for tr in trs[k]:
				if not crossed.has(tr) and not ignore.has(tr):
					crossed.append(tr)
	if path[-1] != end_p or absf(heights[-1] - end_h) > 1e-5:
		path.append(end_p)
		heights.append(end_h)
		for tr in traits_at(end_p, end_h):
			if not crossed.has(tr) and not ignore.has(tr):
				crossed.append(tr)
	var kept_jumps: Array = []
	for k in jumps.size():
		if jump_at[k] <= end_i:
			jumps[k]["i"] = jump_at[k]
			kept_jumps.append(jumps[k])
	var kept_steps: Array = []
	for k in steps.size():
		if step_at[k] <= end_i:
			kept_steps.append(steps[k])
	var kept_doors: Array = []
	for k in opened.size():
		if opened_at[k] <= end_i:
			var dd: Dictionary = t.doors[int(opened[k])]
			kept_doors.append({"id": str(dd.id), "at": dd.mid, "z": float(dd.lo), "i": opened_at[k]})
	var out := {"end": end_p, "end_z": end_h, "inches": end_c, "path": path, "heights": heights,
		"crossed": crossed, "jumps": kept_jumps, "steps": kept_steps, "doors": kept_doors}
	if target != null:
		out["ok"] = contact
	return out

## The doors a leg passes that are shut now and not yet opened on this walk.
func _shut_on(leg: Dictionary, opened: Array) -> Array:
	var out: Array = []
	for di in leg.get("doors", []):
		if not opened.has(di) and not door_open(str(terrain.doors[int(di)].id)):
			out.append(int(di))
	return out

func _open_on(shut_doors: Array, opened: Array, opened_at: Array, at: int) -> void:
	for di in shut_doors:
		opened.append(di)
		opened_at.append(at)

func _sample(pts: Array, hs: Array, cum: Array, trs: Array, smooth: Array, p: Vector2, h: float, c: float) -> void:
	pts.append(p)
	hs.append(h)
	cum.append(c)
	trs.append(traits_at(p, h))
	smooth.append(false)

func _height_on(leg: Dictionary, q: Vector2, f: float) -> float:
	var sid: int = leg.s
	if sid >= 0:
		return terrain.surface_height(terrain.surfaces[sid], q)
	return lerpf(leg.ah, leg.bh, f)

static func _len3(a: Vector2, ah: float, b: Vector2, bh: float) -> float:
	var flat := a.distance_to(b)
	var dz := bh - ah
	return flat if absf(dz) < 1e-6 else sqrt(flat * flat + dz * dz)

func _touching(p: Vector2, h: float, target: TTUnit) -> bool:
	return p.distance_to(target.pos) <= 2.0 * BASE_RADIUS + 0.001 and absf(h - target.elev) <= LEVEL

## The first fraction of a-b at which a base there touches the target's (on its level),
## or -1.
func _contact_t(a: Vector2, b: Vector2, target: TTUnit) -> float:
	var r := 2.0 * BASE_RADIUS
	var d := b - a
	var f := a - target.pos
	var aa := d.dot(d)
	if aa < 1e-12:
		return 0.0 if f.length() <= r + 0.001 else -1.0
	var bb := 2.0 * f.dot(d)
	var cc := f.dot(f) - r * r
	var disc := bb * bb - 4.0 * aa * cc
	if disc < 0.0:
		return -1.0
	var t0 := (-bb - sqrt(disc)) / (2.0 * aa)
	if t0 < 0.0:
		return 0.0 if cc <= 0.0 else -1.0
	return t0 if t0 <= 1.0 else -1.0

## Could the move end here: a surface at this height, clear of other units?
func _can_end(u: TTUnit, p: Vector2, h: float) -> bool:
	if not terrain.on_table(p):
		return false
	if not terrain.is_open():
		var ok := false
		for lv in terrain.levels_at(p):
			if absf(lv - h) <= 0.05:
				ok = true
				break
		if not ok:
			return false
	return not _crowded(u, p, h)

# ── Flying and shoving ───────────────────────────────────────────────────────

## Flying: straight over terrain and units, counting the straight distance, ending on a
## surface clear of others (backing off along the line if it must).
func _fly(u: TTUnit, dest: Vector2, dz: float, max_inches: float, target: TTUnit) -> Dictionary:
	var p0 := u.pos
	var h0 := u.elev
	var want_h := height_at(dest, dz if dz >= 0.0 else -1.0)
	var to := dest - p0
	var full := _len3(p0, h0, dest, want_h)
	var d := minf(full, max_inches)
	if target != null:
		var tc := _contact_t(p0, dest, target)
		if tc < 0.0:
			return _still(p0, h0, false)
		var need := _len3(p0, h0, p0.lerp(dest, tc), lerpf(h0, want_h, tc))
		if need > max_inches + 0.001:
			return _still(p0, h0, false)
		var e := p0.lerp(dest, tc)
		var eh := lerpf(h0, want_h, tc)
		eh = height_at(e, eh)
		return {"ok": true, "end": e, "end_z": eh, "inches": need, "path": [p0, e], "heights": [h0, eh],
			"crossed": [], "jumps": [], "steps": []}
	if full <= 1e-4:
		return _still(p0, h0, null)
	while d > 0.0:
		var f := d / full
		var q := _on_table(p0 + to * f)
		var qh := height_at(q, lerpf(h0, want_h, f))
		if _can_end(u, q, qh) and not traits_at(q, qh).has("impassable"):
			return {"end": q, "end_z": qh, "inches": _len3(p0, h0, q, qh), "path": [p0, q], "heights": [h0, qh],
				"crossed": [], "jumps": [], "steps": []}
		d = maxf(0.0, d - 0.25)
	return _still(p0, h0, null)

func _still(p: Vector2, h: float, ok: Variant) -> Dictionary:
	var out := {"end": p, "end_z": h, "inches": 0.0, "path": [p], "heights": [h], "crossed": [], "jumps": [], "steps": []}
	if ok != null:
		out["ok"] = ok
	return out

## A shove (pushing): a straight line in the plan, following the unit's surface; off an
## edge it drops to the first surface below (a "drop" jump the rules turn into a fall),
## against a wall it stops.
func _shove(u: TTUnit, dest: Vector2, max_inches: float) -> Dictionary:
	var p0 := u.pos
	var h0 := u.elev
	var to := dest - p0
	var d := minf(to.length(), max_inches)
	if d <= 0.001:
		return _still(p0, h0, null)
	var dir := to.normalized()
	var at := p0
	var ah := h0
	var path: Array = [p0]
	var heights: Array = [h0]
	var jumps: Array = []
	var n := ceili(d / STEP)
	var air := false
	var last := p0
	var prev := p0
	var through := false
	var squeezed := false
	for k in range(1, n + 1):
		var q := _on_table(p0 + dir * (d * k / n))
		if not terrain.walled.is_empty():
			# A wall or a shut door stops it; an open doorway it goes through (nobody stops in
			# one, so a shove that would end there ends short of it).
			var cross := terrain.wall_cross(prev, q, ah)
			prev = q
			if cross.has(-1) or not _shut_on({"doors": cross}, []).is_empty():
				break
			if not cross.is_empty():
				through = true
			squeezed = not cross.is_empty() or terrain.by_wall(q, ah)
			if squeezed:
				last = q
				continue
		last = q
		var lv := terrain.levels_at(q) if not terrain.is_open() else [0.0]
		var same := -1.0
		var below := -1.0
		for h in lv:
			if absf(h - ah) <= LEVEL:
				same = h
			elif h < ah - LEVEL:
				below = h
		if same >= 0.0 and not air:
			at = q
			ah = same
		elif below >= 0.0:
			jumps.append({"kind": "drop", "at": at, "at_z": ah, "bottom": q, "bottom_z": below, "height": ah - below, "length": ah - below})
			at = q
			ah = below
			path.append(at)
			heights.append(ah)
			air = false
			break
		elif lv.is_empty() and not _wall_at(q, ah):
			# Over the edge, where no base stands: the shove goes on through the air.
			air = true
			continue
		else:
			break
		path.append(at)
		heights.append(ah)
	if squeezed and through and not air and jumps.is_empty():
		# Out through an open doorway onto nothing at this level: over the edge.
		var far := _on_table(last + dir * TTTerrain.WALL_GAP)
		var level_there := false
		var under_far := -1.0
		for h in terrain.levels_at(far):
			if absf(h - ah) <= LEVEL:
				level_there = true
			elif h < ah - LEVEL:
				under_far = h
		if not level_there and ah > LEVEL:
			jumps.append({"kind": "drop", "at": at, "at_z": ah, "bottom": far, "bottom_z": maxf(under_far, 0.0),
				"height": ah - maxf(under_far, 0.0), "length": ah - maxf(under_far, 0.0)})
	if air:
		var under := -1.0
		for h in terrain.levels_at(last):
			if h < ah - LEVEL:
				under = h
		jumps.append({"kind": "drop", "at": at, "at_z": ah, "bottom": last, "bottom_z": maxf(under, 0.0),
			"height": ah - maxf(under, 0.0), "length": ah - maxf(under, 0.0)})
	while path.size() > 1 and jumps.is_empty() and not _can_end(u, path[-1], heights[-1]):
		path.pop_back()
		heights.pop_back()
	var e: Vector2 = path[-1]
	return {"end": e, "end_z": heights[-1], "inches": p0.distance_to(e), "path": path, "heights": heights,
		"crossed": [], "jumps": jumps, "steps": []}

## Is something solid rising above height h at q?
func _wall_at(q: Vector2, h: float) -> bool:
	for i in terrain.cell_pieces[terrain.cell_index(q)]:
		var pc: Dictionary = terrain.pieces[i]
		if not Geometry2D.is_point_in_polygon(q, pc.poly):
			continue
		for iv in pc.occ:
			if iv[1] > h + LEVEL:
				return true
		if not pc.slope.is_empty() and pc.height > h + LEVEL:
			return true
	return false

func _crowded(u: TTUnit, at: Vector2, h: float) -> bool:
	for o in units:
		if o == u or o.removed or not o.deployed:
			continue
		# Exactly an inch apart is allowed; a point picked on screen carries float noise.
		if _edge(at.distance_to(o.pos) - 2.0 * BASE_RADIUS, h - o.elev) < CLEARANCE - 1e-3:
			return true
	return false

func _on_table(p: Vector2) -> Vector2:
	var s := terrain.size
	return Vector2(clampf(p.x, 0.0, s.x), clampf(p.y, 0.0, s.y))

# ── Previews (a screen asks; the rules never do) ─────────────────────────────

## The way a move toward dest (on level dest_z) would go and where it would stop:
## {"plan": plan_move up to max_inches, "full": the whole way, "inches", "wanted" (inches
## the whole way costs), "reached": bool}. Nothing moves and nothing is logged.
func route_preview(u: TTUnit, dest: Vector2, dest_z: float, max_inches: float, opts: Dictionary = {}) -> Dictionary:
	var o := opts.duplicate()
	o["dest_z"] = dest_z
	var full := plan_move(u, dest, INF, o)
	var plan := plan_move(u, dest, max_inches, o)
	var goal := terrain.stand_at(dest, dest_z if dest_z >= 0.0 else u.elev)
	var reached: bool = (full.end as Vector2).distance_to(dest) < 0.05 and (goal.is_empty() or absf(float(full.end_z) - float(goal[0])) < 0.1)
	return {"plan": plan, "full": full, "inches": plan.inches, "wanted": full.inches, "reached": reached}

## A charge as the rules would make it, without logging it.
func charge_preview(u: TTUnit, target: TTUnit, max_inches: float, opts: Dictionary = {}) -> Dictionary:
	return plan_charge(u, target, max_inches, opts)

## Every place reached from the ground under these options (the same ways as plan_move
## and reach: drops, gaps, face climbs and doors switched as the options say), from
## anywhere on the ground at once, however far, with nobody in the way: {node: true}.
## Nothing moves; the answer is kept for the same terrain, options and door state.
func ground_reach(u: TTUnit, opts: Dictionary = {}) -> Dictionary:
	var t := terrain
	var key := "%d|%s|%s" % [t.get_instance_id(), JSON.stringify(opts), JSON.stringify(door_state)]
	if _ground_cache.has(key):
		return _ground_cache[key]
	var off := _switch_off(u, {"discs": [], "avoid": []}, opts, null, -1)
	var seen := {}
	var queue: Array = []
	for n in t.node_h.size():
		if t.node_s[n] == 0 and not t.astar.is_point_disabled(n):
			seen[n] = true
			queue.append(n)
	var i := 0
	while i < queue.size():
		var n: int = queue[i]
		i += 1
		for m in t.astar.get_point_connections(n):
			if seen.has(m) or t.astar.is_point_disabled(m):
				continue
			seen[m] = true
			queue.append(m)
	for id in off:
		t.astar.set_point_disabled(id, false)
	var out := {}
	for n in seen:
		if not t.links.has(n):
			out[n] = true
	if _ground_cache.size() > 16:
		_ground_cache.clear()
	_ground_cache[key] = out
	return out

## Is the spot (level z, or the lowest there) a place reached from the ground under these
## options (ground_reach)?
func from_ground(u: TTUnit, at: Vector2, z: float = -1.0, opts: Dictionary = {}) -> bool:
	var s := terrain.stand_at(at, z)
	if s.is_empty():
		return false
	var n := terrain.node_at(at, float(s[0]))
	return n >= 0 and ground_reach(u, opts).has(n)

## How far the unit could get, for shading the table: the least cost to every surface cell
## within limit inches, by the rules' numbers in opts (climbs count up, drops over
## free_drop are jumps that cost only the way across, gaps over free_gap likewise).
## {"cells": {cell index: inches}, "heights": {cell index: height of the cheapest level},
## "spots": [[x, y, height, inches], ...] for every level reached, stacked ones too}.
func reach(u: TTUnit, limit: float, opts: Dictionary = {}) -> Dictionary:
	var t := terrain
	var start := t.node_at(u.pos, u.elev)
	var cells := {}
	var heights := {}
	if start < 0:
		return {"cells": cells, "heights": heights, "spots": []}
	var ctx := _context(u, u.pos, [], opts, null)
	var off := _switch_off(u, ctx, opts, null, start)
	var free_drop: float = float(opts.get("free_drop", INF))
	var free_gap: float = float(opts.get("free_gap", 0.0))
	var door_cost: float = maxf(float(opts.get("door_cost", 0.0)), 0.0)
	var dist := {start: u.pos.distance_to(t.node_xy[start])}
	var heap := _Heap.new()
	heap.push(dist[start], start)
	while not heap.empty():
		var top: Array = heap.pop()
		var d: float = top[0]
		var n: int = top[1]
		if d > float(dist.get(n, INF)) + 1e-6:
			continue
		if not t.links.has(n):
			var ci := t.cell_index(t.node_xy[n])
			if d < float(cells.get(ci, INF)):
				cells[ci] = d
				heights[ci] = t.node_h[n]
		for m in t.astar.get_point_connections(n):
			if t.astar.is_point_disabled(m):
				continue
			var cost := t.astar.get_point_position(n).distance_to(t.astar.get_point_position(m))
			if t.links.has(n):
				var info: Dictionary = t.links[n]
				# Leaving a connector: a jump down costs only the way across; so does a gap.
				# Down a ladder is climbed: it costs its height.
				if info.kind == "down" and float(info.d) > free_drop and not bool(info.get("ladder", false)):
					cost = 0.0
				elif info.kind == "gap" and float(info.g) > free_gap:
					cost = 0.0
			elif t.links.has(m) and t.links[m].kind == "gap" and float(t.links[m].g) > free_gap:
				cost = CELL * 0.5
			if t.links.has(m):
				# Opening a shut door on the way (its pad), or one a climb, drop or jump passes.
				if t.links[m].kind == "door_pad":
					cost = door_cost
				elif t.links[m].has("doors"):
					for di in t.links[m].doors:
						if not door_open(str(t.doors[int(di)].id)):
							cost += door_cost
			var nd := d + cost
			if nd > limit + CELL or nd >= float(dist.get(m, INF)):
				continue
			dist[m] = nd
			heap.push(nd, m)
	for id in off:
		t.astar.set_point_disabled(id, false)
	var spots: Array = []
	for n in dist:
		if not t.links.has(n) and float(dist[n]) <= limit:
			spots.append([t.node_xy[n].x, t.node_xy[n].y, t.node_h[n], dist[n]])
	spots.sort()
	return {"cells": cells, "heights": heights, "spots": spots}

## Nearest spot to p where a base can stand (on the level nearest z), spiralling out in
## quarter inches; for placing things on a map.
func free_spot(p: Vector2, z: float = -1.0, discs: Array = []) -> Vector3:
	var s := terrain.size
	p = Vector2(clampf(p.x, BASE_RADIUS, s.x - BASE_RADIUS), clampf(p.y, BASE_RADIUS, s.y - BASE_RADIUS))
	for ring in range(0, 80):
		var r := ring * 0.25
		var n := 1 if ring == 0 else 8 + ring * 2
		for k in n:
			var q := p + Vector2.from_angle(TAU * k / n) * r
			if q.x < BASE_RADIUS or q.y < BASE_RADIUS or q.x > s.x - BASE_RADIUS or q.y > s.y - BASE_RADIUS:
				continue
			var lv := terrain.stand_at(q, z)
			if lv.is_empty():
				continue
			var clear := true
			for d in discs:
				if q.distance_to(d.pos) < float(d.r):
					clear = false
			if clear:
				return Vector3(q.x, q.y, float(lv[0]))
	return Vector3(p.x, p.y, 0.0)

## Why a target is or isn't in cover, for the screen: {"cover": kind or "", "rays": n
## stopped of 9}.
func cover_report(target: TTUnit, from: TTUnit) -> Dictionary:
	return {"cover": cover_kind(target, from), "rays": 9 - _rays_clear(from, target)}

## A small binary heap of [priority, value], lowest first.
class _Heap:
	var items: Array = []

	func empty() -> bool:
		return items.is_empty()

	func push(pri: float, v: Variant) -> void:
		items.append([pri, v])
		var i := items.size() - 1
		while i > 0:
			var parent := (i - 1) >> 1
			if items[parent][0] <= items[i][0]:
				break
			var t: Array = items[parent]
			items[parent] = items[i]
			items[i] = t
			i = parent

	func pop() -> Array:
		var top: Array = items[0]
		var last: Array = items.pop_back()
		if not items.is_empty():
			items[0] = last
			var i := 0
			var n := items.size()
			while true:
				var l := 2 * i + 1
				var r := l + 1
				var m := i
				if l < n and items[l][0] < items[m][0]:
					m = l
				if r < n and items[r][0] < items[m][0]:
					m = r
				if m == i:
					break
				var t: Array = items[m]
				items[m] = items[i]
				items[i] = t
				i = m
		return top
