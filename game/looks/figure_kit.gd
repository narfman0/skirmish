## The open look's miniatures, built in code: one mesh per kind of figure, made of simple
## solids merged together, each vertex marked with the body part it moves with and what it
## is made of (see game/looks/shaders/figure.gdshader). Meshes are cached by their recipe,
## so a gang of twenty shares a handful.
##
## A figure stands with its feet at the origin, facing +Z, about 1.1 inches tall before the
## body's scale (a 28 mm miniature). Sizes below are in inches.
class_name FigureKit
extends RefCounted

enum Part { TORSO, LEG_L, LEG_R, ARM_FREE, ARM_HELD, HEAD, BASE }
enum Mat { CLOTH, LEATHER, METAL, SKIN, TEAM, GLOW, TEAM_DARK }

## What a figure carries, as the ruleset's view names it.
enum Gear { RIFLE, LONG_RIFLE, HEAVY_GUN, LAUNCHER, PISTOL, BLADE, HEAVY_BLADE, FISTS }

const SKINS := [Color(0.93, 0.76, 0.62), Color(0.78, 0.57, 0.42), Color(0.55, 0.38, 0.27), Color(0.36, 0.25, 0.18), Color(0.86, 0.68, 0.55)]
const TROUSERS := [Color(0.22, 0.23, 0.2), Color(0.3, 0.27, 0.2), Color(0.2, 0.22, 0.27), Color(0.33, 0.31, 0.27), Color(0.16, 0.16, 0.17)]
const HAIR := [Color(0.12, 0.09, 0.07), Color(0.35, 0.22, 0.12), Color(0.7, 0.6, 0.4), Color(0.75, 0.2, 0.15), Color(0.55, 0.55, 0.55)]
const LEATHER_C := Color(0.3, 0.2, 0.13)
const GUNMETAL := Color(0.24, 0.25, 0.27)
const STEEL := Color(0.62, 0.63, 0.66)

static var _meshes: Dictionary = {}
static var _base_meshes: Dictionary = {}

## The recipe for a model's figure: {"body", "gear", "off", "head", "skin", "legs", "hair",
## "coat"}. `body` is hero, big, tough or a plain fighter; gear from its own weapons.
static func recipe(unit: Dictionary, model: Dictionary, key: String, index: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([str(unit.get("name", "")), index, int(unit.get("id", 0))])
	var gear := gear_of(unit, model)
	var head: String = ["bare", "cap", "hood", "mohawk", "bandana", "goggles"][rng.randi() % 6]
	if key in ["tough", "big"]:
		head = ["helmet", "helmet", "mask"][rng.randi() % 3]
	elif key == "hero":
		head = ["crest", "hat", "bare"][int(unit.get("id", 0)) % 3]
	return {"body": key, "gear": gear[0], "off": gear[1], "head": head,
		"skin": rng.randi() % SKINS.size(), "legs": rng.randi() % TROUSERS.size(), "hair": rng.randi() % HAIR.size(),
		"coat": key == "hero" or rng.randf() < 0.3}

## The main and off-hand gear for a model: [Gear, Gear or -1], as the ruleset's view says
## it ({"look": {"gear": [main, off hand]}}: rifle, long_rifle, heavy_gun, launcher, pistol,
## blade, heavy_blade, fists).
static func gear_of(_unit: Dictionary, model: Dictionary) -> Array:
	var lk: Dictionary = model.get("look", {})
	var by := {"rifle": Gear.RIFLE, "long_rifle": Gear.LONG_RIFLE, "heavy_gun": Gear.HEAVY_GUN, "launcher": Gear.LAUNCHER,
		"pistol": Gear.PISTOL, "blade": Gear.BLADE, "heavy_blade": Gear.HEAVY_BLADE, "fists": Gear.FISTS}
	var g: Array = lk.get("gear", [])
	return [by.get(str(g[0]), Gear.FISTS) if not g.is_empty() else Gear.FISTS, by.get(str(g[1]), -1) if g.size() > 1 else -1]

static func mesh(r: Dictionary) -> ArrayMesh:
	var key := str(r)
	if _meshes.has(key):
		return _meshes[key]
	var b := _Builder.new()
	_body(b, r)
	var m := b.commit()
	_meshes[key] = m
	return m

## The base every figure stands on (one inch; the rules' bases are all one inch): a dark
## bevelled disc with a rim in the side's colour.
static func base_mesh(team: Color) -> ArrayMesh:
	var key := team.to_html()
	if _base_meshes.has(key):
		return _base_meshes[key]
	var b := _Builder.new()
	b.part = Part.BASE
	b.cyl(Vector3(0, 0.05, 0), 0.5, 0.5, 0.1, team.darkened(0.2), Mat.CLOTH, 32)
	b.cyl(Vector3(0, 0.105, 0), 0.42, 0.5, 0.012, team, Mat.CLOTH, 32)
	b.cyl(Vector3(0, 0.115, 0), 0.38, 0.42, 0.01, Color(0.27, 0.25, 0.22), Mat.CLOTH, 32)
	var m := b.commit()
	_base_meshes[key] = m
	return m

# ── The body ─────────────────────────────────────────────────────────────────

static func _body(b: _Builder, r: Dictionary) -> void:
	var body: String = r.body
	var skin: Color = SKINS[int(r.skin)]
	var legs_c: Color = TROUSERS[int(r.legs)]
	var hair: Color = HAIR[int(r.hair)]
	var bulk := 1.0
	match body:
		"tough":
			bulk = 1.12
		"big":
			bulk = 1.3
	var boot := Color(0.12, 0.1, 0.09)
	# Legs: trousers, knee and boot.
	for side in [-1.0, 1.0]:
		b.part = Part.LEG_L if side < 0 else Part.LEG_R
		var x: float = side * 0.1 * bulk
		b.capsule(Vector3(x, 0.33, 0), 0.075 * bulk, 0.42, legs_c, Mat.CLOTH)
		b.box(Vector3(x, 0.065, 0.025), Vector3(0.15 * bulk, 0.13, 0.25), boot, Mat.LEATHER)
		if body in ["tough", "big"]:
			b.box(Vector3(x, 0.27, 0.06 * bulk), Vector3(0.12 * bulk, 0.12, 0.05), GUNMETAL, Mat.METAL)
			b.box(Vector3(x, 0.14, 0.07), Vector3(0.13 * bulk, 0.1, 0.05), Color(0.8, 0.8, 0.8), Mat.TEAM_DARK)
	# Hips and belt.
	b.part = Part.TORSO
	b.box(Vector3(0, 0.53, 0), Vector3(0.34 * bulk, 0.12, 0.2 * bulk), legs_c.darkened(0.1), Mat.CLOTH)
	b.box(Vector3(0, 0.575, 0), Vector3(0.36 * bulk, 0.05, 0.22 * bulk), LEATHER_C, Mat.LEATHER)
	b.box(Vector3(0.12 * bulk, 0.55, 0.11 * bulk), Vector3(0.08, 0.08, 0.05), LEATHER_C.lightened(0.1), Mat.LEATHER)
	b.box(Vector3(0, 0.575, 0.115 * bulk), Vector3(0.05, 0.04, 0.01), STEEL, Mat.METAL)
	# Torso: a jacket in the side's colour, tapering to the waist.
	b.tapered(Vector3(0, 0.76, 0), 0.165 * bulk, 0.21 * bulk, 0.36, 0.72, Color(0.75, 0.75, 0.75), Mat.TEAM)
	if bool(r.coat):
		# Coat tails behind the legs, and a turned-up collar.
		b.box(Vector3(0, 0.38, -0.1 * bulk), Vector3(0.36 * bulk, 0.42, 0.04), Color(0.55, 0.55, 0.55), Mat.TEAM)
		b.box(Vector3(0, 0.93, -0.07), Vector3(0.3 * bulk, 0.09, 0.08), Color(0.45, 0.45, 0.45), Mat.TEAM_DARK)
	match body:
		"tough":
			b.box(Vector3(0, 0.8, 0.075 * bulk), Vector3(0.3 * bulk, 0.26, 0.08), GUNMETAL, Mat.METAL)
			for side in [-1.0, 1.0]:
				b.box(Vector3(side * 0.23 * bulk, 0.92, 0), Vector3(0.16, 0.09, 0.22), Color(0.6, 0.6, 0.6), Mat.TEAM_DARK)
		"big":
			b.box(Vector3(0, 0.8, 0.09 * bulk), Vector3(0.34 * bulk, 0.3, 0.1), GUNMETAL, Mat.METAL)
			b.box(Vector3(0, 0.84, -0.13 * bulk), Vector3(0.3 * bulk, 0.3, 0.1), GUNMETAL.darkened(0.2), Mat.METAL)
			for side in [-1.0, 1.0]:
				b.sphere(Vector3(side * 0.27 * bulk, 0.93, 0), 0.105, Color(0.6, 0.6, 0.6), Mat.TEAM_DARK, 0.6)
				b.box(Vector3(side * 0.27 * bulk, 0.99, 0), Vector3(0.04, 0.06, 0.04), STEEL, Mat.METAL)
		"hero":
			# A short cape in the side's colour and a gold sash: the leader in a crowd.
			b.box(Vector3(0, 0.66, -0.15), Vector3(0.42, 0.56, 0.035), Color(0.9, 0.9, 0.9), Mat.TEAM)
			b.box(Vector3(0, 0.95, -0.12), Vector3(0.44, 0.06, 0.12), Color(0.9, 0.72, 0.25), Mat.METAL)
			var sash := Transform3D(Basis(Vector3(0, 0, 1), 0.7), Vector3(0, 0.76, 0.12))
			b.box_xf(sash, Vector3(0.05, 0.42, 0.02), Color(0.9, 0.72, 0.25), Mat.METAL)
		_:
			# Straps and a pouch on the chest.
			var strap := Transform3D(Basis(Vector3(0, 0, 1), -0.6), Vector3(0, 0.76, 0.13 * bulk))
			b.box_xf(strap, Vector3(0.045, 0.44, 0.02), LEATHER_C, Mat.LEATHER)
	# Head.
	b.part = Part.HEAD
	b.capsule(Vector3(0, 0.95, 0.0), 0.05, 0.1, skin.darkened(0.1), Mat.SKIN)
	var hy := 1.05
	b.sphere(Vector3(0, hy, 0.005), 0.112, skin, Mat.SKIN, 1.08)
	# Eyes: a dark band under the brow, so a face reads from above.
	b.box(Vector3(0, hy + 0.01, 0.104), Vector3(0.11, 0.026, 0.03), skin.darkened(0.6), Mat.SKIN)
	b.box(Vector3(0, hy - 0.035, 0.085), Vector3(0.05, 0.05, 0.03), skin.darkened(0.08), Mat.SKIN)  # nose and jaw
	match str(r.head):
		"bare":
			b.sphere(Vector3(0, hy + 0.035, -0.01), 0.098, hair, Mat.CLOTH, 0.75)
		"cap":
			b.sphere(Vector3(0, hy + 0.04, 0), 0.105, legs_c.lightened(0.1), Mat.CLOTH, 0.7)
			b.box(Vector3(0, hy + 0.03, 0.1), Vector3(0.14, 0.015, 0.09), legs_c, Mat.CLOTH)
		"hood":
			b.sphere(Vector3(0, hy + 0.02, -0.025), 0.13, Color(0.5, 0.5, 0.5), Mat.TEAM_DARK, 1.15)
		"mohawk":
			b.box(Vector3(0, hy + 0.1, -0.01), Vector3(0.03, 0.08, 0.2), Color(0.85, 0.25, 0.2), Mat.CLOTH)
		"bandana":
			b.sphere(Vector3(0, hy + 0.03, -0.005), 0.104, Color(0.8, 0.8, 0.8), Mat.TEAM, 0.8)
			b.box(Vector3(0, hy - 0.04, 0.07), Vector3(0.16, 0.06, 0.06), Color(0.6, 0.6, 0.6), Mat.TEAM_DARK)
		"goggles":
			b.sphere(Vector3(0, hy + 0.035, -0.01), 0.098, hair, Mat.CLOTH, 0.75)
			b.box(Vector3(0, hy + 0.015, 0.085), Vector3(0.17, 0.045, 0.04), Color(1.0, 0.75, 0.3), Mat.GLOW)
		"helmet":
			b.sphere(Vector3(0, hy + 0.025, 0), 0.125, GUNMETAL.lightened(0.1), Mat.METAL, 0.95)
			b.box(Vector3(0, hy + 0.0, 0.1), Vector3(0.15, 0.035, 0.03), Color(0.55, 0.9, 1.0), Mat.GLOW)
		"mask":
			b.sphere(Vector3(0, hy + 0.02, 0), 0.12, GUNMETAL, Mat.METAL, 1.0)
			b.cyl(Vector3(0, hy - 0.04, 0.1), 0.035, 0.045, 0.06, GUNMETAL.darkened(0.3), Mat.METAL, 8, Vector3(PI * 0.5, 0, 0))
			for side in [-1.0, 1.0]:
				b.sphere(Vector3(side * 0.045, hy + 0.025, 0.1), 0.025, Color(1.0, 0.35, 0.2), Mat.GLOW)
		"crest":
			b.sphere(Vector3(0, hy + 0.03, 0), 0.115, Color(0.9, 0.72, 0.25), Mat.METAL, 0.9)
			b.box(Vector3(0, hy + 0.13, -0.02), Vector3(0.035, 0.12, 0.22), Color(0.9, 0.9, 0.9), Mat.TEAM)
		"hat":
			b.cyl(Vector3(0, hy + 0.06, 0), 0.2, 0.2, 0.015, Color(0.15, 0.13, 0.12), Mat.CLOTH, 16)
			b.cyl(Vector3(0, hy + 0.11, 0), 0.09, 0.1, 0.1, Color(0.15, 0.13, 0.12), Mat.CLOTH, 12)
			b.cyl(Vector3(0, hy + 0.075, 0), 0.102, 0.102, 0.02, Color(0.8, 0.8, 0.8), Mat.TEAM, 12)
	_arms_and_gear(b, r, bulk, skin)

## Arms reach for what the figure carries; the weapon is part of the arm that holds it.
static func _arms_and_gear(b: _Builder, r: Dictionary, bulk: float, skin: Color) -> void:
	var gear := int(r.gear)
	var off := int(r.off)
	var sleeve := Color(0.7, 0.7, 0.7)
	var sh := 0.88
	var sx := 0.23 * bulk
	var glove := Color(0.15, 0.12, 0.1)
	var two_handed := gear in [Gear.RIFLE, Gear.LONG_RIFLE, Gear.HEAVY_GUN, Gear.LAUNCHER, Gear.HEAVY_BLADE]
	# Where each hand goes (x, y, z): the right hand holds the main gear.
	var right := Vector3(0.12, 0.66, 0.16)
	var left := Vector3(-0.05, 0.7, 0.33)
	match gear:
		Gear.PISTOL:
			right = Vector3(0.16, 0.8, 0.36)
		Gear.BLADE:
			right = Vector3(0.24, 0.74, 0.2)
		Gear.HEAVY_BLADE:
			right = Vector3(0.1, 0.72, 0.2)
			left = Vector3(-0.04, 0.68, 0.22)
		Gear.HEAVY_GUN:
			right = Vector3(0.14, 0.58, 0.1)
			left = Vector3(-0.06, 0.62, 0.3)
		Gear.LAUNCHER:
			right = Vector3(0.1, 0.92, 0.12)
			left = Vector3(0.02, 0.95, 0.32)
		Gear.FISTS:
			right = Vector3(0.18, 0.78, 0.2)
			left = Vector3(-0.16, 0.76, 0.2)
	if not two_handed and gear != Gear.FISTS:
		left = Vector3(-0.27, 0.5, 0.04)  # hanging free
	# Right arm (holds the gear).
	b.part = Part.ARM_HELD
	_arm(b, Vector3(sx, sh, 0), right * Vector3(bulk, 1, 1), sleeve, glove, bulk)
	# Left arm: on the gear for two-handed weapons, else free.
	b.part = Part.ARM_HELD if (two_handed or gear == Gear.FISTS) else Part.ARM_FREE
	_arm(b, Vector3(-sx, sh, 0), left * Vector3(bulk, 1, 1), sleeve, glove, bulk)
	b.part = Part.ARM_HELD
	var hand := right * Vector3(bulk, 1, 1)
	match gear:
		Gear.RIFLE:
			_gun(b, hand + Vector3(-0.05, 0.04, 0.0), 0.62, 0.06, false)
		Gear.LONG_RIFLE:
			_gun(b, hand + Vector3(-0.05, 0.04, 0.0), 0.85, 0.05, false)
			b.cyl(hand + Vector3(-0.05, 0.12, 0.08), 0.03, 0.03, 0.2, Color(0.1, 0.1, 0.1), Mat.METAL, 8, Vector3(PI * 0.5, 0, 0))
			b.sphere(hand + Vector3(-0.05, 0.12, 0.185), 0.024, Color(0.4, 0.9, 1.0), Mat.GLOW)
		Gear.HEAVY_GUN:
			_gun(b, hand + Vector3(-0.08, 0.06, 0.0), 0.72, 0.13, true)
		Gear.LAUNCHER:
			b.cyl(hand + Vector3(-0.06, 0.06, 0.1), 0.075, 0.075, 0.8, Color(0.3, 0.33, 0.25), Mat.METAL, 10, Vector3(PI * 0.5, 0, 0))
			b.cyl(hand + Vector3(-0.06, 0.06, 0.5), 0.09, 0.075, 0.08, GUNMETAL, Mat.METAL, 10, Vector3(PI * 0.5, 0, 0))
		Gear.PISTOL:
			_pistol(b, hand)
		Gear.BLADE:
			_blade(b, hand, 0.5, 0.06, false)
		Gear.HEAVY_BLADE:
			_blade(b, hand, 0.62, 0.17, true)
		Gear.FISTS:
			for h in [right, left]:
				b.box(h * Vector3(bulk, 1, 1) + Vector3(0, 0, 0.03), Vector3(0.09, 0.08, 0.1), STEEL.darkened(0.3), Mat.METAL)
	if off == Gear.PISTOL:
		b.part = Part.ARM_FREE
		_pistol(b, Vector3(-0.27 * bulk, 0.46, 0.06))

static func _arm(b: _Builder, shoulder: Vector3, hand: Vector3, sleeve: Color, glove: Color, bulk: float) -> void:
	# Upper arm from the shoulder down and a little out; forearm from the elbow to the hand.
	var elbow := shoulder.lerp(hand, 0.45) + Vector3(signf(shoulder.x) * 0.06, -0.14, -0.06)
	b.limb(shoulder, elbow, 0.062 * bulk, sleeve, Mat.TEAM_DARK)
	b.limb(elbow, hand, 0.05 * bulk, sleeve.darkened(0.15), Mat.TEAM_DARK)
	b.sphere(shoulder, 0.075 * bulk, sleeve, Mat.TEAM)
	b.sphere(hand, 0.048 * bulk, glove, Mat.LEATHER)

static func _gun(b: _Builder, grip: Vector3, length: float, thick: float, heavy: bool) -> void:
	var c := GUNMETAL
	var mid := grip + Vector3(0, 0.02, length * 0.25)
	b.box(mid, Vector3(thick, thick * 1.5, length * 0.55), c, Mat.METAL)                 # receiver
	b.box(grip + Vector3(0, 0.0, -0.1), Vector3(thick * 0.8, thick * 1.4, 0.2), LEATHER_C, Mat.LEATHER)  # stock
	b.cyl(grip + Vector3(0, 0.035, length * 0.55), thick * 0.28, thick * 0.28, length * 0.5, c.darkened(0.3), Mat.METAL, 8, Vector3(PI * 0.5, 0, 0))
	b.box(grip + Vector3(0, -0.06, length * 0.2), Vector3(thick * 0.7, 0.1, 0.05), c, Mat.METAL)  # magazine
	if heavy:
		b.cyl(grip + Vector3(0, 0.035, length * 0.6), thick * 0.45, thick * 0.45, length * 0.4, c, Mat.METAL, 10, Vector3(PI * 0.5, 0, 0))
		b.box(grip + Vector3(0.09, -0.04, 0.0), Vector3(0.1, 0.14, 0.18), Color(0.35, 0.33, 0.22), Mat.METAL)  # ammo box
	b.box(grip + Vector3(0, thick * 0.9, length * 0.15), Vector3(0.02, 0.025, 0.06), Color(1.0, 0.4, 0.25), Mat.GLOW)  # sight

static func _pistol(b: _Builder, hand: Vector3) -> void:
	b.box(hand + Vector3(0, 0.04, 0.07), Vector3(0.05, 0.07, 0.2), GUNMETAL, Mat.METAL)
	b.box(hand + Vector3(0, -0.01, 0.0), Vector3(0.045, 0.1, 0.05), LEATHER_C, Mat.LEATHER)

static func _blade(b: _Builder, hand: Vector3, length: float, width: float, heavy: bool) -> void:
	# Held upright and a little forward, edge out.
	var tilt := Basis(Vector3(1, 0, 0), -0.35)
	var hilt := Transform3D(tilt, hand + tilt * Vector3(0, 0.02, 0))
	b.box_xf(hilt, Vector3(0.04, 0.12, 0.04), LEATHER_C, Mat.LEATHER)
	b.box_xf(hilt.translated_local(Vector3(0, 0.08, 0)), Vector3(0.12 if not heavy else 0.06, 0.025, 0.05), STEEL.darkened(0.3), Mat.METAL)
	if heavy:
		# A long haft with a heavy head: a maul or an axe.
		b.box_xf(hilt.translated_local(Vector3(0, length * 0.5, 0)), Vector3(0.04, length, 0.04), LEATHER_C.darkened(0.2), Mat.LEATHER)
		b.box_xf(hilt.translated_local(Vector3(0.0, length, 0.0)), Vector3(width, 0.14, 0.12), STEEL.darkened(0.15), Mat.METAL)
	else:
		b.box_xf(hilt.translated_local(Vector3(0, 0.1 + length * 0.5, 0)), Vector3(0.015, length, width), STEEL, Mat.METAL)

# ── Mesh building ────────────────────────────────────────────────────────────

## Merges solids into one surface: positions, normals, a smoothed outline direction (in
## TANGENT), colour, and UV = (part, material).
class _Builder:
	var I := TableView.INCH
	var part := 0
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var tangents := PackedFloat32Array()
	var colors := PackedColorArray()
	var uvs := PackedVector2Array()
	var index := PackedInt32Array()

	func add(m: PrimitiveMesh, xf: Transform3D, c: Color, mat: int) -> void:
		var arr := m.get_mesh_arrays()
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var nb := xf.basis.inverse().transposed()
		var base := verts.size()
		# Scale the whole solid into world units: the transform is in inches.
		for i in v.size():
			var p: Vector3 = xf * v[i]
			verts.append(p * I)
			normals.append((nb * n[i]).normalized())
			var o := (xf.basis * v[i]).normalized() if v[i].length() > 1e-5 else nb * n[i]
			var od := ((nb * n[i]).normalized() + o.normalized() * 0.8).normalized()
			tangents.append_array([od.x, od.y, od.z, 1.0])
			colors.append(c)
			uvs.append(Vector2(part, mat))
		for i in idx:
			index.append(base + i)

	func box(at: Vector3, size: Vector3, c: Color, mat: int) -> void:
		var m := BoxMesh.new()
		m.size = size
		add(m, Transform3D(Basis(), at), c, mat)

	func box_xf(xf: Transform3D, size: Vector3, c: Color, mat: int) -> void:
		var m := BoxMesh.new()
		m.size = size
		add(m, xf, c, mat)

	func sphere(at: Vector3, r: float, c: Color, mat: int, squash: float = 1.0) -> void:
		var m := SphereMesh.new()
		m.radius = r
		m.height = r * 2.0
		m.radial_segments = 12
		m.rings = 6
		add(m, Transform3D(Basis.from_scale(Vector3(1, squash, 1)), at), c, mat)

	func capsule(at: Vector3, r: float, h: float, c: Color, mat: int) -> void:
		var m := CapsuleMesh.new()
		m.radius = r
		m.height = maxf(h, r * 2.0)
		m.radial_segments = 10
		m.rings = 2
		add(m, Transform3D(Basis(), at), c, mat)

	## A capsule from a to b.
	func limb(a: Vector3, b: Vector3, r: float, c: Color, mat: int) -> void:
		var m := CapsuleMesh.new()
		var d := b - a
		m.radius = r
		m.height = maxf(d.length() + r * 2.0, r * 2.0)
		m.radial_segments = 8
		m.rings = 1
		var up := d.normalized()
		var side := up.cross(Vector3(0, 0, 1))
		if side.length() < 0.01:
			side = up.cross(Vector3(1, 0, 0))
		side = side.normalized()
		var fwd := side.cross(up).normalized()
		add(m, Transform3D(Basis(side, up, fwd), (a + b) * 0.5), c, mat)

	func cyl(at: Vector3, top: float, bottom: float, h: float, c: Color, mat: int, sides: int = 12, rot: Vector3 = Vector3.ZERO) -> void:
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = h
		m.radial_segments = sides
		m.rings = 1
		add(m, Transform3D(Basis.from_euler(rot), at), c, mat)

	## A torso: a cylinder wider at the top, flattened front to back by `depth`.
	func tapered(at: Vector3, bottom: float, top: float, h: float, depth: float, c: Color, mat: int) -> void:
		var m := CylinderMesh.new()
		m.top_radius = top
		m.bottom_radius = bottom
		m.height = h
		m.radial_segments = 12
		m.rings = 2
		add(m, Transform3D(Basis.from_scale(Vector3(1, 1, depth)), at), c, mat)
		# Rounded shoulders.
		var s := SphereMesh.new()
		s.radius = top
		s.height = top * 1.2
		s.radial_segments = 12
		s.rings = 4
		add(s, Transform3D(Basis.from_scale(Vector3(1, 1, depth)), at + Vector3(0, h * 0.5, 0)), c, mat)

	func commit() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TANGENT] = tangents
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = index
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return am
