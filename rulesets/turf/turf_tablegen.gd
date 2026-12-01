## Random tables for one-off battles: a whole table in the layout format the hand-made ones
## use (docs/layouts.md), from a seed and a few choices, checked before it is used.
##
## Choices: {"kind": "yard" | "streets" | "works" | "ruins", "height": "flat" | "low" |
## "tall", "crowd": "sparse" | "normal" | "dense", "size": 30 | 36 | 48, "seed": int,
## "zones": "edges" | "corners" | "raid" | "ambush"}. The zones are not picked by a player:
## they follow from the scenario and the number of gangs (zones_for), since where gangs set
## up decides where the table must be open and what it must hide.
##
## How a table is made (each try from the seed and the try's number, on its own stream,
## never the battle's dice; every draw an integer and every length on a quarter-inch grid,
## so the same choices give the same table byte for byte anywhere):
##   1. structures of the kind and height (buildings, towers, decks, stacks), each with its
##      own way up (a ladder inside joins every floor; stairs, outside ladders: no face is
##      climbed) or marked cover only ("cover_only": containers in a yard or works, crates
##      and stalls, a shed without a ladder), kept out of the deployment zones and off the
##      objectives;
##   2. bridges between buildings that face each other, at a floor both have;
##   (a building's ways in are doors: up to three on the ground floor, one where its stairs, its deck
##   or a bridge meets it; a ruin has openings instead, always open)
##   3. screens: while a line of sight joins two gangs' zones, a wall, container or block
##      across it;
##   4. cover to the crowd's measure, and a few hazards.
## Every piece is placed with its images under the table's symmetry, so no seat sees a
## different table: a half turn about the centre for two gangs (edges, ambush), quarter
## turns for three or four (corners), a mirror left to right for a raid (the attacker's
## edge and the defender's half keep their sides; who attacks is drawn at random).
##
## Then check() tries the table against every rule below; a table that fails any is thrown
## away and the next try is made (never mended). make() says how many tries it took.
class_name TurfTableGen
extends RefCounted

const KINDS := ["yard", "streets", "works", "ruins"]
const KIND_NAMES := {"yard": "Yard", "streets": "Streets", "works": "Works", "ruins": "Ruins"}
const KIND_TEXT := {
	"yard": "Containers and stacks, scrap, crane towers and gantries.",
	"streets": "Houses in rows, alleys, bridges from roof to roof, market stalls.",
	"works": "Pipes, catwalks on legs, pits, tall halls with floors inside.",
	"ruins": "Broken walls and roofless shells, rubble, gutted towers.",
}
const HEIGHTS := ["flat", "low", "tall"]
const HEIGHT_TEXT := {"flat": "nothing to climb: walls and crates for cover", "low": "one or two storeys", "tall": "three to five storeys"}
const CROWDS := ["sparse", "normal", "dense"]
const SIZES := [30, 36, 48]
const ZONE_KINDS := ["edges", "corners", "raid", "ambush"]
const DEFAULTS := {"kind": "streets", "height": "low", "crowd": "normal", "size": 36, "seed": 1, "zones": "edges"}
## Tries before giving up (a test makes sure none does).
const MAX_TRIES := 60
const STOREY := 3.0
## The longest climb a table may ask for (a Run gets anyone up it).
const CLIMB_MAX := 6.0
## Highest standing place on a flat table, and on a low one.
const FLAT_MAX := 1.5
## A low or tall table has somewhere at least this high that fighters can get up to.
const HIGH_GROUND := 2.0
const LOW_MAX := 6.5
## Share of the open ground within 1" of cover (standing in it, or beside a piece an inch or
## more tall), by how crowded the table is.
const COVER := {"sparse": [0.22, 0.5], "normal": [0.32, 0.65], "dense": [0.35, 0.8]}
## Share of the table the structures and cover cover, by how crowded (what make aims at).
const FILL := {"sparse": 0.13, "normal": 0.19, "dense": 0.26}
## A deployment zone kept this open (share of its ground a base can stand on).
const ZONE_OPEN := 0.85
const BIG_ZONE_OPEN := 0.6
## Objectives: a spot within this of where the scenario puts them.
const OBJECTIVE_NUDGE := 3.0
## Sight between zones: eyes this far apart along a zone's edge, blockers shrunk by this.
const EYE_STEP := 0.25
const SHRINK := 0.15
## A piece blocks sight between bases on the ground when it stops lines from 0.25" to 1".
const SIGHT_TALL := 1.05
const SIGHT_BASE := 0.2
## A piece with no way up by design (containers at work, crates, stalls, a shed with no
## ladder): its top is cover, not a place to fight from, and the reach check passes it by.
const COVER_ONLY := {"cover_only": true}

# ── Choices and codes ────────────────────────────────────────────────────────

## The choices with every key filled and checked (unknown values fall back to defaults).
static func choices(d: Dictionary) -> Dictionary:
	var c := DEFAULTS.duplicate()
	for k in d:
		c[k] = d[k]
	if not KINDS.has(str(c.kind)):
		c.kind = DEFAULTS.kind
	if not HEIGHTS.has(str(c.height)):
		c.height = DEFAULTS.height
	if not CROWDS.has(str(c.crowd)):
		c.crowd = DEFAULTS.crowd
	if not SIZES.has(int(c.size)):
		c.size = DEFAULTS.size
	if not ZONE_KINDS.has(str(c.zones)):
		c.zones = DEFAULTS.zones
	c.kind = str(c.kind)
	c.height = str(c.height)
	c.crowd = str(c.crowd)
	c.size = int(c.size)
	c.seed = clampi(int(c.seed), 0, 99999999)
	c.zones = str(c.zones)
	return c

## A code a player can read, type and share: kind-height-crowd-size-seed
## ("streets-tall-dense-36-4821").
static func code_of(ch: Dictionary) -> String:
	var c := choices(ch)
	return "%s-%s-%s-%d-%d" % [c.kind, c.height, c.crowd, c.size, c.seed]

## The choices in a code, or {} if it is not one (spaces and case forgiven; a bare number
## is a seed).
static func parse(code: String) -> Dictionary:
	var t := code.strip_edges().to_lower().replace(" ", "-").replace("_", "-")
	if t.is_valid_int():
		return choices({"seed": int(t)})
	var parts := t.split("-", false)
	if parts.size() != 5:
		return {}
	if not KINDS.has(parts[0]) or not HEIGHTS.has(parts[1]) or not CROWDS.has(parts[2]):
		return {}
	if not parts[3].is_valid_int() or not SIZES.has(int(parts[3])) or not parts[4].is_valid_int():
		return {}
	return choices({"kind": parts[0], "height": parts[1], "crowd": parts[2], "size": int(parts[3]), "seed": int(parts[4])})

## The zones a scenario's deployment needs with this many gangs.
static func zones_for(deploy: String, sides: int) -> String:
	if sides > 2:
		return "corners"
	if deploy == "raid" or deploy == "ambush":
		return deploy
	return "edges"

## A name to show: "Streets, tall, dense (36")".
static func title(ch: Dictionary) -> String:
	var c := choices(ch)
	return "%s, %s, %s (%d\")" % [KIND_NAMES[c.kind], c.height, c.crowd, c.size]

## What the setup screen offers (TTPack's generator shape).
static func options() -> Dictionary:
	var kinds: Array = []
	for k in KINDS:
		kinds.append({"id": k, "name": KIND_NAMES[k], "text": KIND_TEXT[k]})
	var heights: Array = []
	for h in HEIGHTS:
		heights.append({"id": h, "name": h.capitalize(), "text": HEIGHT_TEXT[h]})
	var crowds: Array = []
	for c in CROWDS:
		crowds.append({"id": c, "name": c.capitalize(), "text": "%d%% to %d%% of the open ground beside cover" % [roundi(COVER[c][0] * 100), roundi(COVER[c][1] * 100)]})
	var sizes: Array = []
	for s in SIZES:
		sizes.append({"id": s, "name": "%d\"" % s, "text": "%d by %d inches" % [s, s]})
	return {"choices": [
		{"id": "kind", "name": "Place", "options": kinds},
		{"id": "height", "name": "Height", "options": heights},
		{"id": "crowd", "name": "Crowd", "options": crowds},
		{"id": "size", "name": "Size", "options": sizes},
	], "defaults": DEFAULTS.duplicate(), "code": code_of(DEFAULTS)}

# ── Making a table ───────────────────────────────────────────────────────────

## Tables made lately, by code and zones (the same choices always make the same table, so
## a screen that asks again and again gets it at once). Copies go out.
static var _made := {}
static var _made_order: Array = []
const MADE_KEEP := 24

## A checked table: {"layout" ({} if every try failed), "tries", "problems" (of the last
## failed try), "code"}.
static func make(ch: Dictionary) -> Dictionary:
	var c := choices(ch)
	var key := "%s|%s" % [code_of(c), c.zones]
	if _made.has(key):
		return (_made[key] as Dictionary).duplicate(true)
	var out := _make(c)
	_made[key] = out
	_made_order.append(key)
	if _made_order.size() > MADE_KEEP:
		_made.erase(_made_order.pop_front())
	return out.duplicate(true)

## Makes a table afresh (no remembering), for tools that make thousands.
static func make_fresh(ch: Dictionary) -> Dictionary:
	return _make(choices(ch))

static func _make(c: Dictionary) -> Dictionary:
	var last: Array = []
	for k in MAX_TRIES:
		var g := _Gen.new(c, k)
		var layout := g.build()
		if layout.is_empty():
			last = ["try %d: %s" % [k + 1, g.why]]
			continue
		var probs := check(layout, c)
		if probs.is_empty():
			layout["generated"]["tries"] = k + 1
			return {"layout": layout, "tries": k + 1, "problems": [], "code": code_of(c)}
		last = probs
	return {"layout": {}, "tries": MAX_TRIES, "problems": last, "code": code_of(c)}

## Just the layout ({} if none could be made).
static func layout(ch: Dictionary) -> Dictionary:
	return make(ch).layout

## The symmetry a zone set asks for: "rot2", "rot4" or "mirror".
static func symmetry(zones: String) -> String:
	match zones:
		"corners":
			return "rot4"
		"raid":
			return "mirror"
	return "rot2"

## The images of a point and a rotation (degrees) under a symmetry: [[x, y, rot], ...],
## the point itself first.
static func images(sym: String, s: float, x: float, y: float, rot: float) -> Array:
	var out: Array = [[x, y, rot]]
	match sym:
		"rot2":
			out.append([s - x, s - y, rot + 180.0])
		"rot4":
			var px := x
			var py := y
			var r := rot
			for k in 3:
				var nx := s - py
				py = px
				px = nx
				r += 90.0
				out.append([px, py, r])
		"mirror":
			out.append([s - x, y, 180.0 - rot])
	for o in out:
		o[2] = fposmod(float(o[2]), 360.0)
	return out

## Deployment zones for a zone set on a table of this size: [{"side", "rects": [Rect2],
## "big": bool (a whole half or the centre: open ground, not empty), "edges": [...]}].
static func zone_list(zones: String, s: float) -> Array:
	var kind := "edges"
	var sides := 2
	match zones:
		"corners":
			sides = 4
		"raid", "ambush":
			kind = zones
	var out: Array = []
	var zs := TurfDeploy.zones(kind, sides, Vector2(s, s), 0)
	for i in zs.size():
		var rects: Array = []
		for r in zs[i].rects:
			rects.append(TurfDeploy.rect(r))
		var big := (zones == "raid" and i == 1) or (zones == "ambush" and i == 1)
		out.append({"side": i, "rects": rects, "big": big, "edges": zs[i].get("edges", []), "home": TurfDeploy.rect(zs[i].rects[0]).get_center()})
	return out

## Where scenarios put objectives on this table: [{"what", "at": Vector2}].
static func objective_spots(zones: String, s: float) -> Array:
	var c := Vector2(s, s) * 0.5
	var out: Array = []
	match zones:
		"edges", "corners":
			out.append({"what": "the centre marker", "at": c})
			var zl := zone_list(zones, s)
			var toward: Vector2 = ((zl[0].home as Vector2) - c).normalized()
			for d in range(1, 7):
				for dist in range(4, 10):
					out.append({"what": "a crate spot (%d, %d\")" % [d, dist], "at": c + toward.rotated(TAU * (d - 1) / 6.0) * dist})
		"raid":
			# The defender is north (TurfDeploy puts the attacker south).
			out.append({"what": "cache 1", "at": Vector2(s / 3.0, TurfScenario.CACHE_IN)})
			out.append({"what": "cache 2", "at": Vector2(s * 2.0 / 3.0, TurfScenario.CACHE_IN)})
	return out

# ── The checks ───────────────────────────────────────────────────────────────

## Everything wrong with a table for these choices ([] when it passes):
##   bounds      every piece on the table
##   overlap     no two pieces overlap (a ladder may stand in or against what it climbs)
##   symmetry    the table is its own image under the choices' symmetry
##   height      flat: nothing to stand on over 1.5"; low: nothing over 6.5"; tall: a
##               structure of three to five storeys, nothing over 15"; low or tall:
##               somewhere 2" up or more reached from the ground
##   climbs      no ladder climb taller than 6"
##   zones       each deployment zone clear (only low cover; a raid's half or an ambush's
##               centre may hold walls but nothing to stand on or hazards) and open
##               (85%, or 60% for the big ones), its edge open to fighters coming on late
##   levels      every place to stand reached from the ground without a jump test or a
##               face climbed (stairs, ramps, ladders), except on pieces marked cover only;
##               and the ground reached back from every place
##   paths       every zone joined to every other on the ground
##   objectives  each spot a scenario puts an objective at has open, reachable ground
##               within 2" (not in a hazard)
##   sight       no line of sight from any zone to another side's zone
##   cover       the share of open ground beside cover within the crowd's range
static func check(layout: Dictionary, ch: Dictionary) -> Array:
	var c := choices(ch)
	var probs: Array = []
	var s := float(layout.size[0])
	var t := TTTerrain.new()
	t._load(layout)
	_check_pieces(layout, s, c, probs)
	_check_height(t, layout, c, probs)
	var zl := zone_list(c.zones, s)
	_check_zones(t, layout, zl, s, probs)
	var reach := _check_levels(t, zl, probs)
	if c.height != "flat" and not reach.is_empty():
		var up := false
		for n in reach:
			if t.node_h[n] >= HIGH_GROUND - 1e-3:
				up = true
				break
		if not up:
			probs.append("height: nowhere %.0f\" up or more is reached from the ground" % HIGH_GROUND)
	_check_paths(t, zl, probs)
	_check_doors(t, probs)
	_check_ladders(t, probs)
	_check_objectives(t, c, s, reach, probs)
	var gap := sight_gap(layout, zl)
	if not gap.is_empty():
		probs.append("sight: zone %d sees zone %d from (%.2f, %.2f) toward (%.2f, %.2f)" % [gap[2], gap[3], gap[0].x, gap[0].y, gap[1].x, gap[1].y])
	var cv := cover_share(t, layout)
	var rng: Array = COVER[c.crowd]
	if cv < float(rng[0]) or cv > float(rng[1]):
		probs.append("cover: %.2f of the open ground is beside cover, not %.2f to %.2f" % [cv, rng[0], rng[1]])
	return probs

static func _check_pieces(layout: Dictionary, s: float, c: Dictionary, probs: Array) -> void:
	var polys: Array = []
	for p in layout.pieces:
		var poly := TTTerrain.shape_polygon(p)
		polys.append(poly)
		for q in poly:
			if q.x < -0.01 or q.y < -0.01 or q.x > s + 0.01 or q.y > s + 0.01:
				probs.append("bounds: %s is off the table" % str(p.id))
				break
	for i in polys.size():
		var bi := TTTerrain._box(polys[i])
		for j in range(i + 1, polys.size()):
			if not bi.intersects(TTTerrain._box(polys[j])):
				continue
			var a: Dictionary = layout.pieces[i]
			var b: Dictionary = layout.pieces[j]
			if (a.traits as Array).has("ladder") or (b.traits as Array).has("ladder"):
				continue
			# A door or an opening is in its building's wall.
			if _doorway(a) or _doorway(b):
				continue
			# One standing on the other (a container on a container) is not an overlap.
			if float(a.get("base", 0.0)) >= float(b.height) - 1e-3 or float(b.get("base", 0.0)) >= float(a.height) - 1e-3:
				continue
			var area := 0.0
			for q in Geometry2D.intersect_polygons(polys[i], polys[j]):
				area += absf(_area(q))
			if area > 0.02:
				probs.append("overlap: %s and %s" % [str(a.id), str(b.id)])
	# Symmetry: every piece has its images.
	var sym := symmetry(c.zones)
	for p in layout.pieces:
		var at: Array = p.at
		for im in images(sym, s, float(at[0]), float(at[1]), float(p.get("rotation", 0.0))).slice(1):
			if not _has_image(layout.pieces, p, im):
				probs.append("symmetry: %s has no image at (%.2f, %.2f)" % [str(p.id), im[0], im[1]])
				break

static func _doorway(p: Dictionary) -> bool:
	return (p.traits as Array).has("door") or (p.traits as Array).has("opening")

static func _has_image(pieces: Array, p: Dictionary, im: Array) -> bool:
	for q in pieces:
		if str(q.look) != str(p.look) or absf(float(q.height) - float(p.height)) > 1e-4 or str(q.shape) != str(p.shape):
			continue
		if absf(float(q.at[0]) - float(im[0])) > 0.01 or absf(float(q.at[1]) - float(im[1])) > 0.01:
			continue
		if str(p.shape) == "rect":
			var d := fposmod(float(q.get("rotation", 0.0)) - float(im[2]), 360.0)
			var same := d < 0.01 or d > 359.99
			if not p.has("slope") and absf(d - 180.0) < 0.01:
				same = true
			if not same:
				continue
		return true
	return false

static func _check_height(t: TTTerrain, layout: Dictionary, c: Dictionary, probs: Array) -> void:
	var top := 0.0
	for i in t.node_h.size():
		top = maxf(top, t.node_h[i])
	match c.height:
		"flat":
			if top > FLAT_MAX + 1e-3:
				probs.append("height: a flat table has a place %.1f\" up" % top)
		"low":
			if top > LOW_MAX + 1e-3:
				probs.append("height: a low table has a place %.1f\" up" % top)
		"tall":
			var tall := false
			for p in layout.pieces:
				# Storeys: the ground floor and one for each floor over it.
				if p.has("floors") and (p.floors as Array).size() + 1 >= 3:
					tall = true
			if not tall:
				probs.append("height: no structure of three storeys or more")
			if top > 15.0 + 1e-3:
				probs.append("height: a place %.1f\" up" % top)
	for id in t.links:
		var l: Dictionary = t.links[id]
		if str(l.kind) == "up" and bool(l.get("ladder", false)) and float(l.d) > CLIMB_MAX + 1e-3:
			probs.append("climbs: a ladder climb of %.1f\"" % float(l.d))
			break

static func _check_zones(t: TTTerrain, layout: Dictionary, zl: Array, s: float, probs: Array) -> void:
	for z in zl:
		for r: Rect2 in z.rects:
			var rp := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
			for p in layout.pieces:
				var poly := TTTerrain.shape_polygon(p)
				if not TTTerrain._box(poly).intersects(r.grow(-0.01)):
					continue
				var area := 0.0
				for q in Geometry2D.intersect_polygons(poly, rp):
					area += absf(_area(q))
				if area < 0.01:
					continue
				var tr: Array = p.traits
				var raised: bool = tr.has("elevated") or p.has("floors") or p.has("slope")
				if raised or tr.has("hazard"):
					probs.append("zones: %s stands in zone %d" % [str(p.id), z.side])
				elif not z.big and not (float(p.height) <= 0.85 and not tr.has("ladder")):
					probs.append("zones: %s (%.1f\" tall) stands in zone %d" % [str(p.id), float(p.height), z.side])
			# Open: of the cells where a fighter's centre may be set up (the zone less 3/4"), those
			# with a base standing on the ground.
			var cells := 0
			var open := 0
			var inner := r.grow(-0.75)
			for y in range(floori(inner.position.y / t.CELL), ceili(inner.end.y / t.CELL)):
				for x in range(floori(inner.position.x / t.CELL), ceili(inner.end.x / t.CELL)):
					if x < 0 or y < 0 or x >= t.cols or y >= t.rows:
						continue
					cells += 1
					var ci := y * t.cols + x
					for n in t.cell_nodes[ci]:
						if t.node_h[n] < 0.1:
							open += 1
							break
			var want := BIG_ZONE_OPEN if z.big else ZONE_OPEN
			if cells > 0 and float(open) / cells < want:
				probs.append("zones: zone %d is %.0f%% open, not %.0f%%" % [z.side, 100.0 * open / cells, 100.0 * want])
		# Its table edge: room for late fighters to come on.
		if not z.big:
			for e in z.edges:
				var r: Rect2 = z.rects[0]
				var along := 0
				var free := 0
				for k in range(0, int(maxf(r.size.x, r.size.y) / t.CELL)):
					var q := Vector2.ZERO
					match str(e):
						"n":
							q = Vector2(r.position.x + (k + 0.5) * t.CELL, 0.25)
						"s":
							q = Vector2(r.position.x + (k + 0.5) * t.CELL, s - 0.25)
						"w":
							q = Vector2(0.25, r.position.y + (k + 0.5) * t.CELL)
						"e":
							q = Vector2(s - 0.25, r.position.y + (k + 0.5) * t.CELL)
					if not r.grow(0.01).has_point(q):
						continue
					along += 1
					for n in t.cell_nodes[t.cell_index(q)]:
						if t.node_h[n] < 0.1:
							free += 1
							break
				if along > 0 and float(free) / along < 0.6:
					probs.append("zones: zone %d's %s edge is %.0f%% open" % [z.side, e, 100.0 * free / along])

## Nodes reached from the ground of the first zone without a jump test (walking, stairs,
## ramps, ladders up to 6", steps down up to 2", gaps up to 1"; no face is climbed), and
## nodes from which the ground is reached again (the same, and jumps down of up to 6": a
## fighter who jumped onto a container gets off it as on a hand-made table). A place on a
## piece marked "cover_only" need not be reached (it is cover by design); it must still have
## a way down. Returns the reached set.
static func _check_levels(t: TTTerrain, zl: Array, probs: Array) -> Dictionary:
	var start := _zone_ground(t, zl[0])
	if start.is_empty():
		probs.append("levels: no ground in zone 0")
		return {}
	var fwd := _bfs(t, start, false, false)
	var back := _bfs(t, start, true, true)
	var lost := 0
	var stuck := 0
	var where := Vector3.ZERO
	for n in t.node_h.size():
		if not fwd.has(n) and not _cover_only(t, n):
			lost += 1
			where = Vector3(t.node_xy[n].x, t.node_xy[n].y, t.node_h[n])
		elif not back.has(n):
			stuck += 1
			where = Vector3(t.node_xy[n].x, t.node_xy[n].y, t.node_h[n])
	if lost > 0:
		probs.append("levels: %d places can't be reached from the ground (one at %.1f, %.1f, %.1f\" up)" % [lost, where.x, where.y, where.z])
	if stuck > 0:
		probs.append("levels: %d places have no way back down without a jump (one at %.1f, %.1f, %.1f\" up)" % [stuck, where.x, where.y, where.z])
	return fwd

## Is this node on a piece the layout marks cover only ("cover_only": no way up is meant;
## a fighter may still land on it by a jump or a fall)?
static func _cover_only(t: TTTerrain, n: int) -> bool:
	var pi := int(t.surfaces[t.node_s[n]].piece)
	return pi >= 0 and bool(t.pieces[pi].src.get("cover_only", false))

## Of every piece with a place to stand above the ground, how much is reached from the
## ground by walking, stairs, ramps, ladders, steps down to 2" and gaps to 1" (no jump test,
## no face climbed): {piece id: {"places": nodes, "reached": nodes, "top": its highest
## place, "cover_only": as the layout marks it}}. For tables made by hand and by the
## generator alike (tools/turf_reach.gd prints it).
static func reach_report(layout: Dictionary) -> Dictionary:
	var t := TTTerrain.of(layout)
	var fwd := ground_reach(t)
	return _report(t, fwd)

## The nodes reached from anywhere on the ground with no jump test and no face climbed:
## {node: true}.
static func ground_reach(t: TTTerrain) -> Dictionary:
	var start: Array = []
	for n in t.node_h.size():
		if t.node_s[n] == 0:
			start.append(n)
	return _bfs(t, start, false, false)

static func _report(t: TTTerrain, fwd: Dictionary) -> Dictionary:
	var out := {}
	for n in t.node_h.size():
		var pi := int(t.surfaces[t.node_s[n]].piece)
		if pi < 0 or t.node_h[n] < TTTerrain.STEP:
			continue
		var pc: Dictionary = t.pieces[pi]
		if not out.has(pc.id):
			out[pc.id] = {"places": 0, "reached": 0, "top": 0.0, "cover_only": bool(pc.src.get("cover_only", false))}
		var e: Dictionary = out[pc.id]
		e.places += 1
		e.top = maxf(float(e.top), t.node_h[n])
		if fwd.has(n):
			e.reached += 1
	return out

static func _zone_ground(t: TTTerrain, z: Dictionary) -> Array:
	var out: Array = []
	for r: Rect2 in z.rects:
		for y in range(floori(r.position.y / t.CELL), ceili(r.end.y / t.CELL)):
			for x in range(floori(r.position.x / t.CELL), ceili(r.end.x / t.CELL)):
				if x < 0 or y < 0 or x >= t.cols or y >= t.rows:
					continue
				for n in t.cell_nodes[y * t.cols + x]:
					if t.node_h[n] < 0.1:
						out.append(n)
	return out

## Breadth-first over the graph from start, by moves that need no jump test; reverse: the
## nodes from which start is reached.
static func _bfs(t: TTTerrain, start: Array, reverse: bool, drops: bool) -> Dictionary:
	var adj := _adjacency(t, reverse, drops)
	var seen := {}
	var queue: Array = start.duplicate()
	for n in start:
		seen[n] = true
	var i := 0
	while i < queue.size():
		var n: int = queue[i]
		i += 1
		for m in adj.get(n, []):
			if not seen.has(m):
				seen[m] = true
				queue.append(m)
	return seen

## node -> nodes reached in one move with no jump test (through any connector between).
static func _adjacency(t: TTTerrain, reverse: bool, drops: bool = false) -> Dictionary:
	var adj := {}
	var n_nodes := t.node_h.size()
	for n in n_nodes:
		for m in t.astar.get_point_connections(n):
			var to := -1
			if t.links.has(m) and str(t.links[m].kind) == "door":
				# Through a doorway (a shut door can be opened: it counts).
				if not bool(t.links[m].shut):
					for o in t.links[m].outs:
						var da := int(o) if reverse else n
						var db := n if reverse else int(o)
						if not adj.has(da):
							adj[da] = []
						adj[da].append(db)
				continue
			if m < n_nodes:
				to = m
			elif t.links.has(m):
				var l: Dictionary = t.links[m]
				# A gap is recorded once, from one end, and joins both ways; a climb or drop
				# goes one way.
				var other := -1
				if int(l.from) == n:
					other = int(l.to)
				elif str(l.kind) == "gap" and int(l.to) == n:
					other = int(l.from)
				if other < 0:
					continue
				var ok := false
				match str(l.kind):
					"up":
						# Up only by a ladder: no face is climbed.
						ok = bool(l.get("ladder", false)) and float(l.d) <= CLIMB_MAX + 1e-3
					"down":
						ok = bool(l.get("ladder", false)) or float(l.d) <= (TurfRules.MAX_DROP if drops else TurfRules.FREE_DROP) + 1e-3
					"gap":
						ok = float(l.g) <= TurfRules.FREE_GAP + 1e-3
				if ok:
					to = other
			if to < 0:
				continue
			var a := to if reverse else n
			var b := n if reverse else to
			if not adj.has(a):
				adj[a] = []
			adj[a].append(b)
	return adj

static func _check_paths(t: TTTerrain, zl: Array, probs: Array) -> void:
	var start := _zone_ground(t, zl[0])
	if start.is_empty():
		return
	var seen := {}
	var queue: Array = start.duplicate()
	for n in start:
		seen[n] = true
	var n_nodes := t.node_h.size()
	var i := 0
	while i < queue.size():
		var n: int = queue[i]
		i += 1
		for m in t.astar.get_point_connections(n):
			if m < n_nodes and t.node_h[m] < 0.1 and not seen.has(m):
				seen[m] = true
				queue.append(m)
	for z in zl.slice(1):
		var joined := false
		for n in _zone_ground(t, z):
			if seen.has(n):
				joined = true
				break
		if not joined:
			probs.append("paths: zone %d has no way on the ground to zone 0" % z.side)

## Every door and opening joins the places on its two sides (nothing stands in front of it).
static func _check_doors(t: TTTerrain, probs: Array) -> void:
	for d in t.doors:
		if (d.open_links as Array).is_empty() and (d.through as Array).is_empty():
			probs.append("doors: %s leads nowhere (%.1f, %.1f, %.1f\" up)" % [str(d.id), d.mid.x, d.mid.y, float(d.lo)])

static func _check_ladders(t: TTTerrain, probs: Array) -> void:
	var bad := ladders_through_walls(t)
	if not bad.is_empty():
		probs.append("ladders: %s reaches through %s's wall (%.1f, %.1f, %.1f\" up)" % [bad[0].ladder, bad[0].wall, bad[0].at.x, bad[0].at.y, bad[0].at.z])

## Every ladder climb (up or down) that reaches through a building's wall: one end on the
## other side of the outline from the ladder that carries it, and not through a doorway. A
## ladder that stands too near a wall reaches past it where the wall does not cut the climb,
## at the roof (a roof has no walls). The top of a climb onto that building's own roof is
## not counted: a ladder outside may go up to a roof. For tables made by hand and by the
## generator alike. [{"ladder": id, "wall": id, "at": Vector3 (the end past the wall)}]
static func ladders_through_walls(t: TTTerrain) -> Array:
	var out: Array = []
	if t.walled.is_empty():
		return out
	var lads: Array = []
	for i in t.pieces.size():
		if (t.pieces[i].traits as Array).has("ladder"):
			lads.append(i)
	for id in t.links:
		var l: Dictionary = t.links[id]
		var kind := str(l.kind)
		if not (kind == "up" or kind == "down") or not bool(l.get("ladder", false)):
			continue
		if not (l.get("doors", []) as Array).is_empty():
			continue
		var lo: int = int(l.from) if kind == "up" else int(l.to)
		var hi: int = int(l.to) if kind == "up" else int(l.from)
		for li in lads:
			var lp: Dictionary = t.pieces[li]
			if t.node_h[lo] < float(lp.base) - TTTerrain.STEP or t.node_h[hi] > float(lp.height) + TTTerrain.STEP:
				continue
			if not (Geometry2D.is_point_in_polygon(t.node_xy[lo], lp.grown) or Geometry2D.is_point_in_polygon(t.node_xy[hi], lp.grown)):
				continue
			var lc: Vector2 = TTTerrain._box(lp.poly).get_center()
			for wi in t.walled:
				var wp: Dictionary = t.pieces[wi]
				var side := Geometry2D.is_point_in_polygon(lc, wp.poly)
				for n in [lo, hi]:
					var inside := Geometry2D.is_point_in_polygon(t.node_xy[n], wp.poly)
					if n == hi and inside and t.node_h[n] >= float(wp.height) - 0.05:
						continue
					if inside != side:
						var e := {"ladder": str(lp.id), "wall": str(wp.id),
							"at": Vector3(t.node_xy[n].x, t.node_xy[n].y, t.node_h[n])}
						if not out.has(e):
							out.append(e)
	return out

static func _check_objectives(t: TTTerrain, c: Dictionary, s: float, reach: Dictionary, probs: Array) -> void:
	for o in objective_spots(c.zones, s):
		if not _open_near(t, o.at, reach):
			probs.append("objectives: %s at (%.1f, %.1f) has no open, reachable ground within %.0f\"" % [o.what, o.at.x, o.at.y, OBJECTIVE_NUDGE])

## Where the scenario would put an objective asked for at p (TurfScenario.stand_spot: the
## first spot outward, in half-inch rings, where a base fits on the ground, not against a
## wall) is within OBJECTIVE_NUDGE of p, out of hazards, and reached from the ground without
## a jump.
static func _open_near(t: TTTerrain, p: Vector2, reach: Dictionary) -> bool:
	var s := t.size
	for ring in 25:
		var r := ring * 0.5
		var n := 1 if ring == 0 else 8 + ring * 2
		for k in n:
			var q := p + Vector2.RIGHT.rotated(TAU * k / n) * r
			q = Vector2(clampf(q.x, 1.0, s.x - 1.0), clampf(q.y, 1.0, s.y - 1.0))
			var lv := t.stand_list(q)
			if lv.is_empty() or float(lv[0][0]) > TurfScenario.GROUND or t.by_wall(q, 0.0):
				continue
			# The first spot it finds is where it goes.
			var z := float(lv[0][0])
			if r > OBJECTIVE_NUDGE or t.traits_at(q, z).has("hazard"):
				return false
			var node := t.node_at(q, z)
			return node >= 0 and reach.has(node)
	return false

## Is any line of sight open between two sides' zones? [] if not, else [eye, toward, side
## a, side b]. Zones hold only ground (no raised place), so every line runs between 0.25"
## and 1" up and the question is flat: a line is stopped by a piece that blocks sight from
## the ground to over an inch. Eyes are taken a quarter inch apart along each zone's edge
## (a free line from inside a zone leaves it through its edge); the blockers are shrunk
## by more than half that spacing, so a line missed between two eyes is missed by neither
## (and a line through a gap between two touching blockers counts as open: the answer
## errs toward "seen"). Eyes stand half a base inside a zone (where a fighter's centre may
## be set up); lines go to anywhere in the other zone (the edges of its bases). Both ways.
static func sight_gap(layout: Dictionary, zl: Array) -> Array:
	var s := float(layout.size[0])
	var table := Rect2(0, 0, s, s)
	var blockers := _sight_blockers(layout)
	for za in zl:
		for zb in zl:
			if int(za.side) == int(zb.side):
				continue
			for ra: Rect2 in za.rects:
				for rb: Rect2 in zb.rects:
					# Eyes: where a base's centre may be set up (half a base inside the zone);
					# targets: anywhere a base reaches (the zone itself, edges of bases too).
					var a := ra.grow(-0.5).intersection(table)
					var b := rb.intersection(table)
					var use: Array = []
					for bl in blockers:
						if not (bl.box as Rect2).intersects(a) and not (bl.box as Rect2).intersects(b):
							use.append(bl)
					var g := _rect_sees(a, b, use, s)
					if not g.is_empty():
						return [g[0], g[1], int(za.side), int(zb.side)]
	return []

## The pieces that stop lines between bases on the ground, as convex parts ready for
## sight_gap: pieces that touch or overlap are merged first (a wall of containers end to
## end is one wall), then shrunk, then cut into convex parts that meet edge to edge.
## [{"poly", "box" (of the unshrunk outline), "c"}].
static func _sight_blockers(layout: Dictionary) -> Array:
	var s := float(layout.size[0])
	var polys: Array = []
	for p in layout.pieces:
		var tr: Array = p.traits
		if not tr.has("blocks_sight") or float(p.height) < SIGHT_TALL or float(p.get("base", 0.0)) > SIGHT_BASE:
			continue
		var poly := TTTerrain.shape_polygon(p)
		# Flush with the table's edge: nothing passes between it and the edge, so it is
		# carried on past the edge (shrinking must not open a slit there).
		var out := PackedVector2Array()
		for q in poly:
			var v := q
			if v.x < 0.01:
				v.x = -1.0
			elif v.x > s - 0.01:
				v.x = s + 1.0
			if v.y < 0.01:
				v.y = -1.0
			elif v.y > s - 0.01:
				v.y = s + 1.0
			out.append(v)
		polys.append(out)
	# Merge every group that touches.
	var merged := true
	while merged:
		merged = false
		for i in polys.size():
			for j in range(i + 1, polys.size()):
				if not TTTerrain._box(polys[i]).grow(0.01).intersects(TTTerrain._box(polys[j])):
					continue
				var m := Geometry2D.merge_polygons(_grown_tiny(polys[i]), _grown_tiny(polys[j]))
				var outer: Array = []
				for q in m:
					if not Geometry2D.is_polygon_clockwise(q):
						outer.append(q)
				if outer.size() == 1:
					polys[i] = outer[0]
					polys.remove_at(j)
					merged = true
					break
			if merged:
				break
	var out: Array = []
	for poly in polys:
		var box := TTTerrain._box(poly)
		for sh in Geometry2D.offset_polygon(poly, -SHRINK):
			if Geometry2D.is_polygon_clockwise(sh):
				continue
			for part in Geometry2D.decompose_polygon_in_convex(sh):
				out.append({"poly": part, "box": box, "c": _centroid(part)})
	return out

## A hair bigger, so pieces that only touch merge.
static func _grown_tiny(poly: PackedVector2Array) -> PackedVector2Array:
	var g := Geometry2D.offset_polygon(poly, 0.005)
	return g[0] if not g.is_empty() else poly

static func _rect_sees(a: Rect2, b: Rect2, blockers: Array, s: float) -> Array:
	if a.intersects(b):
		return [a.get_center(), b.get_center()]
	var bpoly := PackedVector2Array([b.position, Vector2(b.end.x, b.position.y), b.end, Vector2(b.position.x, b.end.y)])
	var sides := [[a.position, Vector2(a.end.x, a.position.y)], [Vector2(a.end.x, a.position.y), a.end],
		[a.end, Vector2(a.position.x, a.end.y)], [Vector2(a.position.x, a.end.y), a.position]]
	for sd in sides:
		var p0: Vector2 = sd[0]
		var p1: Vector2 = sd[1]
		# A side along the table's edge has nothing beyond it.
		if (absf(p0.x - p1.x) < 1e-4 and (p0.x < 1e-3 or p0.x > s - 1e-3)) or (absf(p0.y - p1.y) < 1e-4 and (p0.y < 1e-3 or p0.y > s - 1e-3)):
			continue
		var n := maxi(1, ceili(p0.distance_to(p1) / EYE_STEP))
		for k in n + 1:
			var eye := p0.lerp(p1, float(k) / n)
			var g := _eye_sees(eye, b, bpoly, blockers)
			if not g.is_empty():
				return g
	return []

static func _eye_sees(eye: Vector2, b: Rect2, bpoly: PackedVector2Array, blockers: Array) -> Array:
	var dir0 := (b.get_center() - eye).angle()
	var lo := INF
	var hi := -INF
	for q in bpoly:
		var o := wrapf((q - eye).angle() - dir0, -PI, PI)
		lo = minf(lo, o)
		hi = maxf(hi, o)
	var spans: Array = []
	for bl in blockers:
		var ca := ((bl.c as Vector2) - eye).angle()
		var oc := wrapf(ca - dir0, -PI, PI)
		if absf(oc) > PI * 0.8:
			continue
		var alo := INF
		var ahi := -INF
		for q in bl.poly:
			var o := oc + wrapf((q - eye).angle() - ca, -PI, PI)
			alo = minf(alo, o)
			ahi = maxf(ahi, o)
		var s0 := maxf(alo, lo)
		var s1 := minf(ahi, hi)
		if s1 <= s0:
			continue
		var mid := Vector2.RIGHT.rotated(dir0 + (s0 + s1) * 0.5)
		if _ray_dist(eye, mid, bl.poly) < _ray_dist(eye, mid, bpoly):
			spans.append([s0, s1])
	spans.sort_custom(func(x, y): return x[0] < y[0])
	var cur := lo
	for sp in spans:
		if float(sp[0]) > cur + 1e-7:
			return [eye, eye + Vector2.RIGHT.rotated(dir0 + (cur + float(sp[0])) * 0.5) * 10.0]
		cur = maxf(cur, float(sp[1]))
	if cur < hi - 1e-7:
		return [eye, eye + Vector2.RIGHT.rotated(dir0 + (cur + hi) * 0.5) * 10.0]
	return []

static func _ray_dist(o: Vector2, d: Vector2, poly: PackedVector2Array) -> float:
	var far := o + d * 1000.0
	var best := INF
	for i in poly.size():
		var hit: Variant = Geometry2D.segment_intersects_segment(o, far, poly[i], poly[(i + 1) % poly.size()])
		if hit != null:
			best = minf(best, o.distance_to(hit))
	return best

## The share of the ground a base can stand on that is in cover or within 1" (base edge to
## piece) of a piece an inch or more tall.
static func cover_share(t: TTTerrain, layout: Dictionary) -> float:
	var near := PackedByteArray()
	near.resize(t.cols * t.rows)
	for p in layout.pieces:
		var tr: Array = p.traits
		var counts := tr.has("cover") or ((tr.has("blocks_sight") or tr.has("elevated") or tr.has("impassable")) and float(p.height) >= 1.0 and float(p.get("base", 0.0)) < 1.0)
		if not counts or tr.has("ladder"):
			continue
		var poly := TTTerrain.shape_polygon(p)
		var reach := 0.0 if tr.has("cover") and not tr.has("blocks_sight") else 1.5
		var box := TTTerrain._box(poly).grow(reach)
		for y in range(maxi(0, floori(box.position.y / t.CELL)), mini(t.rows, ceili(box.end.y / t.CELL))):
			for x in range(maxi(0, floori(box.position.x / t.CELL)), mini(t.cols, ceili(box.end.x / t.CELL))):
				var ci := y * t.cols + x
				if near[ci] == 1:
					continue
				if TTTerrain.distance_to_poly(t.cell_center(ci), poly) <= reach + 1e-4:
					near[ci] = 1
	var ground := 0
	var by := 0
	for ci in t.cols * t.rows:
		for n in t.cell_nodes[ci]:
			if t.node_h[n] < 0.1:
				ground += 1
				by += near[ci]
				break
	return float(by) / maxi(1, ground)

static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5

static func _centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for q in poly:
		c += q
	return c / maxi(1, poly.size())

# ── One try ──────────────────────────────────────────────────────────────────

class _Gen:
	var c: Dictionary
	var s := 36.0
	var sym := "rot2"
	var rng := RandomNumberGenerator.new()
	var pieces: Array = []
	## Footprints taken: [{"rect": Rect2, "cat": String}].
	var taken: Array = []
	var zones: Array = []
	## Rects kept clear of everything but cover: small zones grown; big zones: of raised
	## places and hazards only.
	var keep_small: Array = []
	var keep_big: Array = []
	var keep_spots: Array = []
	var keep_crates: Array = []
	## Placing screens (they may stand on a crate's square).
	var screening := false
	var why := ""
	var n_id := 0
	## Hollow buildings placed: [{"rect", "levels": [heights], "piece"}] (for bridges).
	var halls: Array = []
	## Ground cells (half an inch) a base can't walk on: solid things grown by half a base. A
	## piece that would cut ground off from the first zone is not placed.
	var gcols := 1
	var blocked := PackedByteArray()
	var zone0_cells: Array = []

	## Which try this is (from 0). Late tries loosen what the first ones keep to.
	var attempt := 0

	func _init(ch: Dictionary, attempt_no: int) -> void:
		attempt = attempt_no
		c = ch
		s = float(c.size)
		sym = TurfTableGen.symmetry(c.zones)
		rng.seed = ("turf-table|%s|%s|%d" % [TurfTableGen.code_of(c), c.zones, attempt_no]).hash()
		zones = TurfTableGen.zone_list(c.zones, s)
		for z in zones:
			for r: Rect2 in z.rects:
				if z.big:
					keep_big.append(r.grow(0.5))
				else:
					keep_small.append(r.grow(0.25))
		gcols = ceili(s / TTTerrain.CELL)
		blocked.resize(gcols * gcols)
		for r: Rect2 in zones[0].rects:
			for y in range(maxi(0, floori(r.position.y / TTTerrain.CELL)), mini(gcols, ceili(r.end.y / TTTerrain.CELL))):
				for x in range(maxi(0, floori(r.position.x / TTTerrain.CELL)), mini(gcols, ceili(r.end.x / TTTerrain.CELL))):
					zone0_cells.append(y * gcols + x)
		for o in TurfTableGen.objective_spots(c.zones, s):
			# Room at the marker and the caches; a small square where each crate may fall (kept
			# from structures and solid cover; a thin screen may stand there, the crate goes by).
			if o.what.begins_with("a crate"):
				keep_crates.append(Rect2(o.at - Vector2(0.75, 0.75), Vector2(1.5, 1.5)))
			else:
				keep_spots.append(Rect2(o.at - Vector2(1.5, 1.5), Vector2(3, 3)))

	func build() -> Dictionary:
		var fill: float = TurfTableGen.FILL[c.crowd]
		var area_goal := fill * s * s
		_structures()
		if why != "":
			return {}
		_bridges()
		if not _screens():
			return {}
		var guard := 0
		while _covered() < area_goal and guard < 400:
			guard += 1
			_place_small()
		# A raid's half and an ambush's centre take only what may stand there: filled on their own.
		for z in zones:
			if not z.big:
				continue
			var r: Rect2 = z.rects[0]
			var goal := fill * 0.6 * r.get_area()
			guard = 0
			while _covered_in(r) < goal and guard < 200:
				guard += 1
				_place_small(r.grow(-1.0), true)
		_hazards()
		_prune_doors()
		var name := TurfTableGen.title(c)
		var code := TurfTableGen.code_of(c)
		return {"id": "gen-%s-%s" % [code, c.zones], "name": name, "size": [s, s], "pieces": pieces,
			"generated": {"code": code, "zones": c.zones, "version": 1}}

	# ── Draws (integers only) ──

	func _q(lo: float, hi: float) -> float:
		return rng.randi_range(roundi(lo * 4.0), roundi(hi * 4.0)) / 4.0

	func _pick(list: Array) -> Variant:
		return list[rng.randi_range(0, list.size() - 1)]

	func _chance(pct: int) -> bool:
		return rng.randi_range(0, 99) < pct

	# ── Pieces and placing ──

	## Ground taken by pieces that stand on it (not decks on legs, nor ladders).
	func _covered_in(r: Rect2) -> float:
		var a := 0.0
		for tk in taken:
			if float(tk.lo) < 1.0 and tk.cat != "ladder":
				a += (tk.rect as Rect2).intersection(r).get_area()
		return a

	func _covered() -> float:
		return _covered_in(Rect2(0, 0, s, s))

	static func _rect(kind: String, look: String, traits: Array, h: float, x: float, y: float, w: float, d: float, extra: Dictionary = {}) -> Dictionary:
		var p := {"kind": kind, "look": look, "traits": traits.duplicate(), "height": h, "shape": "rect", "at": [x, y], "size": [w, d], "rotation": 0.0}
		for k in extra:
			p[k] = extra[k]
		return p

	static func _circle(kind: String, look: String, traits: Array, h: float, x: float, y: float, r: float) -> Dictionary:
		return {"kind": kind, "look": look, "traits": traits.duplicate(), "height": h, "shape": "circle", "at": [x, y], "radius": r}

	## A module's pieces (local, centred on 0, 0) turned k quarter turns and moved to (x, y).
	static func _moved(local: Array, x: float, y: float, k: int) -> Array:
		var out: Array = []
		for p in local:
			var q: Dictionary = p.duplicate(true)
			var at := Vector2(float(p.at[0]), float(p.at[1]))
			for i in k:
				at = Vector2(-at.y, at.x)
			q.at = [x + at.x, y + at.y]
			if q.shape == "rect":
				q.rotation = fposmod(float(p.get("rotation", 0.0)) + 90.0 * k, 360.0)
			out.append(q)
		return out

	static func _foot(local: Array) -> Rect2:
		var r := Rect2()
		var first := true
		for p in local:
			var box := TTTerrain._box(TTTerrain.shape_polygon(p))
			r = box if first else r.merge(box)
			first = false
		return r

	static func _foot_moved(f: Rect2, x: float, y: float, k: int) -> Rect2:
		var a := f.position
		var b := f.end
		for i in k:
			a = Vector2(-a.y, a.x)
			b = Vector2(-b.y, b.x)
		var r := Rect2(a, Vector2.ZERO).expand(b)
		r.position += Vector2(x, y)
		return r

	## The images of a footprint under the table's symmetry.
	func _foot_images(r: Rect2) -> Array:
		var out: Array = []
		for im in TurfTableGen.images(sym, s, r.position.x, r.position.y, 0.0):
			var im2: Array = TurfTableGen.images(sym, s, r.end.x, r.end.y, 0.0)[out.size()]
			out.append(Rect2(Vector2(im[0], im[1]), Vector2.ZERO).expand(Vector2(im2[0], im2[1])))
		return out

	static func _flat(sets: Array) -> Array:
		var out: Array = []
		for st in sets:
			out.append_array(st)
		return out

	## The pieces under each of the table's symmetries: [[pieces], ...], the pieces first.
	func _image_sets(placed: Array) -> Array:
		var n := TurfTableGen.images(sym, s, 0.0, 0.0, 0.0).size()
		var out: Array = []
		for i in n:
			var lst: Array = []
			for p in placed:
				var im: Array = TurfTableGen.images(sym, s, float(p.at[0]), float(p.at[1]), float(p.get("rotation", 0.0)))[i]
				var q: Dictionary = p.duplicate(true)
				q.at = [im[0], im[1]]
				if q.shape == "rect":
					q.rotation = im[2]
				lst.append(q)
			out.append(lst)
		return out

	## What a piece takes: its box seen from above and the heights it fills.
	static func _span(p: Dictionary) -> Dictionary:
		var lo := float(p.get("base", 0.0))
		if p.has("slope"):
			lo = 0.0
		return {"rect": TTTerrain._box(TTTerrain.shape_polygon(p)), "lo": lo, "hi": float(p.height)}

	## Do two spans clash: overlapping from above (grown by margin) and in height (one well
	## under the other, a crate under a deck on legs, does not)?
	static func _clash(a: Dictionary, b: Dictionary, margin: float) -> bool:
		if float(a.hi) + 0.25 <= float(b.lo) or float(b.hi) + 0.25 <= float(a.lo):
			return false
		return (a.rect as Rect2).grow(margin).intersects(b.rect)

	## May these pieces of this category go here, with their images, margin inches clear of
	## what is taken?
	func _free_pieces(placed: Array, cat: String, margin: float) -> bool:
		var sets := _image_sets(placed)
		var spans: Array = []
		for i in sets.size():
			for p in sets[i]:
				var sp := _span(p)
				sp["set"] = i
				var fr: Rect2 = sp.rect
				# A doorway is in its building's wall: the building is checked for it (one that
				# faces the table's edge is taken off when the table is done).
				if TurfTableGen._doorway(p):
					continue
				if fr.position.x < -1e-3 or fr.position.y < -1e-3 or fr.end.x > s + 1e-3 or fr.end.y > s + 1e-3:
					return false
				for tk in taken:
					if _clash(sp, tk, margin):
						return false
				for o in spans:
					if int(o.set) != i and _clash(sp, o, margin):
						return false
				if cat != "cover" or _blocks_walk(p):
					for k in keep_small:
						if (k as Rect2).intersects(fr):
							return false
					for k in keep_spots:
						if (k as Rect2).intersects(fr):
							return false
					# From the 30th try a building may stand on a crate's square (its ground floor is open
					# ground a crate can land on): small tables are crowded with those squares.
					if not screening and not (attempt >= 30 and p.has("floors")) and not (attempt >= 30 and (p.traits as Array).has("ladder")):
						for k in keep_crates:
							if (k as Rect2).intersects(fr):
								return false
				if cat == "raised" or cat == "hazard":
					for k in keep_big:
						if (k as Rect2).intersects(fr):
							return false
				spans.append(sp)
		return true

	## Does a piece stop a base walking on the ground (a wall, a block, a container, stairs, a
	## building's walls)? Decks on legs are walked under; sight screens walked through; a
	## building is gone into only by its doors.
	static func _blocks_walk(p: Dictionary) -> bool:
		var tr: Array = p.traits
		if p.has("floors") and bool(p.get("walls", true)):
			return true
		if tr.has("ladder") or p.has("floors") or float(p.get("base", 0.0)) >= 1.5:
			return false
		return tr.has("impassable") or tr.has("elevated") or p.has("slope")

	func _mark(grid: PackedByteArray, p: Dictionary) -> void:
		var poly := TTTerrain.shape_polygon(p)
		var box := TTTerrain._box(poly).grow(0.5)
		var cell := TTTerrain.CELL
		for y in range(maxi(0, floori(box.position.y / cell)), mini(gcols, ceili(box.end.y / cell))):
			for x in range(maxi(0, floori(box.position.x / cell)), mini(gcols, ceili(box.end.x / cell))):
				if TTTerrain.distance_to_poly(Vector2(x + 0.5, y + 0.5) * cell, poly) < 0.5:
					grid[y * gcols + x] = 1

	## Would these pieces (all images) cut any open ground off from the first zone (more than a
	## few cells: slivers no base fits anyway)?
	func _seals(sets_flat: Array) -> bool:
		var grid := blocked.duplicate()
		var any := false
		for p in sets_flat:
			if _blocks_walk(p):
				_mark(grid, p)
				any = true
		if not any:
			return false
		var seen := PackedByteArray()
		seen.resize(grid.size())
		var queue := PackedInt32Array()
		for ci in zone0_cells:
			if grid[ci] == 0 and seen[ci] == 0:
				seen[ci] = 1
				queue.append(ci)
		var i := 0
		while i < queue.size():
			var ci := queue[i]
			i += 1
			var x := ci % gcols
			var y := ci / gcols
			if x + 1 < gcols and grid[ci + 1] == 0 and seen[ci + 1] == 0:
				seen[ci + 1] = 1
				queue.append(ci + 1)
			if x > 0 and grid[ci - 1] == 0 and seen[ci - 1] == 0:
				seen[ci - 1] = 1
				queue.append(ci - 1)
			if y + 1 < gcols and grid[ci + gcols] == 0 and seen[ci + gcols] == 0:
				seen[ci + gcols] = 1
				queue.append(ci + gcols)
			if y > 0 and grid[ci - gcols] == 0 and seen[ci - gcols] == 0:
				seen[ci - gcols] = 1
				queue.append(ci - gcols)
		var cut := 0
		for ci in grid.size():
			if grid[ci] == 0 and seen[ci] == 0:
				cut += 1
				if cut > 3:
					return true
		return false

	## Adds pieces and their images; takes what they take.
	func _add(placed: Array, cat: String) -> void:
		var sets := _image_sets(placed)
		var base_ids: Array = []
		for p in placed:
			n_id += 1
			base_ids.append("%s%d" % [str(p.look).substr(0, 4), n_id])
		var suffix := ["", "_b", "_c", "_d"]
		for i in sets.size():
			for j in placed.size():
				var q: Dictionary = sets[i][j]
				q["id"] = str(base_ids[j]) + str(suffix[i])
				pieces.append(q)
				var sp := _span(q)
				sp["cat"] = cat
				if TurfTableGen._doorway(q):
					# In its building's wall, which takes the room.
					continue
				taken.append(sp)
				if _blocks_walk(q):
					_mark(blocked, q)

	## Tries spots for a module until one is free. area: where its centre may go. Returns the
	## pieces placed ([] if none fitted).
	func _try(local: Array, cat: String, margin: float, tries: int = 30, area: Rect2 = Rect2()) -> Array:
		var where := area if area.has_area() else Rect2(1, 1, s - 2, s - 2)
		for t in tries:
			var k := rng.randi_range(0, 3)
			var x := _q(where.position.x, where.end.x)
			var y := _q(where.position.y, where.end.y)
			var placed := _moved(local, x, y, k)
			if not _free_pieces(placed, cat, margin):
				continue
			if _seals(_flat(_image_sets(placed))):
				continue
			_add(placed, cat)
			return placed
		return []

	# ── Modules (local coordinates, centred) ──

	## A building of n storeys: hollow, a floor every storey, a roof (or broken tops for a
	## ruin), a ladder inside joining every floor; inside it is cover.
	func _building(n: int, w: float, d: float, look: String, roof: bool, stairs: bool) -> Array:
		var top := TurfTableGen.STOREY * n
		var floors: Array = []
		for i in range(1, n):
			floors.append(TurfTableGen.STOREY * i)
		var tr: Array = (["elevated"] if roof else []) + ["blocks_sight", "cover"]
		var out: Array = [_rect("building", look, tr, top, 0, 0, w, d, {"floors": floors})]
		var reach := top if roof else TurfTableGen.STOREY * (n - 1)
		# Inset so it is a ladder inside only (a base's reach round it stays within the walls).
		out.append(_rect("ladder", "ladder", ["ladder"], reach, -w * 0.5 + 1.5, -d * 0.5 + 1.5, 1, 1))
		# Ways in on the ground floor: the back wall, the left and the right (doors, or a
		# ruin's gaps); one that opens onto nothing is taken off when the table is done.
		out.append(_doorway_piece(look, 0, -d * 0.5, 0.0, 0.0, 2.0))
		out.append(_doorway_piece(look, -w * 0.5, 0, 90.0, 0.0, 2.0))
		out.append(_doorway_piece(look, w * 0.5, 0, 90.0, 0.0, 2.0))
		if stairs and n >= 2:
			# Outside stairs up the front to the first floor, against the wall, and a door at
			# their top.
			var sl := minf(4.0, w - 1.0)
			out.append(_rect("stairs", "stairs", [], TurfTableGen.STOREY, w * 0.5 - sl * 0.5, d * 0.5 + 0.75, sl, 1.5, {"slope": [0, TurfTableGen.STOREY]}))
			out.append(_doorway_piece(look, w * 0.5 - 1.0, d * 0.5, 0.0, TurfTableGen.STOREY, 2.0))
		return out

	## Takes off every ground-floor doorway with no ground in front of it: past the table's
	## edge or into something that blocks feet (the same for every image, so the table stays
	## its own image).
	func _prune_doors() -> void:
		var keep: Array = []
		for p in pieces:
			if not TurfTableGen._doorway(p) or float(p.get("base", 0.0)) >= 0.5 or _door_leads(p):
				keep.append(p)
		pieces = keep

	func _door_leads(dp: Dictionary) -> bool:
		var at := Vector2(float(dp.at[0]), float(dp.at[1]))
		var along := Vector2.RIGHT.rotated(deg_to_rad(float(dp.get("rotation", 0.0))))
		var n := Vector2(-along.y, along.x)
		# Outward: away from the building whose wall it is in.
		var home := at
		var best := INF
		for p in pieces:
			if p.has("floors"):
				var d := TTTerrain.distance_to_poly(at, TTTerrain.shape_polygon(p))
				if d < best:
					best = d
					home = TTTerrain._box(TTTerrain.shape_polygon(p)).get_center()
		if n.dot(at - home) < 0.0:
			n = -n
		var w := float(dp.size[0])
		for f in [-0.3, 0.0, 0.3]:
			var q: Vector2 = at + along * w * float(f) + n * 1.1
			if q.x < 0.6 or q.y < 0.6 or q.x > s - 0.6 or q.y > s - 0.6:
				continue
			var free := true
			for p in pieces:
				if _blocks_walk(p) and not p.has("floors") and TTTerrain.distance_to_poly(q, TTTerrain.shape_polygon(p)) < 0.5:
					free = false
					break
			if free:
				return true
		return false

	## A door (an opening in a ruin) in a wall at (x, y), on the storey at z, w wide; rot 0
	## in a wall along x, 90 along y.
	static func _doorway_piece(look: String, x: float, y: float, rot: float, z: float, w: float) -> Dictionary:
		var ruin := look == "ruin"
		var tr: Array = ["opening"] if ruin else ["door"]
		return _rect("opening" if ruin else "door", "opening" if ruin else "door", tr, z + TurfTableGen.STOREY - 0.25, x, y, w, 0.25,
			{"rotation": rot, "base": z})

	## A solid block (a shed, a container): no face is climbed, so with no ladder it is cover
	## only.
	func _block(w: float, d: float, h: float, look: String) -> Array:
		return [_rect("block", look, ["elevated", "blocks_sight"], h, 0, 0, w, d, COVER_ONLY)]

	## A block lived in (a shed in the streets) with a ladder up one long face, its top a
	## place to fight from.
	func _block_with_ladder(w: float, d: float, h: float, look: String) -> Array:
		var out := _block(w, d, h, look)
		(out[0] as Dictionary).erase("cover_only")
		out.append(_rect("ladder", "ladder", ["ladder"], h, _q(-w * 0.5 + 0.75, w * 0.5 - 0.75), d * 0.5 + 0.3, 1, 0.6))
		return out

	## Two containers, the upper one on half of the lower; at work, so no ladder: cover only.
	func _stack() -> Array:
		return [_rect("container", "container", ["elevated", "blocks_sight"], 2.5, 0, 0, 5, 2.5, COVER_ONLY),
			_rect("container", "container", ["elevated", "blocks_sight"], 5.0, 1.25, 0, 2.5, 2.5, {"base": 2.5, "cover_only": true})]

	## A deck on legs h up, with a ladder at one end (and stairs at the other when low).
	func _deck(w: float, d: float, h: float, look: String, stairs: bool) -> Array:
		var out: Array = [_rect(look, look, ["elevated"], h, 0, 0, w, d, {"base": h - 0.25})]
		out.append(_rect("ladder", "ladder", ["ladder"], h, -w * 0.5 + 0.75, d * 0.5 + 0.3, 1, 0.6))
		if stairs and h <= TurfTableGen.STOREY + 0.01:
			out.append(_rect("stairs", "stairs", [], h, w * 0.5 + 2.0, 0, 4, minf(d, 1.5), {"slope": [h, 0]}))
		return out

	## A tower with a deck at 6" off one side (and a ladder to the deck's far end).
	func _tower_with_deck(n: int, w: float, look: String) -> Array:
		var out := _building(n, w, w, look, true, false)
		var dl := _q(3.0, 5.0)
		out.append(_rect("gantry", "gantry", ["elevated"], 6.0, w * 0.5 + dl * 0.5, 0, dl, 1.5, {"base": 5.75}))
		out.append(_rect("ladder", "ladder", ["ladder"], 6.0, w * 0.5 + dl - 0.5, 1.05, 1, 0.6))
		out.append(_doorway_piece(look, w * 0.5, 0, 90.0, 6.0, 1.5))
		return out

	## A small structure with a way up, for a low table where the first did not fit: a short
	## deck with a ladder, a shed with a ladder, a small house.
	func _small_way_up() -> Array:
		match c.kind:
			"yard":
				return _deck(4.0, 2.0, 3.0, "watch_post", false)
			"works":
				return _deck(4.0, 1.5, 3.0, "gantry", false)
			"streets":
				return _block_with_ladder(3.5, 3.0, 3.0, "building")
		return _building(2, 4.5, 4.0, "ruin", false, false)

	func _wall(len: float, tall: bool, look: String) -> Array:
		if tall:
			return [_rect("wall", look, ["impassable", "blocks_sight"], 3.5, 0, 0, len, 0.6)]
		return [_rect("barricade", "barricade", ["impassable", "blocks_sight"], 0.8, 0, 0, len, 0.5)]

	# ── The steps ──

	func _structures() -> void:
		var tall: bool = c.height == "tall"
		var low: bool = c.height == "low"
		var n_struct := {"sparse": 2, "normal": 3, "dense": 4}[c.crowd] as int
		if sym == "rot4" or c.zones == "raid":
			n_struct = maxi(1, n_struct - 1)
		if s >= 48:
			n_struct += 2
		elif s <= 30:
			n_struct = maxi(1, n_struct - 1)
		var made_tall := 0
		for i in n_struct:
			var local: Array = []
			var cat := "raised"
			var want_tall: bool = tall and (i == 0 or _chance(45))
			match c.kind:
				"yard":
					if want_tall:
						local = _tower_with_deck(rng.randi_range(3, 5), 4.0, "storey_tower")
					elif c.height == "flat":
						local = [_rect("wreck", "wreck", ["impassable", "blocks_sight"], 1.6, 0, 0, 4.5, 2.0)]
						cat = "blocker"
					elif i > 0 and _chance(50):
						# Containers at work: no ladder, cover only. The first is a watch post,
						# so the table has a place up to fight for.
						local = _stack()
					else:
						local = _deck(_q(4.0, 6.0), 2.0, _pick([3.0, 4.0] if low else [3.0]), "watch_post", false)
				"streets":
					if want_tall:
						local = _building(rng.randi_range(3, 5), _q(5.0, 7.0), _q(4.5, 6.0), "building", true, _chance(60))
					elif c.height == "flat":
						local = [_rect("house", "building", ["impassable", "blocks_sight"], _q(3.0, 4.0), 0, 0, _q(4.0, 6.0), _q(3.5, 5.0))]
						cat = "blocker"
					elif i == 0 or _chance(55):
						local = _building(2, _q(4.5, 6.5), _q(4.0, 5.5), "building", true, _chance(60))
					elif _chance(40):
						local = _block_with_ladder(_q(3.5, 5.0), _q(3.0, 4.0), 3.0, "building")
					else:
						local = _block(_q(3.5, 5.0), _q(3.0, 4.0), 3.0, "building")
				"works":
					if want_tall:
						local = _tower_with_deck(rng.randi_range(3, 5), _q(4.5, 6.0), "storey_tower")
					elif c.height == "flat":
						local = [_rect("pipes", "pipes", ["impassable", "blocks_sight"], 1.2, 0, 0, _q(5.0, 8.0), 1.0)]
						cat = "blocker"
					elif i == 0 or _chance(50):
						local = _deck(_q(5.0, 8.0), 1.5, 3.0, "gantry", true)
					else:
						local = _block(5.0, 2.5, 3.0, "container")
				"ruins":
					if want_tall:
						local = _building(rng.randi_range(3, 5), _q(5.0, 6.5), _q(4.5, 6.0), "ruin", false, false)
					elif c.height == "flat":
						local = [_rect("shell", "ruin", ["blocks_sight", "cover"], 3.0, 0, 0, _q(4.0, 6.0), _q(4.0, 5.5))]
						cat = "blocker"
					else:
						local = _building(2, _q(4.5, 6.0), _q(4.0, 5.5), "ruin", false, false)
			# A raid's structures go in the band between the attacker's edge and the defender's half.
			var area := Rect2()
			if c.zones == "raid":
				area = Rect2(1, s * 0.5 + 1.0, s - 2, s * 0.5 - TurfDeploy.EDGE_DEPTH - 2.0)
			var placed := _try(local, cat, 2.0, 120 if i == 0 else 60, area)
			if placed.is_empty() and i == 0 and low:
				# A low table's one sure way up: something smaller if the first does not fit.
				placed = _try(_small_way_up(), "raised", 2.0, 120, area)
			if placed.is_empty():
				continue
			if want_tall:
				made_tall += 1
			var main: Dictionary = placed[0]
			if main.has("floors"):
				var lv: Array = (main.floors as Array).duplicate()
				if (main.traits as Array).has("elevated"):
					lv.append(float(main.height))
				halls.append({"piece": main, "levels": lv})
		if tall and made_tall == 0:
			why = "no room for a tall structure"

	## Bridges between buildings whose walls face each other 2" to 6" apart, at a floor both
	## have (3" up or more), across the middle of the shared stretch.
	func _bridges() -> void:
		if halls.size() < 1:
			return
		var all: Array = []
		for p in pieces:
			if p.has("floors") and str(p.kind) == "building":
				var lv: Array = (p.floors as Array).duplicate()
				if (p.traits as Array).has("elevated"):
					lv.append(float(p.height))
				all.append({"piece": p, "levels": lv, "box": TTTerrain._box(TTTerrain.shape_polygon(p))})
		for h in halls:
			var ha: Rect2 = TTTerrain._box(TTTerrain.shape_polygon(h.piece))
			for o in all:
				var hb: Rect2 = o.box
				if hb.is_equal_approx(ha):
					continue
				var shared: Array = []
				for l in h.levels:
					if float(l) >= TurfTableGen.STOREY - 0.01 and (o.levels as Array).has(l):
						shared.append(l)
				if shared.is_empty() or not _chance(70):
					continue
				var lvl: float = _pick(shared)
				var br := Rect2()
				# Side by side in x, overlapping in y; or one above the other in y.
				var ylo := maxf(ha.position.y, hb.position.y)
				var yhi := minf(ha.end.y, hb.end.y)
				var xlo := maxf(ha.position.x, hb.position.x)
				var xhi := minf(ha.end.x, hb.end.x)
				if yhi - ylo >= 2.0:
					var gx0 := minf(ha.end.x, hb.end.x)
					var gx1 := maxf(ha.position.x, hb.position.x)
					if gx1 - gx0 >= 2.0 and gx1 - gx0 <= 6.0:
						var my := snappedf((ylo + yhi) * 0.5, 0.25)
						br = Rect2(gx0, my - 0.75, gx1 - gx0, 1.5)
				elif xhi - xlo >= 2.0:
					var gy0 := minf(ha.end.y, hb.end.y)
					var gy1 := maxf(ha.position.y, hb.position.y)
					if gy1 - gy0 >= 2.0 and gy1 - gy0 <= 6.0:
						var mx := snappedf((xlo + xhi) * 0.5, 0.25)
						br = Rect2(mx - 0.75, gy0, 1.5, gy1 - gy0)
				if not br.has_area():
					continue
				if not _bridge_free(br, [ha, hb]):
					continue
				var bp := _rect("bridge", "bridge", ["elevated"], lvl, br.get_center().x, br.get_center().y, br.size.x, br.size.y, {"base": lvl - 0.25})
				# A door at each end where it meets a storey (none onto a roof).
				var ends: Array = [bp]
				for e in [[h.piece, ha], [o.piece, hb]]:
					var bpc: Dictionary = e[0]
					if lvl >= float(bpc.height) - 0.01:
						continue
					var bx: Rect2 = e[1]
					var look := str(bpc.look)
					if br.size.y < br.size.x:
						var wx := bx.end.x if absf(bx.end.x - br.position.x) < absf(bx.position.x - br.end.x) else bx.position.x
						ends.append(_doorway_piece(look, wx, br.get_center().y, 90.0, lvl, 1.5))
					else:
						var wy := bx.end.y if absf(bx.end.y - br.position.y) < absf(bx.position.y - br.end.y) else bx.position.y
						ends.append(_doorway_piece(look, br.get_center().x, wy, 0.0, lvl, 1.5))
				_add(ends, "bridge")

	func _bridge_free(br: Rect2, ends: Array) -> bool:
		var ims := _foot_images(br)
		for i in ims.size():
			for j in range(i + 1, ims.size()):
				if (ims[i] as Rect2).grow(0.25).intersects(ims[j]):
					return false
		for fr in ims:
			for p in pieces:
				var box := TTTerrain._box(TTTerrain.shape_polygon(p))
				if box.grow(-0.01).intersects(fr.grow(-0.01)):
					return false
			for tk in taken:
				if tk.cat == "bridge" and (tk.rect as Rect2).intersects(fr):
					return false
			for k in keep_small:
				if (k as Rect2).intersects(fr):
					return false
			for k in keep_big:
				if (k as Rect2).intersects(fr):
					return false
		return true

	## Screens until no zone sees another; false if a gap can't be closed.
	func _screens() -> bool:
		screening = true
		var ok := _screens_all()
		screening = false
		return ok

	func _screens_all() -> bool:
		for guard in 40:
			var lay := {"size": [s, s], "pieces": pieces}
			var gap := TurfTableGen.sight_gap(lay, zones)
			if gap.is_empty():
				return true
			if not _screens_once(gap):
				why = "a line of sight between zones could not be screened"
				return false
		why = "too many screens"
		return false

	## One screen across the line of sight a gap gives; false if none fits.
	func _screens_once(gap: Array) -> bool:
		var zl := zones
		if true:
			var a: Vector2 = gap[0]
			var toward: Vector2 = gap[1]
			# Where the line from the eye meets the far zone.
			var zb: Dictionary = zl[int(gap[3])]
			var far := a + (toward - a).normalized() * 200.0
			var end := far
			for r: Rect2 in zb.rects:
				var g := r.grow(0.5)
				var poly := PackedVector2Array([g.position, Vector2(g.end.x, g.position.y), g.end, Vector2(g.position.x, g.end.y)])
				var dd := TurfTableGen._ray_dist(a, (toward - a).normalized(), poly)
				if dd < a.distance_to(end):
					end = a + (toward - a).normalized() * dd
			var placed := false
			var dir := (end - a).normalized()
			var across := absf(dir.x) > absf(dir.y)
			var start := rng.randi_range(0, 17)
			# A raid's screens are all ones to walk through (a wall across the table would leave
			# no way to the defender); elsewhere solid ones first, then those.
			var first_step := 3 if c.zones == "raid" else 0
			for t in range((first_step) * 18, 108):
				# Every point along the line (from a drawn one on), the full screen first,
				# then smaller ones where the way is narrow.
				var f := 0.05 + 0.9 * float((start + t) % 18) / 17.0
				var p := a.lerp(end, f)
				var local := _screen_piece(t / 18)
				# Across the line first; then along it turned a quarter (still crossing it).
				var k := (1 if across else 0) if t % 2 == 0 else (0 if across else 1)
				var x := snappedf(p.x, 0.25)
				var y := snappedf(p.y, 0.25)
				var fr := _foot_moved(_foot(local), x, y, k)
				# Slid along to stay on the table, still across the line.
				var dx := maxf(0.0, -fr.position.x) - maxf(0.0, fr.end.x - s)
				var dy := maxf(0.0, -fr.position.y) - maxf(0.0, fr.end.y - s)
				x += dx
				y += dy
				fr.position += Vector2(dx, dy)
				if not fr.grow(-0.2).has_point(p):
					continue
				# Only a screen outside every zone counts (the check leaves out what touches one).
				var in_zone := false
				for z in zones:
					for r: Rect2 in z.rects:
						if r.intersects(fr):
							in_zone = true
				if in_zone:
					continue
				var cat := "raised" if (local[0].traits as Array).has("elevated") else "blocker"
				var placed_s := _moved(local, x, y, k)
				if _free_pieces(placed_s, cat, 0.0) and not _seals(_flat(_image_sets(placed_s))):
					_add(placed_s, cat)
					placed = true
					break
			return placed
		return false

	func _screen_piece(size_step: int = 0) -> Array:
		var flat: bool = c.height == "flat"
		if size_step >= 3:
			# Stops sight, not feet: tarpaulins and tents, or a thicket in a ruin; cover inside.
			var look := "hedge" if c.kind == "ruins" else "tents"
			var wl: float = [_q(3.0, 4.5), 2.25, 1.5][mini(size_step - 3, 2)]
			return [_rect("screen", look, ["blocks_sight", "cover"], 2.0, 0, 0, wl, 1.5 if size_step < 5 else 1.0)]
		if size_step >= 1:
			# Narrow ways: a short wall, or a stack of crates where something to stand on will do.
			var len := 2.5 if size_step == 1 else 1.5
			match c.kind:
				"yard", "streets":
					if not flat or len < 2.0:
						return [_rect("crates", "crates", ["elevated", "blocks_sight"], 1.2, 0, 0, len, 1.25, COVER_ONLY)]
					return [_rect("wall", "barricade", ["impassable", "blocks_sight"], 1.2, 0, 0, len, 0.5)]
				"works":
					return [_rect("pipes", "pipes", ["impassable", "blocks_sight"], 1.2, 0, 0, len, 1.0)]
			return [_rect("wall", "ruin_wall", ["impassable", "blocks_sight"], 3.5, 0, 0, len, 0.6)]
		match c.kind:
			"yard":
				if flat:
					return [_rect("wreck", "wreck", ["impassable", "blocks_sight"], 1.6, 0, 0, _q(3.5, 4.5), 2.0)]
				return [_rect("container", "container", ["elevated", "blocks_sight"], 2.5, 0, 0, 5, 2.5, COVER_ONLY)]
			"streets":
				if flat:
					return [_rect("house", "building", ["impassable", "blocks_sight"], 3.0, 0, 0, _q(3.5, 5.0), 3.0)]
				return [_rect("block", "building", ["elevated", "blocks_sight"], 3.0, 0, 0, _q(3.5, 5.0), 3.0, COVER_ONLY)]
			"works":
				return [_rect("pipes", "pipes", ["impassable", "blocks_sight"], 1.2, 0, 0, _q(4.0, 6.0), 1.0)]
		return [_rect("wall", "ruin_wall", ["impassable", "blocks_sight"], 3.5, 0, 0, _q(3.0, 5.0), 0.6)]

	## One piece of small cover of the kind.
	func _place_small(area: Rect2 = Rect2(), ground_only: bool = false) -> void:
		var local: Array = []
		var cat := "cover"
		var roll := rng.randi_range(0, 99)
		if ground_only:
			# Nothing to stand on: walls, ruins, rubble, by the kind.
			match c.kind:
				"ruins":
					local = _wall(_q(2.5, 5.0), true, "ruin_wall") if roll < 50 else [_circle("rubble", "rubble", ["cover"], 0.5, 0, 0, _q(1.0, 2.0))]
				"works":
					local = [_rect("pipes", "pipes", ["impassable", "blocks_sight"], 1.2, 0, 0, _q(3.0, 6.0), 1.0)] if roll < 50 else _wall(_q(2.5, 4.0), false, "barricade")
				"streets":
					local = [_rect("house", "building", ["impassable", "blocks_sight"], 3.0, 0, 0, _q(3.0, 4.0), _q(2.5, 3.5))] if roll < 45 else _wall(_q(2.5, 4.5), false, "barricade")
				_:
					local = [_rect("wreck", "wreck", ["impassable", "blocks_sight"], 1.6, 0, 0, _q(3.5, 4.5), 2.0)] if roll < 45 else _wall(_q(2.5, 4.0), false, "barricade")
			if roll >= 85:
				local = [_circle("rubble", "rubble", ["cover"], 0.5, 0, 0, _q(1.0, 1.75))]
			_try(local, "blocker", 1.25, 6, area)
			return
		match c.kind:
			"yard":
				if roll < 40:
					local = [_rect("crates", "crates", ["elevated", "blocks_sight"], 1.2, 0, 0, _q(1.5, 2.5), _q(1.5, 2.0), COVER_ONLY)]
					cat = "raised"
				elif roll < 60 and c.height != "flat":
					local = [_rect("container", "container", ["elevated", "blocks_sight"], 2.5, 0, 0, 5, 2.5, COVER_ONLY)]
					cat = "raised"
				elif roll < 80:
					local = _wall(_q(2.5, 4.0), false, "barricade")
				else:
					local = [_circle("rubble", "rubble", ["cover"], 0.5, 0, 0, _q(1.0, 1.75))]
			"streets":
				if roll < 35:
					local = [_rect("stall", "crates", ["elevated", "blocks_sight"], 1.1, 0, 0, _q(2.0, 3.0), 1.25, COVER_ONLY)]
					cat = "raised"
				elif roll < 60:
					local = _wall(_q(2.5, 4.5), false, "barricade")
				elif roll < 80:
					local = [_rect("house", "building", ["impassable", "blocks_sight"], 3.0, 0, 0, _q(3.0, 4.0), _q(2.5, 3.5))]
					cat = "blocker"
				else:
					local = [_circle("rubble", "rubble", ["cover"], 0.5, 0, 0, _q(1.0, 1.5))]
			"works":
				if roll < 35:
					local = [_rect("pipes", "pipes", ["impassable", "blocks_sight"], 1.2, 0, 0, _q(3.0, 6.0), 1.0)]
					cat = "blocker"
				elif roll < 60:
					local = [_rect("crates", "crates", ["elevated", "blocks_sight"], 1.2, 0, 0, _q(1.5, 2.0), _q(1.5, 2.0), COVER_ONLY)]
					cat = "raised"
				elif roll < 80:
					local = _wall(_q(2.5, 4.0), false, "barricade")
				else:
					local = [_circle("slag", "rubble", ["cover"], 0.5, 0, 0, _q(1.0, 1.5))]
			"ruins":
				if roll < 35:
					local = _wall(_q(2.5, 5.0), true, "ruin_wall")
					cat = "blocker"
				elif roll < 55:
					local = [_rect("shell", "ruin", ["blocks_sight", "cover"], 2.5, 0, 0, _q(3.0, 4.5), _q(3.0, 4.0))]
					cat = "blocker"
				elif roll < 80:
					local = [_circle("rubble", "rubble", ["cover"], 0.5, 0, 0, _q(1.0, 2.0))]
				else:
					local = [_circle("crater", "crater", ["cover"], 0.3, 0, 0, _q(1.25, 2.0))]
		_try(local, cat, 1.25, 6)

	func _hazards() -> void:
		var n := {"sparse": 0, "normal": 1, "dense": 1}[c.crowd] as int
		var look := {"yard": "hazard", "streets": "hazard", "works": "wires", "ruins": "hazard"}[c.kind] as String
		for i in n:
			_try([_circle("hazard", look, ["hazard"], 0.1, 0, 0, _q(1.0, 1.5))], "hazard", 1.5, 10)
