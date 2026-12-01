## The table as the screen draws it: the ruleset pack's layout (docs/layouts.md, the one
## description of where things are) parsed once by TTTerrain, with
## what the screen needs on top: each piece's look. Nothing here decides where a piece is
## or what it does; the rules and the table space read the same TTTerrain.
##
## Lengths are table inches; a point is (x, y) seen from above, with side 0 deploying along
## y = 0 and side 1 along y = size.y.
class_name TableMap
extends RefCounted

## One piece as the screen sees it (a view of a TTTerrain piece).
class Piece:
	var index := 0
	var id := ""
	var kind := ""
	## Which stand-in Looks builds ("container", "tower", "deck", ...).
	var look := ""
	var traits: Array = []
	## "box", "circle" or "polygon".
	var shape := "box"
	var at := Vector2.ZERO
	var size := Vector2.ONE
	var radius := 1.0
	var rot := 0.0  # radians
	var height := 1.0
	var base := 0.0
	var floors: Array = []
	var slope: Array = []
	var poly := PackedVector2Array()
	## A walled piece's doorways (doors and openings), in the piece's own frame (x along its
	## width, y across it, inches from its centre): [{"id", "a", "b", "lo", "hi", "door"}].
	var holes: Array = []
	## A door or an opening: which way across it (+1 or -1 in its own frame) the inside of its
	## building is, and the door's id ("" for any other piece).
	var inside := 1.0
	var door_id := ""

	func has_trait(t: String) -> bool:
		return traits.has(t)

	## Stands up off the table (drawn as a thing), rather than an area laid on it.
	var solid: bool:
		get: return traits.has("impassable") or traits.has("blocks_sight") or traits.has("elevated") \
			or not slope.is_empty() or not floors.is_empty() or traits.has("ladder")

	## A surface a model can stand on above the table (a roof, a deck, a floor, a ramp).
	var raised: bool:
		get: return (traits.has("elevated") and not traits.has("impassable")) or not floors.is_empty() or not slope.is_empty()

	func distance_to(p: Vector2) -> float:
		return TTTerrain.distance_to_poly(p, poly)

	func contains(p: Vector2) -> bool:
		return distance_to(p) <= 0.0

	func bounds() -> Rect2:
		return TTTerrain._box(poly)

var name := ""
var size := Vector2(48, 48)
## How deep the deployment zones painted on the mat at both ends are (the layout's
## "deploy_depth"; 0 paints none: a ruleset may draw its zones while units are placed).
var deploy_depth := 0.0
var pieces: Array[Piece] = []
## The layout this was made from, and its parsed terrain.
var layout: Dictionary = {}
var terrain: TTTerrain
var source := ""

static func from_layout(l: Dictionary) -> TableMap:
	var m := TableMap.new()
	m.layout = l
	m.name = str(l.get("name", "Table"))
	m.deploy_depth = float(l.get("deploy_depth", 0.0))
	m.terrain = TTTerrain.of(_complete(l))
	m.size = m.terrain.size
	for pc in m.terrain.pieces:
		var p := Piece.new()
		p.index = pc.index
		p.id = pc.id
		p.kind = pc.kind
		p.look = Looks.look_for(pc)
		p.traits = pc.traits
		p.shape = "box" if pc.shape == "rect" else pc.shape
		p.at = pc.get("at", TTTerrain._box(pc.poly).get_center())
		p.size = pc.get("size", TTTerrain._box(pc.poly).size)
		p.radius = pc.radius
		p.rot = pc.rotation
		p.height = pc.height
		p.base = pc.base
		p.floors = pc.floors
		p.slope = pc.slope
		p.poly = pc.poly
		m.pieces.append(p)
	# Doorways, where the engine found them in their walls.
	for d in m.terrain.doors:
		var wp: Piece = m.pieces[int(d.wall)]
		wp.holes.append({"id": str(d.id), "a": (d.a - wp.at).rotated(-wp.rot), "b": (d.b - wp.at).rotated(-wp.rot),
			"lo": float(d.lo), "hi": float(d.hi), "door": not bool(d.opening)})
		var dp: Piece = m.pieces[int(d.piece)]
		dp.door_id = str(d.id)
		dp.inside = 1.0 if (wp.at - dp.at).rotated(-dp.rot).y >= 0.0 else -1.0
	return m

## A layout as TTFlatSpace.load_terrain stores it (size and pieces always there), so the
## screen and the space share one cached TTTerrain.
static func _complete(l: Dictionary) -> Dictionary:
	var out := l.duplicate()
	if not out.has("size"):
		out["size"] = [48, 48]
	if not out.has("pieces"):
		out["pieces"] = []
	return out

## A layout a ruleset pack ships, by name (the first pack that has it; one pack if given),
## or null.
static func load_named(layout_name: String, pack_id: String = "") -> TableMap:
	for p in TTPacks.all():
		if pack_id != "" and (p as TTPack).id() != pack_id:
			continue
		if (p as TTPack).layouts().has(layout_name):
			var m := from_layout((p as TTPack).layout(layout_name))
			m.source = layout_name
			return m
	return null

## An empty table of this size, for tests.
static func open(w: float = 48.0, h: float = 48.0) -> TableMap:
	return from_layout({"name": "Open table", "size": [w, h], "pieces": []})

func blockers() -> Array[Piece]:
	var out: Array[Piece] = []
	for p in pieces:
		if p.solid:
			out.append(p)
	return out

## Every layout that can be played, by name: one pack's, or every pack's.
static func available(pack_id: String = "") -> Array[String]:
	var out: Array[String] = []
	for p in TTPacks.all():
		if pack_id != "" and (p as TTPack).id() != pack_id:
			continue
		for n in (p as TTPack).layouts():
			if not out.has(str(n)):
				out.append(str(n))
	return out

## The layout's own display name.
static func title_of(layout_name: String) -> String:
	var m := load_named(layout_name)
	return m.name if m != null else layout_name
