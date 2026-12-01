## The 3D table built from a map description: the mat with its deployment zones and a
## one-foot grid, terrain stand-ins, the footprints of area terrain, objective markers,
## light and sky. Picking a point is worked out from the terrain data (pick_surface), not
## by physics, so what the mouse picks is exactly a surface the rules know.
##
## Table inches map to world units by INCH: table (x, y) is world (x, 0, y) * INCH, height h
## is world y = h * INCH. Side 0 deploys at low y (low world z).
class_name TableView
extends Node3D

## World units per table inch.
const INCH := 0.5
const LAYER_GROUND := 1
const LAYER_TERRAIN := 2
const LAYER_UNITS := 4

var map: TableMap
## Per piece index, the piece's own copies of its materials ("cut" sets how high it shows).
var cut_mats: Dictionary = {}
## The lights placed on the table (terrain lamps within the renderer's budget).
var lamps: Array[Light3D] = []
## Per piece index, the height (inches) it is cut away above now; absent: whole.
var cuts: Dictionary = {}
var objectives: Array = []  # [{"node": Node3D, "pos": Vector2, "owner": int}]
## Doors drawn: id -> {"leaf": Node3D (turned on its hinge), "inside": +1 or -1}; and
## whether each is open as drawn now.
var door_leaves: Dictionary = {}
var door_state: Dictionary = {}
var side_names: Array = ["Side A", "Side B"]
var _mat: ShaderMaterial
var _objective_root: Node3D

static func world(p: Vector2, h: float = 0.0) -> Vector3:
	return Vector3(p.x * INCH, h * INCH, p.y * INCH)

static func table(v: Vector3) -> Vector2:
	return Vector2(v.x / INCH, v.z / INCH)

func build(m: TableMap) -> void:
	map = m
	for c in get_children():
		c.queue_free()
	_build_environment()
	_build_mat()
	_build_surroundings()
	_build_terrain()
	_place_lamps()
	_objective_root = Node3D.new()
	_objective_root.name = "Objectives"
	add_child(_objective_root)

func center() -> Vector3:
	return world(map.size * 0.5)

# ── The mat ──────────────────────────────────────────────────────────────────

const MAT_SHADER := preload("res://game/looks/shaders/ground.gdshader")

func _build_mat() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = MAT_SHADER
	_mat.set_shader_parameter("size", map.size)
	_mat.set_shader_parameter("zone", map.deploy_depth)
	_mat.set_shader_parameter("zone_a", Looks.SIDE_COLORS[0])
	_mat.set_shader_parameter("zone_b", Looks.SIDE_COLORS[1])
	_mat.set_shader_parameter("ground_tex", load("res://game/looks/textures/ground.png"))
	if not Looks.compat():
		_mat.set_shader_parameter("ground_n", load("res://game/looks/textures/ground_n.png"))
	_mat.set_shader_parameter("detail", not Looks.compat())
	var plane := MeshInstance3D.new()
	plane.name = "Mat"
	var pm := PlaneMesh.new()
	pm.size = map.size * INCH
	plane.mesh = pm
	plane.material_override = _mat
	plane.position = center()
	add_child(plane)
	# The land round the table: the same ground, darker, no grid or zones, into the haze.
	var out := _mat.duplicate() as ShaderMaterial
	out.set_shader_parameter("outside", 1.0)
	var land := MeshInstance3D.new()
	land.name = "Land"
	var lm := PlaneMesh.new()
	lm.size = map.size * INCH * 8.0
	land.mesh = lm
	land.material_override = out
	land.position = center() + Vector3(0, -0.01, 0)
	land.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(land)

## What lies round the table: a kerb along its edge, low clutter close by, and the dark
## shapes of a works on the horizon (far enough out that the camera never meets them).
## Deterministic per table size. None of it is on the table, so the rules never see it.
func _build_surroundings() -> void:
	var root := Node3D.new()
	root.name = "Surroundings"
	add_child(root)
	var w := map.size.x * INCH
	var d := map.size.y * INCH
	var kerb := Looks.surf("concrete", Color(0.85, 0.83, 0.8))
	var t := 0.7 * INCH
	var kh := 0.22 * INCH
	for spec in [[Vector3(w * 0.5, kh * 0.5, -t * 0.5), Vector3(w + 2 * t, kh, t)],
			[Vector3(w * 0.5, kh * 0.5, d + t * 0.5), Vector3(w + 2 * t, kh, t)],
			[Vector3(-t * 0.5, kh * 0.5, d * 0.5), Vector3(t, kh, d)],
			[Vector3(w + t * 0.5, kh * 0.5, d * 0.5), Vector3(t, kh, d)]]:
		root.add_child(Looks.box(spec[1], kerb, spec[0]))
	# Hazard paint on the kerb's top, a dash every two inches.
	var stripe := Looks.surf("plain", Color(1.1, 0.85, 0.2))
	var dark := Looks.surf("plain", Color(0.15, 0.15, 0.15))
	for side in 4:
		var length := w if side < 2 else d
		var nd := int(length / INCH / 2.0)
		for k in nd:
			var along := (k + 0.5) * length / nd
			var at: Vector3
			var size: Vector3
			match side:
				0: at = Vector3(along, kh, -t * 0.5); size = Vector3(INCH * 0.95, 0.01, t * 0.98)
				1: at = Vector3(along, kh, d + t * 0.5); size = Vector3(INCH * 0.95, 0.01, t * 0.98)
				2: at = Vector3(-t * 0.5, kh, along); size = Vector3(t * 0.98, 0.01, INCH * 0.95)
				_: at = Vector3(w + t * 0.5, kh, along); size = Vector3(t * 0.98, 0.01, INCH * 0.95)
			root.add_child(Looks.box(size, stripe if k % 2 == 0 else dark, at))
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var c := center()
	# Clutter just beyond the kerb: barrels, crates, slabs (low, under the camera's way).
	for i in 28:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.62, 0.95) * maxf(w, d)
		var at := c + Vector3(cos(a) * r, 0, sin(a) * r)
		if absf(at.x - c.x) < w * 0.5 + 2.0 * INCH and absf(at.z - c.z) < d * 0.5 + 2.0 * INCH:
			continue
		var k := rng.randi() % 3
		var s := Vector3(rng.randf_range(1.0, 3.0), rng.randf_range(0.5, 1.6), rng.randf_range(1.0, 3.0)) * INCH
		var mat: Material = [Looks.surf("concrete", Color(0.7, 0.68, 0.66)), Looks.surf("corrugated", Color(0.62, 0.38, 0.26)), Looks.surf("metal", Color(0.55, 0.57, 0.6))][k]
		var b := Looks.box(s, mat, at + Vector3(0, s.y * 0.5, 0))
		b.rotation.y = rng.randf() * TAU
		root.add_child(b)
	# The works on the horizon: blocks, chimneys and a gantry crane, dark against the sky.
	var far := Looks.surf("concrete", Color(0.45, 0.44, 0.43))
	var rust := Looks.surf("metal", Color(0.5, 0.36, 0.3))
	for i in 22:
		var a := TAU * i / 22.0 + rng.randf_range(-0.1, 0.1)
		var r := maxf(w, d) * rng.randf_range(1.45, 2.2)
		var at := c + Vector3(cos(a) * r, 0, sin(a) * r)
		var s := Vector3(rng.randf_range(6, 16), rng.randf_range(6, 22), rng.randf_range(6, 16)) * INCH
		var blk := Looks.box(s, far, at + Vector3(0, s.y * 0.5, 0))
		blk.rotation.y = a
		root.add_child(blk)
		if i % 4 == 1:
			var ch := Looks.cylinder(1.2 * INCH, 40 * INCH, rust, at + Vector3(s.x * 0.3, 20 * INCH, 0), 0.9 * INCH, 12)
			root.add_child(ch)
			_lamp_marker(root, at + Vector3(s.x * 0.3, 40.5 * INCH, 0), Color(1.0, 0.25, 0.15), 0.0, 0.0)
		elif i % 4 == 3:
			root.add_child(Looks.cylinder(s.x * 0.45, s.y * 0.5, rust, at + Vector3(0, s.y + s.y * 0.25, 0), s.x * 0.45, 16))
	Looks.merge_meshes(root)

## A lamp the table may light: a glowing bulb (always) and, within the renderer's budget, a
## real light (_place_lamps). `energy` 0 makes it a bulb only (a warning light far off).
static func _lamp_marker(parent: Node3D, at: Vector3, col: Color, energy: float, light_range: float, shadow: bool = false) -> Node3D:
	var m := Node3D.new()
	m.name = "Lamp"
	m.position = at
	m.set_meta("lamp", {"color": col, "energy": energy, "range": light_range, "shadow": shadow})
	m.add_child(Looks.sphere(0.12 * INCH, Looks.unshaded(Color(col.r * 2.0, col.g * 2.0, col.b * 2.0)), Vector3.ZERO))
	var halo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * (1.6 * INCH if energy > 0.0 else 3.0 * INCH)
	halo.mesh = q
	halo.material_override = LooksFx.glow_mat(Color(col.r, col.g, col.b, 0.55), true, false)
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.add_child(halo)
	parent.add_child(m)
	return m

## Turns the lamps on the table into lights, the most useful first, within a budget: on
## Forward+ up to 12 lights, two of them with shadows; on Compatibility (phones) up to 5,
## none with shadows. The rest stay glowing bulbs, and every lamp also lays a pool of light
## on the ground under it (a flat glow), so the look holds without the lights.
func _place_lamps() -> void:
	var spots: Array = []
	for n in find_children("Lamp", "Node3D", true, false):
		var info: Dictionary = n.get_meta("lamp", {})
		if float(info.get("energy", 0.0)) > 0.0:
			spots.append(n)
	# Spread over the table: take lamps far from those already taken first.
	var chosen: Array = []
	var budget := 5 if Looks.compat() else 12
	var shadows := 0 if Looks.compat() else 2
	while not spots.is_empty() and chosen.size() < budget:
		var best: Node3D = null
		var best_d := -1.0
		for n in spots:
			var dmin := 1e9
			for q in chosen:
				dmin = minf(dmin, (n as Node3D).global_position.distance_to((q as Node3D).global_position))
			var score := dmin + (2.0 if bool(n.get_meta("lamp").shadow) else 0.0)
			if score > best_d:
				best_d = score
				best = n
		chosen.append(best)
		spots.erase(best)
	for n in chosen:
		var info: Dictionary = n.get_meta("lamp")
		var l := OmniLight3D.new()
		l.light_color = info.color
		l.light_energy = float(info.energy)
		l.omni_range = float(info.range)
		l.omni_attenuation = 1.4
		l.light_specular = 0.3
		if bool(info.shadow) and shadows > 0:
			l.shadow_enabled = true
			l.shadow_bias = 0.05
			shadows -= 1
		(n as Node3D).add_child(l)
		lamps.append(l)

# ── Terrain ──────────────────────────────────────────────────────────────────

func _build_terrain() -> void:
	var root := Node3D.new()
	root.name = "Terrain"
	add_child(root)
	for p in map.pieces:
		var holder := Node3D.new()
		holder.position = world(p.at)
		holder.rotation.y = -p.rot
		root.add_child(holder)
		if not p.solid and p.door_id == "":
			_footprint(holder, p)
		var look := Looks.terrain(p)
		holder.add_child(look)
		cut_mats[p.index] = Looks.make_cuttable(look)
		if p.door_id != "":
			var leaf := look.find_child("DoorLeaf", true, false) as Node3D
			if leaf != null:
				door_leaves[p.door_id] = {"leaf": leaf, "inside": p.inside}

## Shows doors open or shut ({id: open}); animate: swing them (a door opened in play), else
## at once (a view brought up to date).
func set_doors(state: Dictionary, animate: bool = false) -> void:
	for id in state:
		var open := bool(state[id])
		if not animate and door_state.has(str(id)) and bool(door_state[str(id)]) == open:
			continue
		var e: Dictionary = door_leaves.get(str(id), {})
		door_state[str(id)] = open
		if e.is_empty():
			continue
		var leaf: Node3D = e.leaf
		var want := -float(e.inside) * deg_to_rad(100.0) if open else 0.0
		if animate and is_inside_tree():
			create_tween().tween_property(leaf, "rotation:y", want, 0.4).set_trans(Tween.TRANS_SINE)
		else:
			leaf.rotation.y = want

## Cuts pieces away above a height, so what they hide shows: {piece index: inches}. Pieces
## not named are drawn whole.
func set_cut(c: Dictionary) -> void:
	for i in cut_mats:
		var h: float = float(c.get(i, 1000.0))
		if absf(h - float(cuts.get(i, 1000.0))) < 1e-4:
			continue
		for m in cut_mats[i]:
			(m as ShaderMaterial).set_shader_parameter("cut", h * INCH if h < 999.0 else 10000.0)
	cuts = c.duplicate()

## The footprint of area terrain, tinted by what it does, with an edge line.
func _footprint(holder: Node3D, p: TableMap.Piece) -> void:
	var pts := PackedVector3Array()
	if p.shape == "circle":
		pts = Draw.circle_points(Vector3.ZERO, p.radius * INCH, 48)
	else:
		var h := p.size * 0.5 * INCH
		pts = PackedVector3Array([Vector3(-h.x, 0, -h.y), Vector3(h.x, 0, -h.y), Vector3(h.x, 0, h.y), Vector3(-h.x, 0, h.y)])
	holder.add_child(Draw.fill(pts, Looks.area_color(p), 0.012))
	holder.add_child(Draw.ribbon(pts, 0.1 * INCH, Looks.area_edge(p), true, 0.016))

## The surface under a ray from the camera (world origin and direction): {"p": Vector2,
## "z": float} in table inches, or null. The nearest along the ray of the ground and every
## raised surface (roof, deck, floor, ramp) that is drawn: a surface of a piece cut away
## below it (`cut_at`: {piece index: inches}, the table's own cuts by default) is passed
## through to what is under it.
func pick_surface(origin: Vector3, dir: Vector3, cut_at: Variant = null) -> Variant:
	var skip: Dictionary = cuts if cut_at == null else cut_at
	var o := Vector3(origin.x / INCH, origin.y / INCH, origin.z / INCH)
	var d := dir.normalized()
	var t := map.terrain
	var best_t := INF
	var best: Variant = null
	if d.y < -1e-6:
		var tg := -o.y / d.y
		var g := Vector2(o.x + d.x * tg, o.z + d.z * tg)
		if t.on_table(g):
			best_t = tg
			best = {"p": g, "z": 0.0}
	for sf in t.surfaces:
		if int(sf.piece) < 0 or float(sf.h) > float(skip.get(int(sf.piece), 1000.0)) - 0.01:
			continue
		var th := INF
		if sf.kind == "slope":
			var k: float = (float(sf.h1) - float(sf.h0)) / float(sf.len)
			var ax: Vector2 = sf.axis
			var den := d.y - (d.x * ax.x + d.z * ax.y) * k
			if absf(den) < 1e-6:
				continue
			th = (float(sf.h0) + (Vector2(o.x, o.z) - (sf.from as Vector2)).dot(ax) * k - o.y) / den
		elif absf(d.y) > 1e-6:
			th = (float(sf.h) - o.y) / d.y
		if th <= 0.0 or th >= best_t:
			continue
		var q := Vector2(o.x + d.x * th, o.z + d.z * th)
		if not (sf.bbox as Rect2).grow(0.01).has_point(q) or TTTerrain.distance_to_poly(q, sf.poly) > 1e-4:
			continue
		best_t = th
		best = {"p": q, "z": t.surface_height(sf, q)}
	return best

# ── Objectives ───────────────────────────────────────────────────────────────

## Objectives as a ruleset's view gives them: {"pos", "z", "owner" (side or -1), "kind"
## ("marker", "crate", "cache", ...), "label", "ring" (inches round it that count, or 0)}.
func set_objectives(list: Array) -> void:
	for o in objectives:
		o.node.queue_free()
	objectives.clear()
	for od in list:
		var pos := Vector2(float(od.pos[0]), float(od.pos[1]))
		var n := Node3D.new()
		n.position = world(pos, float(od.get("z", 0.0)))
		_objective_root.add_child(n)
		var o := {"node": n, "pos": pos, "owner": -99, "kind": str(od.get("kind", "marker")), "label": "", "ring": float(od.get("ring", 3.0))}
		objectives.append(o)
		_paint_objective(o, od)

func update_objectives(list: Array) -> void:
	if list.size() != objectives.size():
		set_objectives(list)
		return
	for i in list.size():
		var od: Dictionary = list[i]
		var o: Dictionary = objectives[i]
		var pos := Vector2(float(od.pos[0]), float(od.pos[1]))
		(o.node as Node3D).position = world(pos, float(od.get("z", 0.0)))
		o.pos = pos
		if int(od.owner) != int(o.owner) or str(od.get("label", "")) != str(o.label):
			_paint_objective(o, od)

static func owner_color(o: int) -> Color:
	return Looks.SIDE_COLORS[o % Looks.SIDE_COLORS.size()] if o >= 0 else Looks.NEUTRAL

func _paint_objective(o: Dictionary, od: Dictionary) -> void:
	var owner_side := int(od.get("owner", -1))
	o.owner = owner_side
	o.label = str(od.get("label", ""))
	var n: Node3D = o.node
	for c in n.get_children():
		c.queue_free()
	var c := owner_color(owner_side)
	var steel := Looks.surf("metal", Color(0.6, 0.62, 0.66))
	var lit := Color(c.r * 2.2, c.g * 2.2, c.b * 2.2)
	match str(o.kind):
		"crate":
			# A loot crate: a small strapped box, lifted onto a carrier's back when carried.
			var lift := 1.05 * INCH if o.label == "carried" else 0.0
			var off := Vector3(0, lift, -0.35 * INCH if o.label == "carried" else 0.0)
			n.add_child(Looks.box(Vector3(0.62, 0.42, 0.45) * INCH, Looks.surf("planks", Color(1.05, 0.82, 0.5)), off + Vector3(0, 0.21 * INCH, 0)))
			n.add_child(Looks.box(Vector3(0.66, 0.08, 0.49) * INCH, Looks.surf("plain", Color(1.15, 0.86, 0.22)), off + Vector3(0, 0.3 * INCH, 0)))
			n.add_child(Looks.cylinder(0.07 * INCH, 0.12 * INCH, Looks.unshaded(lit), off + Vector3(0, 0.5 * INCH, 0), -1.0, 8))
		"cache":
			# A cache to wreck: a locked steel chest; dark and broken once wrecked.
			var wrecked: bool = o.label == "wrecked"
			n.add_child(Looks.box(Vector3(0.9, 0.55, 0.6) * INCH, steel if not wrecked else Looks.surf("metal", Color(0.25, 0.22, 0.2)), Vector3(0, 0.28 * INCH, 0)))
			n.add_child(Looks.box(Vector3(0.94, 0.1, 0.64) * INCH, Looks.surf("plain", Color(1.15, 0.86, 0.22) if not wrecked else Color(0.4, 0.3, 0.2)), Vector3(0, 0.5 * INCH, 0)))
			if not wrecked:
				n.add_child(Looks.cylinder(0.1 * INCH, 0.18 * INCH, Looks.unshaded(Color(2.2, 0.6, 0.4)), Vector3(0, 0.7 * INCH, 0), -1.0, 8))
		_:
			# A beacon on a plate: a steel drum with hazard paint, a short mast with a lamp in
			# the holder's colour (white while nobody holds it), and the ring that counts
			# (drawn where a base's edge would be that far out).
			n.add_child(Looks.cylinder(0.8 * INCH, 0.1 * INCH, Looks.surf("grate"), Vector3(0, 0.05 * INCH, 0), -1.0, 6))
			n.add_child(Looks.cylinder(0.42 * INCH, 0.55 * INCH, steel, Vector3(0, 0.37 * INCH, 0), 0.36 * INCH, 12))
			n.add_child(Looks.cylinder(0.43 * INCH, 0.1 * INCH, Looks.surf("plain", Color(1.15, 0.86, 0.22)), Vector3(0, 0.45 * INCH, 0), -1.0, 12))
			n.add_child(Looks.cylinder(0.05 * INCH, 1.2 * INCH, steel, Vector3(0, 1.2 * INCH, 0), -1.0, 6))
			n.add_child(Looks.cylinder(0.16 * INCH, 0.3 * INCH, Looks.unshaded(lit), Vector3(0, 1.9 * INCH, 0), 0.12 * INCH, 10))
	if float(o.ring) > 0.0:
		n.add_child(Draw.ring(Vector3.ZERO, (float(o.ring) + 0.5) * INCH, 0.08 * INCH, Color(c.r, c.g, c.b, 0.65), 0.03))

# ── Light and sky ────────────────────────────────────────────────────────────

func _build_environment() -> void:
	# Dusk over a works: a low warm sun from the side (so neither side's view is backlit),
	# a cool sky for the shade, haze in the distance. Forward+ adds ambient occlusion and
	# softer shadows; Compatibility (browser, phones) keeps the same colours and mood with
	# the sun's shadows only.
	var low := Looks.compat()
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://game/looks/shaders/sky.gdshader")
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_64 if low else Sky.RADIANCE_SIZE_128
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.55, 0.62, 0.78)
	env.ambient_light_sky_contribution = 0.75
	env.ambient_light_energy = 1.1
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.2 if low else 1.35
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.5, 0.47, 0.48)
	env.fog_density = 0.0035
	env.fog_sky_affect = 0.35
	env.fog_aerial_perspective = 0.4
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.02
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.08
	if not low:
		env.ssao_enabled = true
		env.ssao_radius = 0.6
		env.ssao_intensity = 1.6
		env.ssao_power = 1.4
		env.ssao_light_affect = 0.15
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-47, -72, 0)
	sun.light_energy = 2.1
	sun.light_color = Color(1.0, 0.9, 0.78)
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if low else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 45.0
	sun.directional_shadow_blend_splits = not low
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.2
	add_child(sun)
	# Bounce: the warm ground lighting undersides a little (no shadows).
	var bounce := DirectionalLight3D.new()
	bounce.name = "Bounce"
	bounce.rotation_degrees = Vector3(30, 108, 0)
	bounce.light_energy = 0.18
	bounce.light_color = Color(0.75, 0.55, 0.42)
	bounce.light_specular = 0.0
	bounce.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(bounce)
	# Fill from the sky side opposite the sun, cool.
	var fill_l := DirectionalLight3D.new()
	fill_l.name = "Fill"
	fill_l.rotation_degrees = Vector3(-50, 115, 0)
	fill_l.light_energy = 0.45
	fill_l.light_color = Color(0.6, 0.7, 1.0)
	fill_l.light_specular = 0.1
	fill_l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(fill_l)
