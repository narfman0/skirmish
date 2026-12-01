## A table's terrain as data, and what follows from it: the surfaces a base can stand on
## (the ground, and every roof, deck, floor and ramp, stacked over each other), how they
## join (walking, climbing, dropping, jumping a gap), and what stops a line of sight.
## Built once per layout and shared, so every space on one layout answers from the same
## data, headless, in a browser or on a server. No rules here: how far a drop may be, what
## a jump costs or what a trait means in a game is the ruleset's business (it passes its
## numbers to TTFlatSpace.plan_move); this class only knows geometry.
##
## A layout (docs/layouts.md has the full format):
##   {"size": [w, h], "pieces": [{"id", "kind", "look", "traits": [...], "height",
##    "shape": "rect" | "circle" | "polygon", "at", "size", "rotation", "radius", "points",
##    "base", "floors": [h, ...], "slope": [from, to], "climb": bool}]}
## Geometric traits read here:
##   impassable    nothing stands in it or walks through it, from its base to its height
##   elevated      its top is a surface; solid from its base (default 0) to its height, so a
##                 piece with a base of 1.5" or more is a deck with open ground beneath
##   floors        (a key, not a trait) storeys inside the piece; such a piece is hollow:
##                 its ground floor, each floor and (if elevated) its roof can be stood on
##   slope         (a key) a ramp or stairs: a rect whose surface rises along its own x axis
##                 from slope[0] at one end to slope[1] at the other; solid beneath
##   ladder        joins the surfaces inside its footprint by climbing, from its base up to
##                 its height (a ladder 6" tall against a taller wall reaches 6" and no higher)
##   climb         (a key) whether the top may be climbed by its faces (default: a solid block
##                 an inch or more tall); a query may allow no face climbs at all (TTFlatSpace's
##                 "climb_faces" option), and then only a ladder goes up
##   blocks_sight  stops lines of sight from its base to its height (units standing in a
##                 hollow or walk-in piece see out of it)
##   door          (on a thin rect against a walled piece's outline) a doorway in that wall,
##   opening       at one storey: "wall" (the walled piece's id, else the nearest), "base"
##                 (the storey's level), "size"[0] or "width" (how wide), "open" (a door's
##                 state at the start; an opening is always open)
## Walls: a hollow piece's outline is a wall on every storey below its roof (unless "walls":
## false): no base stands within WALL_GAP of it, and nothing crosses it but through a door or
## an opening. A walled piece that blocks sight has windows (unless "windows": false): a
## unit standing inside sees out through its walls and is seen, but nobody sees through it
## from outside to outside except through its doorways. Whether a door is open is the
## battle's business, not the terrain's: queries take it (ray_blocked_doors, and the space
## switches door connectors on and off as it switches drops and gaps).
## Floors, roofs, decks and ramps always stop lines of sight through them.
class_name TTTerrain
extends RefCounted

## Grid cell for paths, inches.
const CELL := 0.5
## Half a base, inches (25 mm bases).
const BASE_RADIUS := 0.5
## A rise or drop this small is walked like level ground (a kerb, a ramp's tread).
const STEP := 0.6
## A surface needs this much free height above it to stand on.
const HEADROOM := 1.5
## How thick floors, roofs and ramps are for lines of sight.
const FLOOR := 0.25
## The widest gap the graph links across; the ruleset says which it allows.
const GAP_SCAN := 8.0
## Of a solid block, the shortest that can be climbed by default.
const CLIMB_MIN := 1.0
## How many cells a climb or drop may reach across (the band beside a wall).
const VERT_SCAN := 3
## No base's centre comes nearer a wall than this (half a base, and the wall's own half
## thickness), so two bases either side of a wall never touch.
const WALL_GAP := 0.6
## A doorway joins the places in front of it on each side: centres within this of it.
const DOOR_REACH := 1.35
## What a search reckons opening a shut door costs (the ruleset's number is what it costs).
const DOOR_GUESS := 2.0

static var _cache := {}

var size := Vector2(48, 48)
## Parsed pieces: {"id", "kind", "look", "traits", "height", "base", "floors", "slope",
## "shape", "at", "size", "rotation", "radius", "poly", "grown", "bbox", "gbbox", "occ":
## [[lo, hi], ...], "surfs": [surface ids], "climb", "hollow", "src": the layout entry}.
var pieces: Array = []
## Surfaces: {"id", "piece" (-1 for the ground), "kind": "ground" | "top" | "floor" |
## "slope", "h", "poly", "bbox", "climb", "obst": [piece indices that rise above it]} and,
## for a slope, "from" (Vector2, the low end's middle), "axis", "len", "h0", "h1".
var surfaces: Array = []
var cols := 1
var rows := 1
## Per cell: piece indices whose grown footprint's box covers the cell.
var cell_pieces: Array = []
## Per cell: surface node ids standing there, lowest first.
var cell_nodes: Array = []
## Per cell: the highest solid thing in it (for gaps).
var cell_top := PackedFloat32Array()
## Per cell: is it inside a ladder, and the heights the ladders there reach (lowest base,
## highest top).
var cell_ladder := PackedByteArray()
var cell_ladder_lo := PackedFloat32Array()
var cell_ladder_hi := PackedFloat32Array()
var node_h := PackedFloat32Array()
var node_s := PackedInt32Array()
var node_xy := PackedVector2Array()
## Connector nodes: id -> {"kind": "up" | "down" | "gap", "d": height, "g": gap inches,
## "from": node id, "to": node id, "ladder": bool}. Every climb, drop and jump goes through
## one, so a query can switch them off by what its rules allow. A "down" with "ladder" is
## climbed down a ladder (it is never a jump, so it is not in `downs`).
var links := {}
var downs: Array = []
var gaps: Array = []
## The "up" connectors that climb a face (not a ladder): a query that allows no face climbs
## switches them all off. Climbs by a ladder are never here.
var climbs: Array = []
## Node ids inside each piece (at its levels), for paths that avoid a piece.
var piece_nodes: Array = []
var astar := AStar3D.new()
## Sight volumes: {"poly", "bbox", "lo", "hi", "exempt": bool, "piece", "slope": surface or {}}.
var sight: Array = []
## Pieces that block walking on the ground, for straight-line checks.
var ground_block: Array = []
## Pieces with walls (hollow ones unless "walls": false).
var walled: Array = []
## Doors and openings: {"id", "piece" (its own piece), "wall" (the walled piece), "a", "b"
## (the doorway along the outline), "mid", "lo" (its storey's level), "hi" (the doorway's
## top), "opening": bool, "open": bool (at the start), "open_links" (connectors walked
## through when it is open), "shut_links" (connectors that open it on the way, and their
## pads), "through" (climbs, drops and jumps that pass its doorway)}.
var doors: Array = []
## Door or opening id -> index in doors.
var door_index := {}

## The terrain for a layout, built once and shared.
static func of(layout: Dictionary) -> TTTerrain:
	var key := JSON.stringify(layout, "", true)
	if _cache.has(key):
		return _cache[key]
	var t := TTTerrain.new()
	t._load(layout)
	_cache[key] = t
	return t

static func empty(w: float = 48.0, h: float = 48.0) -> TTTerrain:
	return of({"size": [w, h], "pieces": []})

func is_open() -> bool:
	return pieces.is_empty()

# ── Loading ───────────────────────────────────────────────────────────────────

func _load(layout: Dictionary) -> void:
	if layout.get("size") is Array:
		size = Vector2(float(layout.size[0]), float(layout.size[1]))
	for p in layout.get("pieces", []):
		pieces.append(_piece(p, pieces.size()))
	_build_doors()
	surfaces.append({"id": 0, "piece": -1, "kind": "ground", "h": 0.0, "climb": false,
		"poly": PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)]),
		"bbox": Rect2(Vector2.ZERO, size), "obst": []})
	for i in pieces.size():
		_add_surfaces(i)
	for i in pieces.size():
		if _blocks_level(pieces[i], 0.0):
			ground_block.append(i)
	for s in surfaces:
		if s.kind == "ground" or s.kind == "slope":
			continue
		for i in pieces.size():
			if i != s.piece and pieces[i].gbbox.intersects(s.bbox) and _blocks_level(pieces[i], s.h):
				s.obst.append(i)
	cols = maxi(1, ceili(size.x / CELL))
	rows = maxi(1, ceili(size.y / CELL))
	_build_cells()
	_build_graph()
	_build_sight()

func _piece(p: Dictionary, i: int) -> Dictionary:
	var traits: Array = []
	for t in p.get("traits", []):
		traits.append(str(t))
	var h := float(p.get("height", 0.0))
	var base := float(p.get("base", 0.0))
	var floors: Array = []
	for f in p.get("floors", []):
		floors.append(float(f))
	floors.sort()
	var slope: Array = []
	if p.get("slope") is Array and (p.slope as Array).size() == 2:
		slope = [float(p.slope[0]), float(p.slope[1])]
		h = maxf(h, maxf(slope[0], slope[1]))
	var poly := shape_polygon(p)
	var grown_l := Geometry2D.offset_polygon(poly, BASE_RADIUS)
	var grown: PackedVector2Array = grown_l[0] if not grown_l.is_empty() else poly
	var hollow := not floors.is_empty()
	var elevated := traits.has("elevated")
	var occ: Array = []
	if not slope.is_empty():
		occ = []  # a slope's solid part follows its surface (see _occ_at)
	elif traits.has("impassable"):
		occ = [[base, maxf(h, base + HEADROOM)]]
	elif hollow:
		for f in floors:
			occ.append([f - FLOOR, f])
		if elevated:
			occ.append([h - FLOOR, h])
	elif elevated:
		occ = [[base, h]]
	var climb_default := elevated and not hollow and slope.is_empty() and h - base >= CLIMB_MIN
	var out := {
		"index": i, "id": str(p.get("id", "p%d" % i)), "kind": str(p.get("kind", "")),
		"look": str(p.get("look", p.get("kind", ""))), "traits": traits, "height": h, "base": base,
		"floors": floors, "slope": slope, "shape": str(p.get("shape", "rect")),
		"poly": poly, "grown": grown, "bbox": _box(poly), "gbbox": _box(grown), "occ": occ,
		"surfs": [], "climb": bool(p.get("climb", climb_default)), "hollow": hollow, "src": p,
		"walled": hollow and bool(p.get("walls", true)),
		"windows": hollow and traits.has("blocks_sight") and bool(p.get("windows", true)),
		"doors": [], "door": -1,
	}
	if p.has("at"):
		out["at"] = Vector2(float(p.at[0]), float(p.at[1]))
	if p.has("size"):
		out["size"] = Vector2(float(p.size[0]), float(p.size[1]))
	out["rotation"] = deg_to_rad(float(p.get("rotation", 0.0)))
	out["radius"] = float(p.get("radius", 1.0))
	return out

func _add_surfaces(i: int) -> void:
	var pc: Dictionary = pieces[i]
	if pc.traits.has("impassable"):
		return
	if not pc.slope.is_empty():
		var half: Vector2 = pc.get("size", Vector2(2, 1)) * 0.5
		var axis := Vector2.RIGHT.rotated(pc.rotation)
		var from: Vector2 = pc.get("at", Vector2.ZERO) - axis * half.x
		_surface(i, {"kind": "slope", "h": maxf(pc.slope[0], pc.slope[1]), "climb": false,
			"from": from, "axis": axis, "len": maxf(0.01, half.x * 2.0), "h0": pc.slope[0], "h1": pc.slope[1]})
		return
	for f in pc.floors:
		_surface(i, {"kind": "floor", "h": f, "climb": bool(pc.src.get("climb", false))})
	if pc.traits.has("elevated"):
		_surface(i, {"kind": "top", "h": pc.height, "climb": pc.climb})

func _surface(i: int, s: Dictionary) -> void:
	s["id"] = surfaces.size()
	s["piece"] = i
	s["poly"] = pieces[i].poly
	s["bbox"] = pieces[i].bbox
	s["obst"] = []
	surfaces.append(s)
	pieces[i].surfs.append(s.id)

## Does this piece stand in the way of a base on a surface at height h (a wall, or a
## low ceiling), rather than being something to step onto or walk under?
func _blocks_level(pc: Dictionary, h: float) -> bool:
	if not pc.slope.is_empty():
		return h < 0.001
	for iv in pc.occ:
		if iv[1] > h + STEP and iv[0] < h + HEADROOM:
			return true
	return false

static func _box(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2()
	var r := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		r = r.expand(q)
	return r

## The outline of a layout piece in table inches.
static func shape_polygon(p: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	match str(p.get("shape", "rect")):
		"polygon":
			for q in p.get("points", []):
				out.append(Vector2(float(q[0]), float(q[1])))
		"circle":
			var c := Vector2(float(p.at[0]), float(p.at[1]))
			var r := float(p.get("radius", 1.0))
			for i in 16:
				out.append(c + Vector2.RIGHT.rotated(TAU * i / 16.0) * r)
		_:
			var c := Vector2(float(p.at[0]), float(p.at[1]))
			var half := Vector2(float(p.size[0]), float(p.size[1])) / 2.0
			var rot := deg_to_rad(float(p.get("rotation", 0.0)))
			for k in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				out.append(c + (half * k).rotated(rot))
	return out

# ── Surfaces at a point ──────────────────────────────────────────────────────

func surface_height(s: Dictionary, p: Vector2) -> float:
	if s.kind != "slope":
		return s.h
	var t := clampf((p - s.from).dot(s.axis) / s.len, 0.0, 1.0)
	return lerpf(s.h0, s.h1, t)

func cell_index(p: Vector2) -> int:
	var x := clampi(floori(p.x / CELL), 0, cols - 1)
	var y := clampi(floori(p.y / CELL), 0, rows - 1)
	return y * cols + x

func cell_center(ci: int) -> Vector2:
	return Vector2((ci % cols) + 0.5, (ci / cols) + 0.5) * CELL

func on_table(p: Vector2) -> bool:
	return p.x >= 0.0 and p.y >= 0.0 and p.x <= size.x and p.y <= size.y

## Every place a base's centre can stand at this point: [[height, surface id], ...],
## lowest first.
func stand_list(p: Vector2) -> Array:
	var out: Array = []
	if not on_table(p):
		return out
	var near: PackedInt32Array = cell_pieces[cell_index(p)]
	var cands: Array = [[0.0, 0]]
	for i in near:
		var pc: Dictionary = pieces[i]
		if pc.surfs.is_empty() or not pc.bbox.grow(1e-3).has_point(p) or _distance_to_poly(p, pc.poly) > 1e-4:
			continue
		if not pc.slope.is_empty() and not cands.is_empty() and cands[0][1] == 0 and Geometry2D.is_point_in_polygon(p, pc.poly):
			cands.remove_at(0)
		for sid in pc.surfs:
			cands.append([surface_height(surfaces[sid], p), sid])
	for c in cands:
		if _room_at(p, c[0], c[1], near):
			out.append(c)
	out.sort_custom(func(a, b): return a[0] < b[0])
	return out

## Is there room for a base at p standing at height h on surface sid: no wall within a
## base radius, no ceiling within headroom?
func _room_at(p: Vector2, h: float, sid: int, near: PackedInt32Array) -> bool:
	if not walled.is_empty() and not _wall_room(p, h, near):
		return false
	for i in near:
		var pc: Dictionary = pieces[i]
		if not pc.gbbox.has_point(p):
			continue
		if not pc.slope.is_empty():
			# Ramps: solid under their surface. The ground inside a ramp's footprint is
			# taken off in stand_list; next to it, the ramp is a wall only where it is high.
			if sid >= 0 and surfaces[sid].piece == i:
				continue
			if h > 0.001 and Geometry2D.is_point_in_polygon(p, pc.poly):
				continue
			var d := _distance_to_poly(p, pc.poly)
			if d >= BASE_RADIUS - 1e-4:
				continue
			var q := _closest_on_poly(p, pc.poly) if d > 0.0 else p
			var top := surface_height(surfaces[pc.surfs[0]], q)
			if top > h + STEP and h < top:
				return false
			continue
		var inside := Geometry2D.is_point_in_polygon(p, pc.poly)
		if not inside and _distance_to_poly(p, pc.poly) >= BASE_RADIUS - 1e-4:
			continue
		for iv in pc.occ:
			var lo: float = iv[0]
			var hi: float = iv[1]
			if inside:
				# Directly overhead or underfoot: a ceiling closer than headroom, or solid
				# where the feet would be.
				if lo < h + HEADROOM - 1e-4 and hi > h + 1e-4:
					return false
			elif hi > h + STEP and lo < h + HEADROOM - 1e-4:
				return false
	return true

## The surface a base would stand on at p, nearest to height z (lowest when z < 0):
## [height, surface id], or [] if none.
func stand_at(p: Vector2, z: float = -1.0) -> Array:
	var list := stand_list(p)
	if list.is_empty():
		return []
	if z < 0.0:
		return list[0]
	var best: Array = list[0]
	for c in list:
		if absf(c[0] - z) < absf(best[0] - z) - 1e-6:
			best = c
	return best

## Every height a base can stand at here, lowest first.
func levels_at(p: Vector2) -> Array:
	var out: Array = []
	for c in stand_list(p):
		out.append(c[0])
	return out

## Trait names that apply to a base standing at p at height z: those of every piece whose
## footprint holds p and whose height range holds z (on its top counts).
func traits_at(p: Vector2, z: float) -> Array:
	var out: Array = []
	if not on_table(p):
		return out
	for i in cell_pieces[cell_index(p)]:
		var pc: Dictionary = pieces[i]
		if not pc.bbox.has_point(p) or not Geometry2D.is_point_in_polygon(p, pc.poly):
			continue
		if z < pc.base - 0.01 or z > pc.height + 0.01:
			continue
		# On the roof of a hollow piece is on it, not in it.
		if pc.hollow and z > pc.height - 0.01:
			continue
		for t in pc.traits:
			if not out.has(t):
				out.append(t)
	return out

# ── The grid and its graph ───────────────────────────────────────────────────

func _build_cells() -> void:
	var n := cols * rows
	cell_pieces.resize(n)
	cell_nodes.resize(n)
	cell_top.resize(n)
	cell_ladder.resize(n)
	cell_ladder_lo.resize(n)
	cell_ladder_hi.resize(n)
	for ci in n:
		cell_pieces[ci] = PackedInt32Array()
		cell_nodes[ci] = PackedInt32Array()
	for i in pieces.size():
		var r: Rect2 = pieces[i].gbbox.grow(CELL)
		var x0 := clampi(floori(r.position.x / CELL), 0, cols - 1)
		var x1 := clampi(floori(r.end.x / CELL), 0, cols - 1)
		var y0 := clampi(floori(r.position.y / CELL), 0, rows - 1)
		var y1 := clampi(floori(r.end.y / CELL), 0, rows - 1)
		var ladder: bool = pieces[i].traits.has("ladder")
		var lad_poly: PackedVector2Array = pieces[i].grown if ladder else PackedVector2Array()
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var ci := y * cols + x
				var arr: PackedInt32Array = cell_pieces[ci]
				arr.append(i)
				cell_pieces[ci] = arr
				var c := cell_center(ci)
				if ladder and Geometry2D.is_point_in_polygon(c, lad_poly):
					var lb: float = pieces[i].base
					var lt: float = pieces[i].height
					if cell_ladder[ci] == 1:
						lb = minf(lb, cell_ladder_lo[ci])
						lt = maxf(lt, cell_ladder_hi[ci])
					cell_ladder[ci] = 1
					cell_ladder_lo[ci] = lb
					cell_ladder_hi[ci] = lt
				if Geometry2D.is_point_in_polygon(c, pieces[i].poly):
					var top := 0.0
					for iv in pieces[i].occ:
						top = maxf(top, iv[1])
					if not pieces[i].slope.is_empty():
						top = pieces[i].height
					cell_top[ci] = maxf(cell_top[ci], top)
	for i in pieces.size():
		piece_nodes.append(PackedInt32Array())

func _build_graph() -> void:
	var id := 0
	for ci in cols * rows:
		var c := cell_center(ci)
		var list := stand_list(c)
		var ids := PackedInt32Array()
		for e in list:
			astar.add_point(id, Vector3(c.x, c.y, e[0]))
			node_h.append(e[0])
			node_s.append(e[1])
			node_xy.append(c)
			ids.append(id)
			id += 1
		cell_nodes[ci] = ids
	for i in pieces.size():
		var pc: Dictionary = pieces[i]
		var arr := PackedInt32Array()
		var x0 := clampi(floori(pc.bbox.position.x / CELL), 0, cols - 1)
		var x1 := clampi(floori(pc.bbox.end.x / CELL), 0, cols - 1)
		var y0 := clampi(floori(pc.bbox.position.y / CELL), 0, rows - 1)
		var y1 := clampi(floori(pc.bbox.end.y / CELL), 0, rows - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var ci := y * cols + x
				if not Geometry2D.is_point_in_polygon(cell_center(ci), pc.poly):
					continue
				for n in cell_nodes[ci]:
					if node_h[n] >= pc.base - 0.01 and node_h[n] <= pc.height + 0.01:
						arr.append(n)
		piece_nodes[i] = arr
	var next := [id]
	# Walking: the eight neighbours at about the same height.
	for y in rows:
		for x in cols:
			var ci := y * cols + x
			for dv in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]:
				var nx: int = x + dv.x
				var ny: int = y + dv.y
				if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
					continue
				var cj := ny * cols + nx
				for a in cell_nodes[ci]:
					for b in cell_nodes[cj]:
						if absf(node_h[a] - node_h[b]) > STEP:
							continue
						if dv.x != 0 and dv.y != 0:
							# No cutting a corner: both cells beside the diagonal must be open.
							if not _has_near(y * cols + nx, node_h[a]) or not _has_near(ny * cols + x, node_h[a]):
								continue
						astar.connect_points(a, b, true)
	# Climbing and dropping: toward a side neighbour with a step too high to walk, across
	# the band beside a wall where no base fits (up to VERT_SCAN cells).
	for y in rows:
		for x in cols:
			var ci := y * cols + x
			for hi in cell_nodes[ci]:
				var hh := node_h[hi]
				for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					for k in range(1, VERT_SCAN + 1):
						var nx: int = x + dv.x * k
						var ny: int = y + dv.y * k
						if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
							break
						var cj := ny * cols + nx
						if _has_near(cj, hh) or cell_top[cj] > hh + 0.01:
							break
						var lo := _highest_below(cj, hh - STEP)
						if lo < 0:
							continue
						var by_ladder := _ladder_reaches(ci, node_h[lo], hh) or _ladder_reaches(cj, node_h[lo], hh)
						var climbable: bool = surfaces[node_s[hi]].climb or by_ladder
						_vertical(next, hi, lo, climbable, by_ladder)
						break
			# A ladder inside a piece joins the storeys stacked in its own cell.
			if cell_ladder[ci] == 1:
				var ids: PackedInt32Array = cell_nodes[ci]
				for k in range(1, ids.size()):
					if node_h[ids[k]] - node_h[ids[k - 1]] > STEP and _ladder_reaches(ci, node_h[ids[k - 1]], node_h[ids[k]]):
						_vertical(next, ids[k], ids[k - 1], true, true)
	# Gaps: from the edge of a raised surface, across lower ground, to a surface at about
	# the same height.
	var seen := {}
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
		Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
	var steps := ceili(GAP_SCAN / CELL) + 2
	for y in rows:
		for x in cols:
			var ci := y * cols + x
			for a in cell_nodes[ci]:
				var h := node_h[a]
				if h <= STEP or not _edge_node(x, y, h):
					continue
				for dv in dirs:
					var unit := CELL * (1.41421356 if dv.x != 0 and dv.y != 0 else 1.0)
					for k in range(1, steps):
						var mx: int = x + dv.x * k
						var my: int = y + dv.y * k
						if mx < 0 or my < 0 or mx >= cols or my >= rows:
							break
						var cm := my * cols + mx
						if cell_top[cm] > h + STEP:
							break
						var land := _near(cm, h)
						if land < 0:
							if cell_top[cm] > h - STEP:
								break
							continue
						if k == 1:
							break
						var g := k * unit - CELL
						var key := mini(a, land) * 1000003 + maxi(a, land)
						if g > GAP_SCAN or seen.has(key):
							break
						var through := wall_cross(node_xy[a], node_xy[land], maxf(h, node_h[land])) if not walled.is_empty() else []
						if through.has(-1):
							break
						seen[key] = true
						var mid := (node_xy[a] + node_xy[land]) * 0.5
						var cg: int = next[0]
						next[0] += 1
						astar.add_point(cg, Vector3(mid.x, mid.y, (h + node_h[land]) * 0.5))
						astar.connect_points(a, cg, true)
						astar.connect_points(cg, land, true)
						links[cg] = {"kind": "gap", "d": 0.0, "g": g, "from": a, "to": land}
						_through_doors(cg, through)
						gaps.append([g, cg])
						break
	_build_door_links(next)
	downs.sort_custom(func(p, q): return p[0] > q[0])
	gaps.sort_custom(func(p, q): return p[0] > q[0])

## A climb (if allowed) and a drop between a higher and a lower node, each through a
## connector at the top of the step, so the search counts across plus up or down. By a
## ladder, the way down is climbed too (ladder: true), not jumped.
func _vertical(next: Array, hi: int, lo: int, climbable: bool, ladder: bool = false) -> void:
	var through := wall_cross(node_xy[hi], node_xy[lo], node_h[hi]) if not walled.is_empty() else []
	if through.has(-1):
		return
	var d := node_h[hi] - node_h[lo]
	var at := Vector3(node_xy[lo].x, node_xy[lo].y, node_h[hi])
	var cd: int = next[0]
	next[0] += 1
	astar.add_point(cd, at)
	astar.connect_points(hi, cd, false)
	astar.connect_points(cd, lo, false)
	links[cd] = {"kind": "down", "d": d, "g": 0.0, "from": hi, "to": lo, "ladder": ladder}
	_through_doors(cd, through)
	if not ladder:
		downs.append([d, cd])
	if climbable:
		var cu: int = next[0]
		next[0] += 1
		astar.add_point(cu, at)
		astar.connect_points(lo, cu, false)
		astar.connect_points(cu, hi, false)
		links[cu] = {"kind": "up", "d": d, "g": 0.0, "from": lo, "to": hi, "ladder": ladder}
		_through_doors(cu, through)
		if not ladder:
			climbs.append(cu)

func _has_near(ci: int, h: float) -> bool:
	return _near(ci, h) >= 0

func _near(ci: int, h: float) -> int:
	for n in cell_nodes[ci]:
		if absf(node_h[n] - h) <= STEP:
			return n
	return -1

func _highest_below(ci: int, h: float) -> int:
	var best := -1
	for n in cell_nodes[ci]:
		if node_h[n] <= h and (best < 0 or node_h[n] > node_h[best]):
			best = n
	return best

func _edge_node(x: int, y: int, h: float) -> bool:
	for dv in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var nx: int = x + dv.x
		var ny: int = y + dv.y
		if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
			continue
		if not _has_near(ny * cols + nx, h):
			return true
	return false

## Does a ladder in this cell reach from height lo up to height hi?
func _ladder_reaches(ci: int, lo: float, hi: float) -> bool:
	return cell_ladder[ci] == 1 and lo >= cell_ladder_lo[ci] - STEP and hi <= cell_ladder_hi[ci] + STEP

## May a base climb from low (at height lo_h) up to high (at height hi_h, on surface high_s)
## here: the higher surface can be climbed, or a ladder at either end reaches?
func climbable(low: Vector2, high: Vector2, high_s: int, lo_h: float = 0.0, hi_h: float = -1.0) -> bool:
	return can_climb(low, high, high_s, lo_h, hi_h, true)

## As climbable, saying whether a face may be climbed at all: with faces false, only a
## ladder at either end will do.
func can_climb(low: Vector2, high: Vector2, high_s: int, lo_h: float, hi_h: float, faces: bool) -> bool:
	if faces and high_s >= 0 and surfaces[high_s].climb:
		return true
	if hi_h < 0.0:
		hi_h = surfaces[high_s].h if high_s >= 0 else 0.0
	return _ladder_reaches(cell_index(low), lo_h, hi_h) or _ladder_reaches(cell_index(high), lo_h, hi_h)

## The node a base at p, height z, stands on (or the nearest one on its level), or -1.
func node_at(p: Vector2, z: float) -> int:
	var ci := cell_index(p)
	var best := -1
	for n in cell_nodes[ci]:
		if best < 0 or absf(node_h[n] - z) < absf(node_h[best] - z):
			best = n
	if best >= 0 and absf(node_h[best] - z) <= STEP:
		return best
	# Standing at an edge whose cell centre is off the surface: the nearest node in reach.
	best = -1
	var bd := INF
	var cx := clampi(floori(p.x / CELL), 0, cols - 1)
	var cy := clampi(floori(p.y / CELL), 0, rows - 1)
	for r in range(1, 4):
		for y in range(cy - r, cy + r + 1):
			for x in range(cx - r, cx + r + 1):
				if x < 0 or y < 0 or x >= cols or y >= rows:
					continue
				for n in cell_nodes[y * cols + x]:
					if absf(node_h[n] - z) > STEP:
						continue
					var d := node_xy[n].distance_to(p)
					if d < bd:
						bd = d
						best = n
		if best >= 0:
			return best
	return -1

# ── Walls and doors ──────────────────────────────────────────────────────────

## Finds each door's and opening's wall and doorway: the stretch of the walled piece's
## outline nearest its "at", as wide as it is, at the storey nearest its "base".
func _build_doors() -> void:
	for i in pieces.size():
		if pieces[i].walled:
			walled.append(i)
	for i in pieces.size():
		var pc: Dictionary = pieces[i]
		var opening: bool = pc.traits.has("opening")
		if not opening and not pc.traits.has("door"):
			continue
		var at: Vector2 = pc.get("at", Vector2.ZERO)
		var w := _wall_for(pc, at)
		if w < 0:
			continue
		var wp: Dictionary = pieces[w]
		var poly: PackedVector2Array = wp.poly
		var best := 0
		var bd := INF
		for k in poly.size():
			var c := Geometry2D.get_closest_point_to_segment(at, poly[k], poly[(k + 1) % poly.size()])
			if at.distance_to(c) < bd:
				bd = at.distance_to(c)
				best = k
		var e0: Vector2 = poly[best]
		var e1: Vector2 = poly[(best + 1) % poly.size()]
		var edge := e0.distance_to(e1)
		if edge < 0.01:
			continue
		var dir := (e1 - e0) / edge
		var width := clampf(float(pc.src.get("width", pc.get("size", Vector2(2.0, 0.25)).x)), 1.0, edge)
		var t := clampf((at - e0).dot(dir), width * 0.5, edge - width * 0.5)
		var levels: Array = [float(wp.base)]
		levels.append_array(wp.floors)
		var lo: float = levels[0]
		for l in levels:
			if absf(float(l) - pc.base) < absf(lo - pc.base):
				lo = float(l)
		var hi: float = wp.height
		for f in wp.floors:
			if float(f) > lo + 0.01:
				hi = minf(hi, float(f) - FLOOR)
				break
		if wp.traits.has("elevated"):
			hi = minf(hi, float(wp.height) - FLOOR)
		var d := {"id": pc.id, "piece": i, "wall": w, "a": e0 + dir * (t - width * 0.5), "b": e0 + dir * (t + width * 0.5),
			"mid": e0 + dir * t, "lo": lo, "hi": hi, "opening": opening, "open": opening or bool(pc.src.get("open", false)),
			"open_links": [], "shut_links": [], "through": []}
		pc["door"] = doors.size()
		(wp.doors as Array).append(doors.size())
		door_index[d.id] = doors.size()
		doors.append(d)

## The walled piece a door is in: the one its "wall" names, else the one whose outline is
## nearest (within an inch), or -1.
func _wall_for(pc: Dictionary, at: Vector2) -> int:
	var name := str(pc.src.get("wall", ""))
	var best := -1
	var bd := 1.0
	for i in walled:
		if name != "":
			if str(pieces[i].id) == name:
				return i
			continue
		var d := _distance_to_outline(at, pieces[i].poly)
		if d < bd:
			bd = d
			best = i
	return best

## Is a base at p, standing at height h, clear of every wall (its centre WALL_GAP or more
## from the outline of a walled piece whose walls rise over its feet there)? A doorway is
## wall too: nobody stands in one, a move goes through.
func _wall_room(p: Vector2, h: float, near: PackedInt32Array) -> bool:
	for i in near:
		var pc: Dictionary = pieces[i]
		if not pc.walled or not (pc.gbbox as Rect2).grow(WALL_GAP).has_point(p):
			continue
		if pc.height <= h + STEP or pc.base >= h + HEADROOM - 1e-4:
			continue
		if _distance_to_outline(p, pc.poly) < WALL_GAP - 1e-4:
			return false
	return true

## Is the spot within a wall's reach (no base fits there, a wall rising over level h)?
func by_wall(p: Vector2, h: float) -> bool:
	if walled.is_empty() or not on_table(p):
		return false
	return not _wall_room(p, h, cell_pieces[cell_index(p)])

## What stops a base crossing from p to q on level h: [] nothing, [-1] a wall, or the
## doors and openings it goes through ([door index, ...]).
func wall_cross(p: Vector2, q: Vector2, h: float) -> Array:
	var out: Array = []
	var box := Rect2(p, Vector2.ZERO).expand(q)
	for i in walled:
		var pc: Dictionary = pieces[i]
		if not (pc.bbox as Rect2).intersects(box, true):
			continue
		if pc.height <= h + STEP or pc.base >= h + HEADROOM - 1e-4:
			continue
		var poly: PackedVector2Array = pc.poly
		for k in poly.size():
			var x: Variant = Geometry2D.segment_intersects_segment(p, q, poly[k], poly[(k + 1) % poly.size()])
			if x == null:
				continue
			var hole := _hole_at(i, x, h)
			if hole < 0:
				return [-1]
			if not out.has(hole):
				out.append(hole)
	return out

## The doorway of piece i at point x (on its outline) that a base on level h goes through,
## or -1.
func _hole_at(i: int, x: Vector2, h: float) -> int:
	for di in pieces[i].doors:
		var d: Dictionary = doors[di]
		if absf(h - float(d.lo)) <= STEP and Geometry2D.get_closest_point_to_segment(x, d.a, d.b).distance_to(x) < 1e-3:
			return di
	return -1

## Marks a climb, drop or jump that passes doorways: a shut door stops it.
func _through_doors(link: int, through: Array) -> void:
	var ds: Array = []
	for di in through:
		if not doors[di].opening:
			ds.append(di)
			(doors[di].through as Array).append(link)
	if not ds.is_empty():
		links[link]["doors"] = ds

## A doorway joins the places in front of it on each side (centres WALL_GAP to DOOR_REACH
## from it, on its storey, with nothing between) through connectors at its middle, one each
## way: one walked through while the door is open, and for a door a second whose way out
## costs about DOOR_GUESS more (taken while it is shut, opening it). A query switches on the
## ones the door's state allows.
func _build_door_links(next: Array) -> void:
	for di in doors.size():
		var d: Dictionary = doors[di]
		var a: Vector2 = d.a
		var along: Vector2 = d.b - d.a
		var len := along.length()
		var dir := along / len
		var normal := Vector2(-dir.y, dir.x)
		var in_sign := 1.0 if Geometry2D.is_point_in_polygon(d.mid + normal * 0.05, pieces[d.wall].poly) else -1.0
		var ins: Array = []
		var outs: Array = []
		var feet: Array = []
		var r := Rect2(a, Vector2.ZERO).expand(d.b).grow(DOOR_REACH + CELL * 2.0)
		var x0 := clampi(floori(r.position.x / CELL), 0, cols - 1)
		var x1 := clampi(floori(r.end.x / CELL), 0, cols - 1)
		var y0 := clampi(floori(r.position.y / CELL), 0, rows - 1)
		var y1 := clampi(floori(r.end.y / CELL), 0, rows - 1)
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				for n in cell_nodes[y * cols + x]:
					var rel := node_xy[n] - a
					var t := rel.dot(dir)
					var off := rel.dot(normal)
					# The foot of a ladder outside that reaches the doorway's storey.
					if node_h[n] < float(d.lo) - STEP and signf(off) != in_sign and absf(off) >= WALL_GAP - 0.05 \
							and absf(off) <= DOOR_REACH + CELL and t > -CELL and t < len + CELL \
							and _ladder_reaches(y * cols + x, node_h[n], float(d.lo)):
						feet.append(n)
						continue
					if absf(node_h[n] - float(d.lo)) > STEP:
						continue
					if t < -0.05 or t > len + 0.05 or absf(off) < WALL_GAP - 0.05 or absf(off) > DOOR_REACH:
						continue
					# Nothing in the way to the doorway.
					var foot: Vector2 = a + dir * clampf(t, 0.0, len) + normal * signf(off) * 0.02
					if not wall_cross(node_xy[n], foot, node_h[n]).is_empty():
						continue
					if signf(off) == in_sign:
						ins.append(n)
					else:
						outs.append(n)
		if ins.is_empty():
			continue
		# Up a ladder and in through the doorway (climbed down the same way): from each foot to
		# the nearest place inside.
		for f in feet:
			var best: int = ins[0]
			for n in ins:
				if node_xy[n].distance_to(node_xy[f]) < node_xy[best].distance_to(node_xy[f]):
					best = n
			_vertical(next, best, f, true, true)
		if outs.is_empty():
			continue
		var at := Vector3(d.mid.x, d.mid.y, float(d.lo))
		for way in [[ins, outs], [outs, ins]]:
			var c: int = next[0]
			next[0] += 1
			astar.add_point(c, at)
			for n in way[0]:
				astar.connect_points(n, c, false)
			for n in way[1]:
				astar.connect_points(c, n, false)
			links[c] = {"kind": "door", "door": di, "shut": false, "d": 0.0, "g": 0.0, "from": -1, "to": -1,
				"ins": way[0], "outs": way[1]}
			(d.open_links as Array).append(c)
			if d.opening:
				continue
			var cs: int = next[0]
			var pad: int = next[0] + 1
			next[0] += 2
			astar.add_point(cs, at)
			astar.add_point(pad, at + Vector3(0, 0, 0.01))
			astar.set_point_weight_scale(pad, DOOR_GUESS / 0.01)
			for n in way[0]:
				astar.connect_points(n, cs, false)
			astar.connect_points(cs, pad, false)
			for n in way[1]:
				astar.connect_points(pad, n, false)
			links[cs] = {"kind": "door", "door": di, "shut": true, "d": 0.0, "g": 0.0, "from": -1, "to": -1,
				"ins": way[0], "outs": way[1]}
			links[pad] = {"kind": "door_pad", "door": di, "d": 0.0, "g": 0.0, "from": -1, "to": -1}
			(d.shut_links as Array).append_array([cs, pad])

## The doors shut at the start: {door index: true}.
func start_shut() -> Dictionary:
	var out := {}
	for di in doors.size():
		if not doors[di].open:
			out[di] = true
	return out

## Does a wall stop the segment a-b (heights from.z to to.z)? A unit inside a building with
## windows sees out through its walls (and is seen); otherwise a line crosses the outline
## only through a doorway that is open (an opening, or a door not in shut), within its
## height, or over the top.
func _wall_stops(v: Dictionary, a: Vector2, b: Vector2, from: Vector3, to: Vector3, ex_a: Vector3, ex_b: Vector3, shut: Dictionary) -> bool:
	if v.windows and (_inside_volume(v, ex_a) or _inside_volume(v, ex_b)):
		return false
	var poly: PackedVector2Array = v.poly
	var d := b - a
	var len2 := d.length_squared()
	if len2 < 1e-12:
		return false
	for k in poly.size():
		var x: Variant = Geometry2D.segment_intersects_segment(a, b, poly[k], poly[(k + 1) % poly.size()])
		if x == null:
			continue
		var z := lerpf(from.z, to.z, clampf(((x as Vector2) - a).dot(d) / len2, 0.0, 1.0))
		if z < float(v.lo) - 1e-4 or z > float(v.hi) - 1e-4:
			continue
		if not _open_hole(int(v.piece), x, z, shut):
			return true
	return false

func _open_hole(i: int, x: Vector2, z: float, shut: Dictionary) -> bool:
	for di in pieces[i].doors:
		var d: Dictionary = doors[di]
		if z < float(d.lo) - 1e-4 or z > float(d.hi) + 1e-4:
			continue
		if Geometry2D.get_closest_point_to_segment(x, d.a, d.b).distance_to(x) > 1e-3:
			continue
		if d.opening or not bool(shut.get(di, not d.open)):
			return true
	return false

static func _distance_to_outline(at: Vector2, poly: PackedVector2Array) -> float:
	var best := INF
	for i in poly.size():
		best = minf(best, at.distance_to(Geometry2D.get_closest_point_to_segment(at, poly[i], poly[(i + 1) % poly.size()])))
	return best

# ── Lines of sight ───────────────────────────────────────────────────────────

func _build_sight() -> void:
	for i in pieces.size():
		var pc: Dictionary = pieces[i]
		if not pc.slope.is_empty():
			sight.append({"poly": pc.poly, "bbox": pc.bbox, "lo": 0.0, "hi": pc.height, "exempt": false,
				"piece": i, "slope": surfaces[pc.surfs[0]]})
			continue
		if pc.traits.has("blocks_sight") and pc.walled:
			# Walls, with their doorways and windows (see _wall_stops).
			sight.append({"poly": pc.poly, "bbox": pc.bbox, "lo": pc.base, "hi": pc.height, "exempt": false,
				"piece": i, "slope": {}, "wall": true, "windows": pc.windows})
		elif pc.traits.has("blocks_sight"):
			sight.append({"poly": pc.poly, "bbox": pc.bbox, "lo": pc.base, "hi": pc.height, "exempt": true,
				"piece": i, "slope": {}})
		if pc.traits.has("blocks_sight"):
			if not pc.hollow:
				continue
		elif pc.traits.has("elevated") and not pc.hollow:
			# Not a sight blocker, but its top is a floor that rays don't pass through.
			sight.append({"poly": pc.poly, "bbox": pc.bbox, "lo": maxf(pc.base, pc.height - FLOOR) if pc.base < HEADROOM else pc.base,
				"hi": pc.height, "exempt": false, "piece": i, "slope": {}})
			continue
		for iv in pc.occ:
			if pc.hollow or pc.traits.has("elevated"):
				sight.append({"poly": pc.poly, "bbox": pc.bbox, "lo": iv[0], "hi": iv[1], "exempt": false,
					"piece": i, "slope": {}})

## Is the 3D segment from -> to (x, y in table inches, z = height) stopped by terrain? A
## unit standing inside a sight blocker (not on it) sees out of it: ex_a and ex_b are the
## two ends' standing spots. Doors as the table sets them at the start.
func ray_blocked(from: Vector3, to: Vector3, ex_a: Vector3, ex_b: Vector3) -> bool:
	return ray_blocked_doors(from, to, ex_a, ex_b, {})

## As ray_blocked, with the doors as they are now: shut, {door index: true if shut} (a door
## missing from it is as the table set it).
func ray_blocked_doors(from: Vector3, to: Vector3, ex_a: Vector3, ex_b: Vector3, shut: Dictionary) -> bool:
	var a := Vector2(from.x, from.y)
	var b := Vector2(to.x, to.y)
	var box := Rect2(a, Vector2.ZERO).expand(b)
	for v in sight:
		if not (v.bbox as Rect2).intersects(box, true):
			continue
		if v.get("wall", false):
			if _wall_stops(v, a, b, from, to, ex_a, ex_b, shut):
				return true
			continue
		if v.exempt and (_inside_volume(v, ex_a) or _inside_volume(v, ex_b)):
			continue
		for span in _spans(a, b, v.poly):
			var z0 := lerpf(from.z, to.z, span[0])
			var z1 := lerpf(from.z, to.z, span[1])
			if v.slope.is_empty():
				if minf(z0, z1) < v.hi - 1e-4 and maxf(z0, z1) > v.lo + 1e-4:
					return true
			else:
				# A ramp is solid beneath its surface.
				var s0 := surface_height(v.slope, a.lerp(b, span[0]))
				var s1 := surface_height(v.slope, a.lerp(b, span[1]))
				if minf(z0 - s0, z1 - s1) < -1e-4:
					return true
	return false

func _inside_volume(v: Dictionary, p: Vector3) -> bool:
	var q := Vector2(p.x, p.y)
	return (v.bbox as Rect2).has_point(q) and Geometry2D.is_point_in_polygon(q, v.poly) \
		and p.z >= v.lo - 0.01 and p.z < v.hi - 0.01

## The stretches [t0, t1] of the segment a-b (as fractions) that lie inside the polygon.
static func _spans(a: Vector2, b: Vector2, poly: PackedVector2Array) -> Array:
	var ts: Array = [0.0, 1.0]
	var d := b - a
	var len2 := d.length_squared()
	if len2 < 1e-12:
		return [[0.0, 1.0]] if Geometry2D.is_point_in_polygon(a, poly) else []
	for i in poly.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(a, b, poly[i], poly[(i + 1) % poly.size()])
		if hit != null:
			ts.append(clampf((hit - a).dot(d) / len2, 0.0, 1.0))
	ts.sort()
	var out: Array = []
	for i in range(1, ts.size()):
		var t0: float = ts[i - 1]
		var t1: float = ts[i]
		if t1 - t0 < 1e-6:
			continue
		if Geometry2D.is_point_in_polygon(a.lerp(b, (t0 + t1) * 0.5), poly):
			if not out.is_empty() and absf(out[-1][1] - t0) < 1e-6:
				out[-1][1] = t1
			else:
				out.append([t0, t1])
	return out

# ── Geometry helpers ─────────────────────────────────────────────────────────

static func _distance_to_poly(at: Vector2, poly: PackedVector2Array) -> float:
	if Geometry2D.is_point_in_polygon(at, poly):
		return 0.0
	var best := INF
	for i in poly.size():
		var c := Geometry2D.get_closest_point_to_segment(at, poly[i], poly[(i + 1) % poly.size()])
		best = minf(best, at.distance_to(c))
	return best

static func _closest_on_poly(at: Vector2, poly: PackedVector2Array) -> Vector2:
	var best := at
	var bd := INF
	for i in poly.size():
		var c := Geometry2D.get_closest_point_to_segment(at, poly[i], poly[(i + 1) % poly.size()])
		var d := at.distance_to(c)
		if d < bd:
			bd = d
			best = c
	return best

static func segment_hits(from: Vector2, to: Vector2, poly: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(from, poly) or Geometry2D.is_point_in_polygon(to, poly):
		return true
	for i in poly.size():
		if Geometry2D.segment_intersects_segment(from, to, poly[i], poly[(i + 1) % poly.size()]) != null:
			return true
	return false

static func distance_to_poly(at: Vector2, poly: PackedVector2Array) -> float:
	return _distance_to_poly(at, poly)

## The least distance between the segment a-b and the polygon (0 if they meet).
static func segment_distance(a: Vector2, b: Vector2, poly: PackedVector2Array) -> float:
	if segment_hits(a, b, poly):
		return 0.0
	var best := minf(_distance_to_poly(a, poly), _distance_to_poly(b, poly))
	for q in poly:
		best = minf(best, Geometry2D.get_closest_point_to_segment(q, a, b).distance_to(q))
	return best
