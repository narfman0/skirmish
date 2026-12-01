## The owner's look: model files of the owner's own, listed in assets/owner/look.json,
## registered as overrides of the open look's stand-ins. The files are licensed to the owner,
## not to the public: they live in the git-ignored assets/owner/ and are never committed.
## Without them nothing is registered and the open look is used, with no error.
##
## What it replaces (assets/owner/look.json lists the files): fighters by kind (hero, big,
## tough, shooter, brawler), each with a weapon in hand from its own weapons' numbers and the
## animation packs' clips retargeted onto it; and the terrain pieces that are things rather
## than levels (containers, crates, barricades, walls, wrecks, pipes, tanks, tents, fences,
## trees, scrub, rubble, rocks). Pieces with floors, decks, ramps and ladders keep the open
## look's models, whose levels match the layout exactly.
class_name OwnerLook
extends RefCounted

const ROOT := "res://assets/owner/"
## Height of a fetched figure, inches, by kind (a 28 mm figure is about 1.15").
const HEIGHT := {"hero": 1.25, "big": 1.5, "tough": 1.3, "shooter": 1.15, "brawler": 1.15}

static var manifest: Dictionary = {}

## True when the fetched files are there.
static func available() -> bool:
	return FileAccess.file_exists(ROOT + "look.json")

## Registers the fetched models in `into` (Looks.overrides) as builders; keys already there
## are kept. Returns whether the owner's look is in use.
static func register(into: Dictionary) -> bool:
	if not available():
		return false
	var m: Variant = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "look.json"))
	if not (m is Dictionary):
		return false
	manifest = m
	for key in manifest.get("characters", {}):
		if not into.has("figure:" + key):
			into["figure:" + key] = _figure.bind(key)
	for look in manifest.get("terrain", {}):
		if not into.has("terrain:" + look):
			into["terrain:" + look] = _terrain.bind(look)
	return true

static func _load(server_path: String) -> PackedScene:
	return load(ROOT + server_path) as PackedScene

## A fetched fighter, its feet at the origin facing +Z, at its kind's height, with its weapon
## and its animations (OwnerFigure).
static func _figure(unit: Dictionary, model: Dictionary, _side: int, index: int, key: String) -> Node3D:
	var list: Array = manifest.characters[key]
	var path: String = list[absi(hash([str(unit.get("name", "")), index])) % list.size()]
	var ps := _load(path)
	if ps == null:
		return null
	var fig := OwnerFigure.new()
	fig.name = "Fetched"
	fig.setup(ps.instantiate(), float(HEIGHT.get(key, 1.15)) * TableView.INCH, _weapon_for(unit, model))
	return fig

static func _weapon_for(unit: Dictionary, model: Dictionary) -> Array:
	var g := int(FigureKit.gear_of(unit, model)[0])
	var name: String = ["rifle", "long_rifle", "heavy_gun", "launcher", "pistol", "blade", "heavy_blade", "fists"][g]
	var w: Array = manifest.get("weapons", {}).get(name, [])
	if w.is_empty():
		return []
	var ps := _load(str(w[0]))
	return [ps, str(w[1]), name] if ps != null else []

# ── Terrain ──────────────────────────────────────────────────────────────────

## A fetched model fitted to a piece: "box" stretches one model to the footprint and height,
## "row" lines copies up along the piece's length, "scatter" stands copies about its area.
static func _terrain(p: TableMap.Piece, look: String) -> Node3D:
	var spec: Dictionary = manifest.terrain[look]
	var paths: Array = spec.paths
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([p.at, p.look])
	var I := TableView.INCH
	var w := (p.radius * 2.0 if p.shape == "circle" else p.size.x) * I
	var d := (p.radius * 2.0 if p.shape == "circle" else p.size.y) * I
	var h := p.height * I
	var root := Node3D.new()
	root.name = "Fetched_" + look
	match str(spec.fit):
		"box":
			var n := _fit(_load(paths[rng.randi() % paths.size()]), Vector3(w, h, d))
			if n != null:
				root.add_child(n)
		"row":
			var long_x := w >= d
			var length := maxf(w, d)
			var thick := minf(w, d)
			var probe := _load(paths[0])
			var nat := _aabb_of(probe)
			if nat.size == Vector3.ZERO:
				return root
			var nat_len := maxf(nat.size.x, nat.size.z)
			var k := h / maxf(nat.size.y, 0.001)
			var count := maxi(1, int(round(length / maxf(nat_len * k, 0.001))))
			for i in count:
				var seg := _fit(_load(paths[rng.randi() % paths.size()]), Vector3(length / count, h, thick))
				if seg == null:
					continue
				var holder := Node3D.new()
				holder.add_child(seg)
				var off := -length * 0.5 + (i + 0.5) * length / count
				holder.position = Vector3(off, 0, 0) if long_x else Vector3(0, 0, off)
				holder.rotation.y = 0.0 if long_x else PI * 0.5
				root.add_child(holder)
			# _fit lays the length along x; turn rows that run along z.
		"scatter":
			var count := int(spec.get("count", 4))
			var r := minf(w, d) * 0.5
			for i in count:
				var ps := _load(paths[rng.randi() % paths.size()])
				var nat := _aabb_of(ps)
				if nat.size == Vector3.ZERO:
					continue
				var hh := h * rng.randf_range(0.75, 1.1) if h > 0.3 * I else rng.randf_range(0.5, 1.0) * I
				var s := hh / maxf(nat.size.y, 0.001)
				s = minf(s, r * 1.2 / maxf(maxf(nat.size.x, nat.size.z), 0.001))
				var n: Node3D = ps.instantiate()
				var holder := Node3D.new()
				holder.add_child(n)
				n.scale = Vector3.ONE * s
				n.position = -Vector3(nat.get_center().x, nat.position.y, nat.get_center().z) * s
				var ang := TAU * i / count + rng.randf_range(-0.4, 0.4)
				var rr := r * (rng.randf_range(0.15, 0.6) if count > 1 else 0.0)
				holder.position = Vector3(cos(ang) * rr, 0, sin(ang) * rr)
				holder.rotation.y = rng.randf() * TAU
				root.add_child(holder)
	return root

## One model stretched to a box (x the long way), its feet on the table, centred.
static func _fit(ps: PackedScene, size: Vector3) -> Node3D:
	if ps == null:
		return null
	var n: Node3D = ps.instantiate()
	var box := _aabb(n, Transform3D.IDENTITY)
	if box.size.x < 0.001 or box.size.y < 0.001 or box.size.z < 0.001:
		return n
	var holder := Node3D.new()
	holder.add_child(n)
	# Lay the model's long horizontal side along x.
	var turned := box.size.z > box.size.x
	var nat := Vector3(box.size.z, box.size.y, box.size.x) if turned else box.size
	var s := Vector3(size.x / nat.x, size.y / nat.y, size.z / nat.z)
	n.rotation.y = PI * 0.5 if turned else 0.0
	var c := box.get_center()
	var basis := Basis(Vector3.UP, n.rotation.y)
	n.position = -(basis * Vector3(c.x, box.position.y, c.z))
	holder.scale = s
	var out := Node3D.new()
	out.add_child(holder)
	return out

static var _aabbs: Dictionary = {}

static func _aabb_of(ps: PackedScene) -> AABB:
	if ps == null:
		return AABB()
	if _aabbs.has(ps.resource_path):
		return _aabbs[ps.resource_path]
	var n := ps.instantiate()
	var b := _aabb(n, Transform3D.IDENTITY)
	n.free()
	_aabbs[ps.resource_path] = b
	return b

## The bounds of the visible meshes under a node, in its own space. A skinned mesh is
## measured as it is drawn: its vertices are already in the scene's space (the cooked rigs
## hang under a rotated, 0.01-scaled node that their skins undo).
static func _aabb(n: Node, xf: Transform3D) -> AABB:
	var out := AABB()
	var first := true
	if n is Node3D:
		xf = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).visible and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		out = mi.get_aabb() if mi.skin != null else xf * mi.get_aabb()
		first = false
	for c in n.get_children():
		var cb := _aabb(c, xf if not (n is Node3D) else xf)
		if cb.size == Vector3.ZERO:
			continue
		out = cb if first else out.merge(cb)
		first = false
	return out
