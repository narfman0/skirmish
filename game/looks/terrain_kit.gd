## The open look's terrain, built in code from boxes, cylinders and wedges dressed in the
## textured terrain materials (Looks.surf): a model per layout piece, centred on the piece,
## its footprint and heights exactly the layout's (sight and paths use the data, so the
## model must not mislead). Trim, props and lamps stay inside the footprint or are flat.
## Deterministic: the same piece always looks the same.
class_name TerrainKit
extends RefCounted

const I := TableView.INCH

const STONE := Color(0.95, 0.93, 0.9)
const RUST := Color(0.62, 0.36, 0.24)
const LEAF := Color(0.82, 0.85, 0.7)
const STEEL := Color(0.62, 0.64, 0.68)
const DARK_STEEL := Color(0.36, 0.37, 0.4)
const YELLOW := Color(1.15, 0.86, 0.22)
const GLASS := Color(0.07, 0.08, 0.1)
const CONTAINER_COLOURS := [Color(0.72, 0.32, 0.22), Color(0.3, 0.45, 0.6), Color(0.35, 0.5, 0.35), Color(0.85, 0.55, 0.2), Color(0.55, 0.55, 0.58)]

static func S(kind: String, tint: Color = Color.WHITE, emit: float = 0.0) -> ShaderMaterial:
	return Looks.surf(kind, tint, emit)

static func box(root: Node3D, size: Vector3, m: Material, at: Vector3, rot_y: float = 0.0) -> MeshInstance3D:
	var b := Looks.box(size, m, at)
	b.rotation.y = rot_y
	root.add_child(b)
	return b

static func cyl(root: Node3D, r: float, h: float, m: Material, at: Vector3, top: float = -1.0, sides: int = 16) -> MeshInstance3D:
	var c := Looks.cylinder(r, h, m, at, top, sides)
	root.add_child(c)
	return c

## A lamp on the piece (TableView._place_lamps decides which become real lights).
static func lamp(root: Node3D, at: Vector3, col: Color = Color(1.0, 0.72, 0.4), energy: float = 1.6, light_range: float = 7.0, shadow: bool = false) -> void:
	TableView._lamp_marker(root, at, col, energy, light_range * I, shadow)

## Hazard stripes along a strip (x is along), alternating yellow and black.
static func stripes(root: Node3D, length: float, width: float, at: Vector3, along_x: bool, thick: float = 0.02 * I) -> void:
	var n := maxi(2, int(length / (0.5 * I)))
	for k in n:
		var off := -length * 0.5 + (k + 0.5) * length / n
		var sz := Vector3(length / n * 0.98, thick, width) if along_x else Vector3(width, thick, length / n * 0.98)
		var p := at + (Vector3(off, 0, 0) if along_x else Vector3(0, 0, off))
		box(root, sz, S("plain", YELLOW if k % 2 == 0 else Color(0.18, 0.18, 0.18)), p)

static func build(p: TableMap.Piece) -> Node3D:
	var root := Node3D.new()
	root.name = "Terrain_" + p.look
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([p.at, p.look])
	var w := p.size.x * I
	var d := p.size.y * I
	var h := p.height * I
	match p.look:
		"ruin_wall":
			_ruin_wall(root, w, d, h, rng)
		"tower":
			_tower(root, w, d, h, rng)
		"barricade":
			_barricade(root, w, d, h, rng)
		"hedge":
			box(root, Vector3(w, h * 0.9, d), S("foliage", LEAF), Vector3(0, h * 0.45, 0))
			for i in maxi(2, int(maxf(w, d) / (0.8 * I))):
				var along := -maxf(w, d) * 0.5 + (i + 0.5) * maxf(w, d) / maxi(2, int(maxf(w, d) / (0.8 * I)))
				var at := Vector3(along, h * 0.85, 0) if w >= d else Vector3(0, h * 0.85, along)
				root.add_child(Looks.sphere(minf(w, d) * 0.55, S("foliage", LEAF * 1.08), at, h * 0.35))
		"container":
			_container(root, w, d, h, rng)
		"crates":
			_crates(root, w, d, h, rng)
		"wreck":
			_wreck(root, p, w, d, h, rng)
		"pipes":
			_pipes(root, w, d, h)
		"dome":
			_dome(root, p, h)
		"woods":
			_woods(root, p, h, rng)
		"rubble":
			_rubble(root, w, d, rng, 9)
		"field":
			var rows := int(d / (0.6 * I))
			for i in rows:
				box(root, Vector3(w * 0.92, h, 0.25 * I), S("foliage", Color(1.4, 1.2, 0.6)), Vector3(0, h * 0.5, -d * 0.5 + (i + 0.5) * d / rows))
		"crater":
			_crater(root, p, h)
		"tents":
			_tents(root, w, d, h, rng)
		"rock", "ridge", "mesa":
			_rock(root, p, w, d, h, rng)
		"hill":
			box(root, Vector3(w, h, d), S("ground", Color(1.1, 1.15, 0.95)), Vector3(0, h * 0.5, 0))
			box(root, Vector3(w * 1.06, h * 0.45, d * 1.06), S("rock", Color(0.85, 0.85, 0.75)), Vector3(0, h * 0.225, 0))
		"rooftop", "building":
			if not p.floors.is_empty():
				_storeys(root, p, w, d, h, rng)
			else:
				_building(root, w, d, h, rng)
		"ruin":
			if not p.floors.is_empty():
				_storeys(root, p, w, d, h, rng)
			else:
				_ruin(root, w, d, h, rng)
		"fence":
			_fence(root, w, d, h)
		"scrub":
			var r := p.radius * I
			for i in 9:
				var ang := rng.randf() * TAU
				var rr := r * rng.randf_range(0.1, 0.8)
				root.add_child(Looks.sphere(rng.randf_range(0.35, 0.6) * I, S("foliage", Color(1.1, 1.0, 0.7).lerp(LEAF, rng.randf())), Vector3(cos(ang) * rr, 0.2 * I, sin(ang) * rr), maxf(0.3 * I, h * 0.8)))
		"mud":
			pass
		"storey_tower":
			_storeys(root, p, w, d, h, rng)
		"gantry", "deck", "bridge", "platform", "watch_post":
			_deck(root, p, w, d, rng)
		"stairs", "rock_ramp":
			_ramp(root, p, w, d)
		"ladder":
			# From its base (a ladder may stand on a container) to its top.
			var lb := p.base * I
			_ladder(root, w, d, h - lb)
			for part in root.get_children():
				(part as Node3D).position.y += lb
		"door":
			_door(root, p, w)
		"opening":
			pass
		"wires", "geyser", "hazard":
			_hazard(root, p, w, d, rng)
		_:
			if p.shape == "circle":
				cyl(root, p.radius * I, h, S("concrete"), Vector3(0, h * 0.5, 0))
			else:
				box(root, Vector3(w, h, d), S("concrete"), Vector3(0, h * 0.5, 0))
	return root

# ── Walls and blocks ─────────────────────────────────────────────────────────

## A broken brick wall: three quarters solid, a ragged top of brick blocks, rebar sticking
## out, a concrete footing, and a little rubble at its foot.
static func _ruin_wall(root: Node3D, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var long_x := w >= d
	var length := maxf(w, d)
	var thick := minf(w, d)
	var brick := S("brick", Color(1.0, 0.95, 0.92))
	box(root, Vector3(w, h * 0.75, d), brick, Vector3(0, h * 0.375, 0))
	box(root, Vector3(w + 0.06 * I, 0.18 * I, d + 0.06 * I), S("concrete", Color(0.85, 0.83, 0.8)), Vector3(0, 0.09 * I, 0))
	var n := maxi(2, int(length / (1.2 * I)))
	var seg := length / n
	for i in n:
		var bh := h * rng.randf_range(0.05, 0.25)
		if rng.randf() < 0.25:
			continue
		var off := -length * 0.5 + seg * (i + 0.5)
		var sz := Vector3(seg * 0.96, bh, thick) if long_x else Vector3(thick, bh, seg * 0.96)
		var at := Vector3(off, h * 0.75 + bh * 0.5, 0) if long_x else Vector3(0, h * 0.75 + bh * 0.5, off)
		box(root, sz, S("brick", Color(0.85, 0.82, 0.8) if i % 2 else Color.WHITE), at)
	for i in 3:
		var off := rng.randf_range(-0.4, 0.4) * length
		var at := Vector3(off, h * 0.8, 0) if long_x else Vector3(0, h * 0.8, off)
		var bar := cyl(root, 0.025 * I, h * 0.35, S("metal", RUST), at + Vector3(0, h * 0.1, 0), -1.0, 5)
		bar.rotation = Vector3(rng.randf_range(-0.3, 0.3), 0, rng.randf_range(-0.3, 0.3))

## A solid tower: concrete with steel bands, dark windows (a few lit), a parapet roof with
## an aerial and a lamp over the door.
static func _tower(root: Node3D, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	box(root, Vector3(w, h, d), S("concrete", Color(0.9, 0.88, 0.86)), Vector3(0, h * 0.5, 0))
	for k in 3:
		var y := h * (0.3 + 0.25 * k)
		var lit := rng.randf() < 0.35
		var glass := S("plain", Color(1.3, 0.9, 0.45), 0.9) if lit else S("plain", GLASS * 1.7)
		box(root, Vector3(w * 0.3, h * 0.1, d * 1.02), glass, Vector3(0, y, 0))
		box(root, Vector3(w * 1.02, h * 0.1, d * 0.3), glass, Vector3(0, y, 0))
		box(root, Vector3(w * 1.02, 0.08 * I, d * 1.02), S("metal", DARK_STEEL), Vector3(0, y - h * 0.08, 0))
	box(root, Vector3(w * 1.08, h * 0.05, d * 1.08), S("concrete", Color(0.7, 0.68, 0.66)), Vector3(0, h, 0))
	cyl(root, 0.03 * I, 1.6 * I, S("metal", DARK_STEEL), Vector3(w * 0.25, h + 0.8 * I, d * 0.2), -1.0, 6)
	lamp(root, Vector3(w * 0.25, h + 1.65 * I, d * 0.2), Color(1.0, 0.2, 0.15), 0.0, 0.0)
	lamp(root, Vector3(0, h * 0.22, -d * 0.5 - 0.2 * I), Color(1.0, 0.7, 0.4), 1.4, 6.0)

## Concrete road barriers in a row, each a tapered block with hazard stripes on its face.
static func _barricade(root: Node3D, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var long_x := w >= d
	var length := maxf(w, d)
	var thick := minf(w, d)
	var n := maxi(1, int(round(length / (2.0 * I))))
	var seg := length / n
	for i in n:
		var off := -length * 0.5 + seg * (i + 0.5)
		var tint := Color(0.9, 0.88, 0.85).darkened(rng.randf_range(0.0, 0.15))
		var c := S("concrete", tint)
		var base_sz := Vector3(seg * 0.96, h * 0.4, thick) if long_x else Vector3(thick, h * 0.4, seg * 0.96)
		var top_sz := Vector3(seg * 0.96, h * 0.6, thick * 0.55) if long_x else Vector3(thick * 0.55, h * 0.6, seg * 0.96)
		var at := Vector3(off, 0, 0) if long_x else Vector3(0, 0, off)
		box(root, base_sz, c, at + Vector3(0, h * 0.2, 0))
		box(root, top_sz, c, at + Vector3(0, h * 0.7, 0))
		# Stripes on both faces of the upper part.
		for side in [-1.0, 1.0]:
			var face := Vector3(0, h * 0.72, side * thick * 0.28) if long_x else Vector3(side * thick * 0.28, h * 0.72, 0)
			for k in 3:
				var o := (k - 1) * seg * 0.28
				var sp := face + (Vector3(o, 0, 0) if long_x else Vector3(0, 0, o)) + at
				var sz := Vector3(seg * 0.12, h * 0.3, 0.02 * I) if long_x else Vector3(0.02 * I, h * 0.3, seg * 0.12)
				var b := box(root, sz, S("plain", YELLOW if k % 2 == 0 else Color(0.2, 0.2, 0.2)), sp)
				b.rotation = Vector3(0.6, 0, 0) if long_x else Vector3(0, 0, 0.6)

## A shipping container: corrugated walls in one of a few liveries, a steel frame at the
## corners and along the edges, doors with lock bars at one end.
static func _container(root: Node3D, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var col: Color = CONTAINER_COLOURS[rng.randi() % CONTAINER_COLOURS.size()]
	var long_x := w >= d
	var length := maxf(w, d)
	var depth := minf(w, d)
	var t := 0.12 * I
	var wall := S("corrugated", col * 1.25)
	var frame := S("metal", col * 0.75)
	# The box itself; the corrugation runs up the sides (its texture is laid on vertical).
	box(root, Vector3(w - t, h - t, d - t), wall, Vector3(0, h * 0.5, 0))
	# Frame: corner posts and top and bottom rails.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			box(root, Vector3(t, h, t), frame, Vector3(sx * (w - t) * 0.5, h * 0.5, sz * (d - t) * 0.5))
	for y in [t * 0.5, h - t * 0.5]:
		box(root, Vector3(w, t, t), frame, Vector3(0, y, -(d - t) * 0.5))
		box(root, Vector3(w, t, t), frame, Vector3(0, y, (d - t) * 0.5))
		box(root, Vector3(t, t, d), frame, Vector3(-(w - t) * 0.5, y, 0))
		box(root, Vector3(t, t, d), frame, Vector3((w - t) * 0.5, y, 0))
	# Doors at one end: lock bars.
	var end := (length - t) * 0.5
	for k in 4:
		var across := -depth * 0.36 + k * depth * 0.24
		var at := Vector3(end + 0.02 * I, h * 0.5, across) if long_x else Vector3(across, h * 0.5, end + 0.02 * I)
		box(root, Vector3(0.04 * I, h * 0.85, 0.04 * I), S("metal", DARK_STEEL), at)
	# A stencil band along the side.
	var band := Vector3(length * 0.4, h * 0.14, depth + 0.01 * I) if long_x else Vector3(depth + 0.01 * I, h * 0.14, length * 0.4)
	box(root, band, S("plain", col.lightened(0.35)), Vector3(0, h * 0.72, 0))

## Stacked wooden crates with steel corners, one stack lower, a pallet under them.
static func _crates(root: Node3D, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var cx := w * 0.5
	var cz := d * 0.5
	box(root, Vector3(w, 0.1 * I, d), S("planks", Color(0.9, 0.8, 0.7)), Vector3(0, 0.05 * I, 0))
	for i in 4:
		var at := Vector3((i % 2 - 0.5) * cx, 0.1 * I, (i / 2 - 0.5) * cz)
		var ch := h * (1.0 if i != 3 else 0.55) - 0.1 * I
		var wood := S("planks", Color(1.0, 0.9, 0.78).darkened(0.12 * (i % 2)))
		box(root, Vector3(cx * 0.94, ch, cz * 0.94), wood, at + Vector3(0, ch * 0.5, 0))
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				box(root, Vector3(0.07 * I, ch * 1.01, 0.07 * I), S("metal", DARK_STEEL), at + Vector3(sx * cx * 0.45, ch * 0.5, sz * cz * 0.45))
		if rng.randf() < 0.5:
			box(root, Vector3(cx * 0.4, 0.02 * I, cz * 0.25), S("plain", Color(0.9, 0.85, 0.7)), at + Vector3(0, ch + 0.01 * I, 0))

## A burnt-out vehicle: a rusted hull on its wheels, a cabin, a cracked windscreen; a
## burning wreck smokes and glows.
static func _wreck(root: Node3D, p: TableMap.Piece, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var long_x := w >= d
	var hull_m := S("metal", Color(0.55, 0.42, 0.35))
	var hull := box(root, Vector3(w, h * 0.55, d), hull_m, Vector3(0, h * 0.42, 0))
	hull.rotation.z = 0.06 if long_x else 0.0
	hull.rotation.x = 0.0 if long_x else 0.06
	var cab := Vector3(w * 0.42, h * 0.38, d * 0.82) if long_x else Vector3(w * 0.82, h * 0.38, d * 0.42)
	box(root, cab, S("metal", Color(0.45, 0.4, 0.38)), Vector3(w * 0.12, h * 0.85, 0) if long_x else Vector3(0, h * 0.85, d * 0.12))
	var glass := Vector3(0.02 * I, h * 0.25, d * 0.7) if long_x else Vector3(w * 0.7, h * 0.25, 0.02 * I)
	box(root, glass, S("plain", GLASS * 2.0), Vector3(w * 0.12 + cab.x * 0.5, h * 0.85, 0) if long_x else Vector3(0, h * 0.85, d * 0.12 + cab.z * 0.5))
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var at := Vector3(sx * w * 0.32, h * 0.18, sz * d * 0.42) if long_x else Vector3(sx * w * 0.42, h * 0.18, sz * d * 0.32)
			var wheel := cyl(root, h * 0.18, 0.22 * I, S("plain", Color(0.22, 0.2, 0.2)), at, -1.0, 10)
			wheel.rotation = Vector3(PI * 0.5, 0, 0) if long_x else Vector3(0, 0, PI * 0.5)
	if p.kind == "burning wreck" or p.has_trait("dangerous"):
		root.add_child(Looks.sphere(0.4 * I, S("plain", Color(2.0, 0.9, 0.3), 2.5), Vector3(-w * 0.15, h * 0.75, 0), 0.5 * I))
		lamp(root, Vector3(-w * 0.15, h * 1.05, 0), Color(1.0, 0.5, 0.2), 2.2, 8.0, true)
		LooksFx.smoke(root, Vector3(-w * 0.15, h * 0.9, 0), h * 3.0)

## Pipes on stands: three runs with flanges, the middle one raised.
static func _pipes(root: Node3D, w: float, d: float, h: float) -> void:
	var long_z := d > w
	var length := maxf(w, d)
	var thick := minf(w, d)
	var r := minf(h * 0.22, thick / 6.0)
	var pm := S("metal", Color(0.75, 0.78, 0.82))
	for i in 3:
		var lat := (i - 1) * thick / 3.0
		var y := h - r if i == 1 else r
		var pipe := Looks.cylinder(r, length, pm if i != 1 else S("metal", RUST * 1.3), Vector3.ZERO, -1.0, 14)
		pipe.rotation = Vector3(PI * 0.5, 0, 0) if long_z else Vector3(0, 0, PI * 0.5)
		pipe.position = Vector3(lat, y, 0) if long_z else Vector3(0, y, lat)
		root.add_child(pipe)
		for k in 3:
			var along := (k - 1) * length * 0.4
			var fl := Looks.cylinder(r * 1.2, 0.12 * I, S("metal", DARK_STEEL), Vector3.ZERO, -1.0, 14)
			fl.rotation = pipe.rotation
			fl.position = pipe.position + (Vector3(0, 0, along) if long_z else Vector3(along, 0, 0))
			root.add_child(fl)
	for k in 2:
		var along := (k - 0.5) * length * 0.6
		var sh := h - 2.0 * r
		var at := Vector3(0, sh * 0.5, along) if long_z else Vector3(along, sh * 0.5, 0)
		box(root, Vector3(thick * 0.95, sh, 0.15 * I) if long_z else Vector3(0.15 * I, sh, thick * 0.95), S("metal", YELLOW * 0.8), at)

## A tank or dome: a concrete drum, a steel dome, a ladder up its side, a warning band and a
## lamp.
static func _dome(root: Node3D, p: TableMap.Piece, h: float) -> void:
	var r := p.radius * I
	cyl(root, r, h * 0.35, S("concrete", Color(0.95, 0.93, 0.9)), Vector3(0, h * 0.175, 0), -1.0, 32)
	cyl(root, r * 1.01, 0.12 * I, S("plain", YELLOW), Vector3(0, h * 0.3, 0), -1.0, 32)
	root.add_child(Looks.sphere(r * 0.98, S("plain", Color(1.2, 1.22, 1.25)), Vector3(0, h * 0.35, 0), r * 2.0 * (h * 0.65) / r))
	for k in 2:
		box(root, Vector3(0.05 * I, h * 0.35, 0.05 * I), S("metal", YELLOW * 0.8), Vector3(r + 0.03 * I, h * 0.175, (k - 0.5) * 0.4 * I))
	lamp(root, Vector3(0, h * 0.35 + h * 0.65 + 0.05 * I, 0), Color(1.0, 0.25, 0.15), 0.0, 0.0)
	lamp(root, Vector3(r * 0.72, h * 0.36, r * 0.72), Color(0.7, 0.85, 1.0), 1.2, 6.0)

## Woods: tall trunks with layered crowns, undergrowth between.
static func _woods(root: Node3D, p: TableMap.Piece, h: float, rng: RandomNumberGenerator) -> void:
	var r := p.radius * I
	var n := int(clampf(p.radius * 2.2, 5, 10))
	var bark := S("planks", Color(0.65, 0.5, 0.4))
	for i in n:
		var ang := TAU * i / n + rng.randf_range(-0.2, 0.2)
		var rr := r * rng.randf_range(0.35, 0.8)
		var at := Vector3(cos(ang) * rr, 0, sin(ang) * rr)
		var th := h * rng.randf_range(0.8, 1.15)
		cyl(root, 0.12 * I, th * 0.6, bark, at + Vector3(0, th * 0.3, 0), 0.07 * I, 8)
		var tone := LEAF.lerp(Color(0.95, 0.9, 0.6), rng.randf() * 0.5)
		for k in 3:
			var ky := th * (0.45 + k * 0.17)
			var kr := (0.75 - k * 0.18) * I
			cyl(root, kr, th * 0.3, S("foliage", tone * (0.9 + k * 0.08)), at + Vector3(0, ky + th * 0.15, 0), 0.05 * I, 9)
	for i in 6:
		var ang := rng.randf() * TAU
		var rr := r * rng.randf_range(0.1, 0.85)
		root.add_child(Looks.sphere(0.35 * I, S("foliage", LEAF * 0.85), Vector3(cos(ang) * rr, 0.15 * I, sin(ang) * rr), 0.4 * I))

## Rubble: broken concrete and brick, twisted bars.
static func _rubble(root: Node3D, w: float, d: float, rng: RandomNumberGenerator, count: int) -> void:
	for i in count:
		var s := Vector3(rng.randf_range(0.3, 0.9), rng.randf_range(0.2, 0.6), rng.randf_range(0.3, 0.9)) * I
		# Turned any way, a block reaches out by its half-diagonal: keep that inside.
		var reach := Vector2(s.x, s.z).length() * 0.55
		var at := Vector3(rng.randf_range(-1.0, 1.0) * maxf(w * 0.5 - reach, 0.0), 0, rng.randf_range(-1.0, 1.0) * maxf(d * 0.5 - reach, 0.0))
		var b := box(root, s, S("concrete" if i % 3 else "brick", Color(0.95, 0.92, 0.9).darkened(rng.randf_range(0.0, 0.3))), at + Vector3(0, s.y * 0.45, 0))
		b.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))
	for i in 2:
		var at := Vector3(rng.randf_range(-0.3, 0.3) * w, 0.2 * I, rng.randf_range(-0.3, 0.3) * d)
		var bar := cyl(root, 0.02 * I, 0.9 * I, S("metal", RUST), at, -1.0, 5)
		bar.rotation = Vector3(rng.randf_range(0.5, 1.2), rng.randf() * TAU, 0)

static func _crater(root: Node3D, p: TableMap.Piece, h: float) -> void:
	var r := p.radius * I
	var rim_n := 14
	for i in rim_n:
		var ang := TAU * i / rim_n
		var b := box(root, Vector3(0.9, h / I, 0.5) * I, S("rock", Color(0.8, 0.75, 0.7)), Vector3(cos(ang) * r * 0.88, h * 0.4, sin(ang) * r * 0.88))
		b.rotation.y = -ang
	cyl(root, r * 0.75, 0.02 * I, S("plain", Color(0.25, 0.22, 0.2)), Vector3(0, 0.02 * I, 0), -1.0, 24)

## A camp: ridge tents of canvas on poles, guy ropes, a crate.
static func _tents(root: Node3D, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var n := maxi(1, int(w / (2.2 * I)))
	for i in n:
		var tw := w / n
		var tent := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(tw * 0.92, h, d * 0.9)
		tent.mesh = pm
		tent.material_override = S("planks", Color(1.25, 1.2, 0.95).lerp(Color(1.0, 1.1, 0.85), rng.randf()))
		tent.position = Vector3(-w * 0.5 + tw * (i + 0.5), h * 0.5, 0)
		root.add_child(tent)
		cyl(root, 0.03 * I, h * 1.05, S("metal", DARK_STEEL), tent.position + Vector3(0, 0.02 * I, d * 0.46), -1.0, 5)

static func _rock(root: Node3D, p: TableMap.Piece, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var col := Color(0.95, 0.9, 0.85) if p.look != "mesa" else Color(1.05, 0.9, 0.78)
	if p.shape == "circle":
		cyl(root, p.radius * I, h * 0.85, S("rock", col), Vector3(0, h * 0.425, 0), p.radius * I * 0.75, 9)
		cyl(root, p.radius * I * 0.72, h * 0.18, S("rock", col * 0.9), Vector3(0, h * 0.91, 0), p.radius * I * 0.45, 7)
	else:
		box(root, Vector3(w, h, d), S("rock", col), Vector3(0, h * 0.5, 0))
		for i in 5:
			var at := Vector3(rng.randf_range(-0.4, 0.4) * w, h, rng.randf_range(-0.4, 0.4) * d)
			var s := Vector3(rng.randf_range(0.15, 0.3) * w, rng.randf_range(0.04, 0.12) * h, rng.randf_range(0.15, 0.3) * d)
			box(root, s, S("rock", col * 0.85), at + Vector3(0, -s.y * 0.2, 0))

## A solid building: concrete walls, a band of windows per storey (some lit), a roof
## parapet with vents, a door with a lamp.
static func _building(root: Node3D, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	box(root, Vector3(w, h, d), S("concrete", Color(0.92, 0.88, 0.82)), Vector3(0, h * 0.5, 0))
	box(root, Vector3(w * 1.04, 0.2 * I, d * 1.04), S("concrete", Color(0.7, 0.68, 0.66)), Vector3(0, h - 0.1 * I, 0))
	for k in maxi(1, int(h / (1.8 * I))):
		var y := (k + 0.55) * 1.8 * I
		if y > h - 0.5 * I:
			break
		for side in [-1.0, 1.0]:
			var lit := rng.randf() < 0.3
			box(root, Vector3(w * 0.7, 0.55 * I, 0.06 * I), S("plain", Color(1.3, 0.9, 0.45), 0.9) if lit else S("plain", GLASS * 1.7), Vector3(0, y, side * d * 0.5))
	box(root, Vector3(0.6 * I, 0.3 * I, 0.6 * I), S("metal", STEEL), Vector3(w * 0.2, h + 0.15 * I, -d * 0.15))
	lamp(root, Vector3(0, 1.6 * I, -d * 0.5 - 0.15 * I), Color(1.0, 0.7, 0.4), 1.3, 6.0)

## An open ruin: broken walls round the footprint, open to walk into.
static func _ruin(root: Node3D, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var t := 0.3 * I
	for spec in [[Vector3(w, h, t), Vector3(0, 0, -d * 0.5 + t * 0.5)], [Vector3(w * 0.55, h * 0.7, t), Vector3(-w * 0.22, 0, d * 0.5 - t * 0.5)],
			[Vector3(t, h * 0.85, d * 0.6), Vector3(-w * 0.5 + t * 0.5, 0, -d * 0.2)], [Vector3(t, h * 0.5, d * 0.4), Vector3(w * 0.5 - t * 0.5, 0, d * 0.25)]]:
		var sz: Vector3 = spec[0]
		box(root, sz, S("brick", Color(0.95, 0.92, 0.9)), spec[1] + Vector3(0, sz.y * 0.5, 0))
		box(root, Vector3(sz.x + 0.04 * I, 0.1 * I, sz.z + 0.04 * I), S("concrete", Color(0.75, 0.73, 0.7)), spec[1] + Vector3(0, sz.y, 0))
	_rubble(root, w * 0.6, d * 0.6, rng, 4)

## A chain-link fence: posts and rails, the mesh a dark grid between them.
static func _fence(root: Node3D, w: float, d: float, h: float) -> void:
	var long_x := w >= d
	var length := maxf(w, d)
	var n := maxi(2, int(length / (1.5 * I)))
	for i in n + 1:
		var off := -length * 0.5 + length / n * i
		var at := Vector3(off, h * 0.5, 0) if long_x else Vector3(0, h * 0.5, off)
		box(root, Vector3(0.12 * I, h, 0.12 * I), S("metal", STEEL), at)
	for y in [h * 0.15, h * 0.95]:
		box(root, Vector3(length, 0.05 * I, 0.05 * I) if long_x else Vector3(0.05 * I, 0.05 * I, length), S("metal", STEEL), Vector3(0, y, 0))
	box(root, Vector3(w, h * 0.75, d * 0.3) if long_x else Vector3(w * 0.3, h * 0.75, d), S("grate", Color(0.75, 0.78, 0.8)), Vector3(0, h * 0.55, 0))

# ── Levels ───────────────────────────────────────────────────────────────────

## A building or tower of storeys: brick or concrete walls with dark windows and a doorway,
## a floor slab at each storey, and a roof with a parapet; ruins (no roof) get broken tops.
static func _storeys(root: Node3D, p: TableMap.Piece, w: float, d: float, h: float, rng: RandomNumberGenerator) -> void:
	var t := 0.22 * I
	var tower := p.look == "storey_tower"
	var wall := S("concrete", Color(0.88, 0.86, 0.84)) if tower else S("brick", Color(0.95, 0.92, 0.9))
	var roofed := p.has_trait("elevated")
	_walls(root, p, h, t, wall)
	var storeys: Array = [0.0] + p.floors
	for s_i in storeys.size():
		var y0: float = storeys[s_i] * I
		var y1: float = (storeys[s_i + 1] if s_i + 1 < storeys.size() else p.height) * I
		var wy := y0 + (y1 - y0) * 0.55
		var wh := (y1 - y0) * 0.35
		for side in [-1.0, 1.0]:
			var lit := rng.randf() < 0.25
			var glass := S("plain", Color(1.3, 0.9, 0.45), 0.9) if lit else S("plain", GLASS * 1.7)
			# No window where a doorway is.
			var y0i: float = storeys[s_i]
			var y1i: float = y1 / I
			if not _near_hole(p, Vector2(-p.size.x * 0.2, side * p.size.y * 0.5), p.size.x * 0.13 + 0.1, y0i, y1i):
				box(root, Vector3(w * 0.22, wh, t * 1.1), glass, Vector3(-w * 0.2, wy, side * (d * 0.5 - t * 0.5)))
				# Sills under the windows.
				box(root, Vector3(w * 0.26, 0.06 * I, t * 1.4), S("concrete", Color(0.7, 0.68, 0.66)), Vector3(-w * 0.2, wy - wh * 0.5, side * (d * 0.5 - t * 0.5)))
			if not _near_hole(p, Vector2(side * p.size.x * 0.5, p.size.y * 0.2), p.size.y * 0.11 + 0.1, y0i, y1i):
				box(root, Vector3(t * 1.1, wh, d * 0.22), glass, Vector3(side * (w * 0.5 - t * 0.5), wy, d * 0.2))
		if s_i > 0:
			# A band at each floor on the outside.
			for spec in [[Vector3(w + 0.04 * I, 0.08 * I, t * 1.2), Vector3(0, y0, -d * 0.5 + t * 0.5)], [Vector3(w + 0.04 * I, 0.08 * I, t * 1.2), Vector3(0, y0, d * 0.5 - t * 0.5)]]:
				box(root, spec[0], S("concrete", Color(0.65, 0.63, 0.6)), spec[1])
	var ground_door := {}
	for hole in p.holes:
		if float(hole.lo) < 0.5 and ground_door.is_empty():
			ground_door = hole
	if ground_door.is_empty():
		# No way in drawn: a painted door, and a lamp over it.
		box(root, Vector3(w * 0.26, 1.5 * I, t * 1.15), S("plain", GLASS * 1.4), Vector3(w * 0.15, 0.75 * I, -d * 0.5 + t * 0.5))
		lamp(root, Vector3(w * 0.15, 1.7 * I, -d * 0.5 - 0.1 * I), Color(1.0, 0.68, 0.38), 1.5, 7.0, tower)
	else:
		# A lamp over the way in on the ground floor, outside.
		var mid: Vector2 = ((ground_door.a as Vector2) + (ground_door.b as Vector2)) * 0.5
		var out := Vector2(0, signf(mid.y)) if absf(absf(mid.y) - p.size.y * 0.5) < 0.05 else Vector2(signf(mid.x), 0)
		var at := (mid + out * 0.1) * I
		lamp(root, Vector3(at.x, (float(ground_door.hi) + 0.2) * I, at.y), Color(1.0, 0.68, 0.38), 1.5, 7.0, tower)
	for f in p.floors:
		box(root, Vector3(w - 2 * t, TTTerrain.FLOOR * I, d - 2 * t), S("planks", Color(0.95, 0.85, 0.75)), Vector3(0, (f - TTTerrain.FLOOR * 0.5) * I, 0))
	if roofed:
		box(root, Vector3(w, TTTerrain.FLOOR * I, d), S("concrete", Color(0.7, 0.68, 0.66)), Vector3(0, h - TTTerrain.FLOOR * 0.5 * I, 0))
		for spec in [[Vector3(w, 0.35 * I, t), Vector3(0, h + 0.17 * I, -d * 0.5 + t * 0.5)], [Vector3(w, 0.35 * I, t), Vector3(0, h + 0.17 * I, d * 0.5 - t * 0.5)],
				[Vector3(t, 0.35 * I, d), Vector3(-w * 0.5 + t * 0.5, h + 0.17 * I, 0)], [Vector3(t, 0.35 * I, d), Vector3(w * 0.5 - t * 0.5, h + 0.17 * I, 0)]]:
			box(root, spec[0], S("concrete", Color(0.62, 0.6, 0.58)), spec[1])
		box(root, Vector3(0.7 * I, 0.35 * I, 0.5 * I), S("metal", STEEL), Vector3(-w * 0.2, h + 0.17 * I, d * 0.15))
	else:
		for i in 6:
			var at := Vector3(rng.randf_range(-0.45, 0.45) * w, h, (1 if i % 2 else -1) * (d * 0.5 - t * 0.5))
			box(root, Vector3(rng.randf_range(0.6, 1.2) * I, rng.randf_range(0.3, 0.8) * I, t * 1.05), wall, at)

## The four walls of a walled piece, t thick inside its outline, from its base to h, with
## its doorways left open (each the height of its storey's door).
static func _walls(root: Node3D, p: TableMap.Piece, h: float, t: float, mat: Material) -> void:
	var hw := p.size.x * 0.5
	var hd := p.size.y * 0.5
	var corners := [Vector2(-hw, -hd), Vector2(hw, -hd), Vector2(hw, hd), Vector2(-hw, hd)]
	var top := h / I
	for k in 4:
		var a: Vector2 = corners[k]
		var b: Vector2 = corners[(k + 1) % 4]
		var length := a.distance_to(b)
		var dir := (b - a) / length
		var inward := Vector2(-dir.y, dir.x)
		# Doorways on this wall, as stretches along it.
		var holes: Array = []
		var cuts: Array = [0.0, length]
		for hole in p.holes:
			var ha: Vector2 = hole.a
			var hb: Vector2 = hole.b
			if Geometry2D.get_closest_point_to_segment(ha, a, b).distance_to(ha) > 0.05 or Geometry2D.get_closest_point_to_segment(hb, a, b).distance_to(hb) > 0.05:
				continue
			var s0 := clampf(minf((ha - a).dot(dir), (hb - a).dot(dir)), 0.0, length)
			var s1 := clampf(maxf((ha - a).dot(dir), (hb - a).dot(dir)), 0.0, length)
			holes.append([s0, s1, float(hole.lo), float(hole.hi)])
			cuts.append_array([s0, s1])
		cuts.sort()
		for i in range(1, cuts.size()):
			var u: float = cuts[i - 1]
			var v: float = cuts[i]
			if v - u < 1e-3:
				continue
			var m := (u + v) * 0.5
			# The wall from the base to the top, less the doorways here.
			var solid: Array = [[p.base, top]]
			for hl in holes:
				if m <= float(hl[0]) or m >= float(hl[1]):
					continue
				var next: Array = []
				for sr in solid:
					if float(hl[2]) > float(sr[0]):
						next.append([sr[0], minf(float(sr[1]), float(hl[2]))])
					if float(hl[3]) < float(sr[1]):
						next.append([maxf(float(sr[0]), float(hl[3])), sr[1]])
				solid = next
			var c := a + dir * m + inward * (t / I) * 0.5
			for sr in solid:
				var r0: float = sr[0]
				var r1: float = sr[1]
				if r1 - r0 < 1e-3:
					continue
				var size := Vector3((v - u) * I, (r1 - r0) * I, t) if absf(dir.x) > 0.5 else Vector3(t, (r1 - r0) * I, (v - u) * I)
				box(root, size, mat, Vector3(c.x * I, (r0 + r1) * 0.5 * I, c.y * I))

## Is a doorway of the piece within `half` inches of this spot on its wall (its own frame),
## at heights from y0 to y1?
static func _near_hole(p: TableMap.Piece, at: Vector2, half: float, y0: float, y1: float) -> bool:
	for hole in p.holes:
		if float(hole.lo) >= y1 - 0.01 or float(hole.hi) <= y0 + 0.01:
			continue
		if Geometry2D.get_closest_point_to_segment(at, hole.a, hole.b).distance_to(at) < half:
			return true
	return false

## A door in its doorway: a steel frame and a plank leaf on a hinge at one side; the leaf
## (DoorLeaf, left out of mesh merging) is turned open into the building by TableView.
static func _door(root: Node3D, p: TableMap.Piece, w: float) -> void:
	var y0 := p.base * I
	var tall := maxf(0.5, p.height - p.base) * I
	var post := 0.08 * I
	var frame := S("metal", DARK_STEEL)
	for side in [-1.0, 1.0]:
		box(root, Vector3(post, tall, 0.2 * I), frame, Vector3(side * (w * 0.5 - post * 0.5), y0 + tall * 0.5, 0))
	box(root, Vector3(w, 0.1 * I, 0.2 * I), frame, Vector3(0, y0 + tall - 0.05 * I, 0))
	var hinge := Node3D.new()
	hinge.name = "DoorLeaf"
	hinge.set_meta("moves", true)
	hinge.position = Vector3(-w * 0.5 + post, y0, 0)
	root.add_child(hinge)
	var lw := w - 2.0 * post
	var lh := tall - 0.12 * I
	box(hinge, Vector3(lw, lh, 0.08 * I), S("planks", Color(0.85, 0.6, 0.4)), Vector3(lw * 0.5, lh * 0.5, 0))
	for k in 2:
		box(hinge, Vector3(lw, 0.07 * I, 0.1 * I), S("metal", STEEL), Vector3(lw * 0.5, lh * (0.25 + 0.5 * k), 0))
	box(hinge, Vector3(0.08 * I, 0.08 * I, 0.16 * I), S("metal", YELLOW), Vector3(lw * 0.85, lh * 0.45, 0))

## A deck on legs: a grated slab at its height with a steel edge, yellow railings along its
## long sides, steel legs with cross braces; a watch post gets a wooden parapet (it is
## cover), a roof-less lookout, and a floodlight.
static func _deck(root: Node3D, p: TableMap.Piece, w: float, d: float, rng: RandomNumberGenerator) -> void:
	var top := p.height * I
	var bottom := p.base * I
	var slab := maxf(top - bottom, 0.12 * I)
	var steel := S("metal", DARK_STEEL * 1.3)
	box(root, Vector3(w, slab, d), S("grate", Color(0.95, 0.95, 0.95)), Vector3(0, top - slab * 0.5, 0))
	var long_x := w >= d
	var length := maxf(w, d)
	var n := maxi(2, int(length / (3.0 * I)) + 1)
	for i in n:
		var along := -length * 0.5 + length * i / (n - 1)
		for side in [-1.0, 1.0]:
			var across: float = side * (minf(w, d) * 0.5 - 0.12 * I)
			var at := Vector3(along, bottom * 0.5, across) if long_x else Vector3(across, bottom * 0.5, along)
			box(root, Vector3(0.16 * I, bottom, 0.16 * I), steel, at)
		if bottom > 1.5 * I:
			# A cross brace between the two legs.
			var at := Vector3(along, bottom * 0.5, 0) if long_x else Vector3(0, bottom * 0.5, along)
			var br := box(root, Vector3(0.06 * I, bottom * 1.1, 0.06 * I) if long_x else Vector3(0.06 * I, bottom * 1.1, 0.06 * I), steel, at)
			var ang := atan2(minf(w, d), bottom)
			br.rotation = Vector3(ang, 0, 0) if long_x else Vector3(0, 0, ang)
	if p.look == "watch_post":
		var ph := 0.8 * I
		var wood := S("planks", Color(0.9, 0.82, 0.72))
		for spec in [[Vector3(w, ph, 0.12 * I), Vector3(0, top + ph * 0.5, -d * 0.5)], [Vector3(w, ph, 0.12 * I), Vector3(0, top + ph * 0.5, d * 0.5)],
				[Vector3(0.12 * I, ph, d), Vector3(-w * 0.5, top + ph * 0.5, 0)], [Vector3(0.12 * I, ph * 0.5, d), Vector3(w * 0.5, top + ph * 0.25, 0)]]:
			box(root, spec[0], wood, spec[1])
		cyl(root, 0.04 * I, 1.3 * I, steel, Vector3(-w * 0.4, top + 0.65 * I, -d * 0.4), -1.0, 6)
		lamp(root, Vector3(-w * 0.4, top + 1.35 * I, -d * 0.4), Color(0.85, 0.92, 1.0), 2.0, 9.0, true)
		return
	for side in [-1.0, 1.0]:
		var across: float = side * (minf(w, d) * 0.5 - 0.05 * I)
		var rail := Vector3(length, 0.06 * I, 0.06 * I) if long_x else Vector3(0.06 * I, 0.06 * I, length)
		box(root, rail, S("metal", YELLOW * 0.85), Vector3(0, top + 0.7 * I, across) if long_x else Vector3(across, top + 0.7 * I, 0))
		box(root, rail, S("metal", YELLOW * 0.85), Vector3(0, top + 0.35 * I, across) if long_x else Vector3(across, top + 0.35 * I, 0))
		var posts := maxi(2, int(length / (1.5 * I)) + 1)
		for i in posts:
			var along := -length * 0.5 + length * i / (posts - 1)
			box(root, Vector3(0.06, 0.7, 0.06) * I, S("metal", YELLOW * 0.7), Vector3(along, top + 0.35 * I, across) if long_x else Vector3(across, top + 0.35 * I, along))
	# A steel lip round the deck.
	for side in [-1.0, 1.0]:
		var lip := Vector3(length, 0.1 * I, 0.04 * I) if long_x else Vector3(0.04 * I, 0.1 * I, length)
		box(root, lip, steel, Vector3(0, top - 0.05 * I, side * minf(w, d) * 0.5) if long_x else Vector3(side * minf(w, d) * 0.5, top - 0.05 * I, 0))
	if rng.randf() < 0.6 and length > 4.0 * I:
		var at := Vector3(length * 0.3, top + 0.95 * I, minf(w, d) * 0.45) if long_x else Vector3(minf(w, d) * 0.45, top + 0.95 * I, length * 0.3)
		lamp(root, at, Color(1.0, 0.75, 0.45), 1.3, 7.0)

## Stairs or a rock ramp rising along the piece's own x axis: a wedge, with treads and a
## stringer for stairs.
static func _ramp(root: Node3D, p: TableMap.Piece, w: float, d: float) -> void:
	var h0: float = p.slope[0] * I
	var h1: float = p.slope[1] * I
	var stairs := p.look == "stairs"
	var m := S("concrete", Color(0.85, 0.83, 0.8)) if stairs else S("rock", Color(1.0, 0.88, 0.75))
	if h0 > 0.0:
		box(root, Vector3(w, h0, d), m, Vector3(0, h0 * 0.5, 0))
	var wedge := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.left_to_right = 1.0 if h1 >= h0 else 0.0
	pm.size = Vector3(w, absf(h1 - h0), d)
	wedge.mesh = pm
	wedge.material_override = m
	wedge.position = Vector3(0, minf(h0, h1) + absf(h1 - h0) * 0.5, 0)
	root.add_child(wedge)
	if stairs:
		var n := maxi(2, int(w / (0.5 * I)))
		for i in n:
			var x := -w * 0.5 + (i + 0.5) * w / n
			var y := lerpf(h0, h1, (i + 1.0) / n)
			box(root, Vector3(w / n * 0.98, 0.08 * I, d * 0.96), S("grate", Color.WHITE), Vector3(x, y - 0.04 * I, 0))
			box(root, Vector3(w / n * 0.98, 0.04 * I, 0.06 * I), S("plain", YELLOW), Vector3(x + w / n * 0.4, y - 0.02 * I, 0))
		for side in [-1.0, 1.0]:
			var rail := box(root, Vector3(sqrt(w * w + (h1 - h0) * (h1 - h0)), 0.05 * I, 0.05 * I), S("metal", YELLOW * 0.8), Vector3(0, (h0 + h1) * 0.5 + 0.7 * I, side * d * 0.47))
			rail.rotation.z = atan2(h1 - h0, w)

## A ladder: two rails and rungs, its full height, along the piece's own x axis.
static func _ladder(root: Node3D, w: float, d: float, h: float) -> void:
	var long_x := w >= d
	var half := minf(maxf(w, d) * 0.3, 0.32 * I)
	var m := S("metal", YELLOW * 0.8)
	for side in [-1.0, 1.0]:
		var at: Vector3 = Vector3(side * half, h * 0.5, 0) if long_x else Vector3(0, h * 0.5, side * half)
		box(root, Vector3(0.07 * I, h, 0.07 * I), m, at)
	var n := maxi(2, int(h / (0.5 * I)))
	for i in n:
		var y := (i + 0.5) * h / n
		box(root, Vector3(half * 2.0, 0.05 * I, 0.05 * I) if long_x else Vector3(0.05 * I, 0.05 * I, half * 2.0), S("metal", STEEL), Vector3(0, y, 0))

# ── Hazards ──────────────────────────────────────────────────────────────────

## Dangerous ground. An acid pool glows green, with leaking drums at its edge; live wires
## are broken pylons with blue sparks; a geyser a vent in a crust of rock that steams.
static func _hazard(root: Node3D, p: TableMap.Piece, w: float, d: float, rng: RandomNumberGenerator) -> void:
	var r := (p.radius if p.shape == "circle" else minf(p.size.x, p.size.y) * 0.5) * I
	if p.look == "wires":
		for i in 4:
			var at := Vector3(rng.randf_range(-0.4, 0.4) * w, 0.0, rng.randf_range(-0.4, 0.4) * d)
			var pole := cyl(root, 0.08 * I, 1.4 * I, S("planks", Color(0.7, 0.6, 0.5)), at + Vector3(0, 0.7 * I, 0), 0.06 * I, 6)
			pole.rotation.z = rng.randf_range(-0.25, 0.25)
			box(root, Vector3(0.6, 0.06, 0.06) * I, S("metal", DARK_STEEL), at + Vector3(0, 1.3 * I, 0))
			root.add_child(Looks.sphere(0.15 * I, S("plain", Color(0.8, 1.3, 2.0), 3.0), at + Vector3(0, 1.45 * I, 0)))
		lamp(root, Vector3(0, 1.4 * I, 0), Color(0.5, 0.75, 1.0), 1.0, 4.5)
		return
	if p.look == "geyser":
		cyl(root, r * 0.92, 0.05 * I, S("rock", Color(0.7, 0.62, 0.55)), Vector3(0, 0.03 * I, 0), -1.0, 24)
		cyl(root, r * 0.3, 0.5 * I, S("rock", Color(0.8, 0.7, 0.6)), Vector3(0, 0.25 * I, 0), r * 0.15, 10)
		root.add_child(Looks.sphere(r * 0.12, S("plain", Color(2.0, 1.0, 0.4), 2.0), Vector3(0, 0.5 * I, 0)))
		LooksFx.smoke(root, Vector3(0, 0.55 * I, 0), 4.0 * I, false)
		return
	# The pool: a glowing surface with a darker rim.
	cyl(root, r * 0.96, 0.04 * I, S("rock", Color(0.55, 0.52, 0.45)), Vector3(0, 0.02 * I, 0), -1.0, 32)
	cyl(root, r * 0.85, 0.06 * I, S("plain", Color(0.75, 1.3, 0.25), 0.9), Vector3(0, 0.04 * I, 0), -1.0, 32)
	for i in 5:
		var ang := rng.randf() * TAU
		var rr := r * rng.randf_range(0.6, 0.85)
		var drum := cyl(root, 0.2 * I, 0.6 * I, S("metal", Color(0.9, 0.75, 0.25) if i % 2 else Color(0.4, 0.55, 0.4)), Vector3(cos(ang) * rr, 0.3 * I, sin(ang) * rr), -1.0, 10)
		if i == 2:
			drum.rotation.z = PI * 0.5
			drum.position.y = 0.2 * I
	lamp(root, Vector3(0, 0.35 * I, 0), Color(0.55, 1.0, 0.3), 0.7, 3.5)
