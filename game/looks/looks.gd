## What things look like on the table: side colours, stand-in miniatures and stand-in
## terrain, all built from primitive meshes so the game runs (and exports to the web) with
## no art assets. Every builder is looked up by a key, so real models can replace a stand-in
## by registering a scene for that key (see docs/client.md, "Adding a look").
##
## Sizes are in world units; TableView.INCH converts from table inches.
class_name Looks
extends RefCounted

## Up to four sides: blue, red, green, violet (apart in hue and from the gold of a
## selection and the amber of a warning).
const SIDE_COLORS := [Color(0.22, 0.55, 0.95), Color(0.93, 0.36, 0.22), Color(0.3, 0.78, 0.3), Color(0.72, 0.4, 0.9)]
const SIDE_LIGHT := [Color(0.62, 0.82, 1.0), Color(1.0, 0.72, 0.58), Color(0.66, 0.95, 0.62), Color(0.88, 0.72, 1.0)]
const SIDE_NAMES_FALLBACK := ["Blue", "Red", "Green", "Violet"]
const NEUTRAL := Color(0.85, 0.85, 0.8)
const GOOD := Color(0.45, 0.9, 0.45)
const WARN := Color(1.0, 0.78, 0.25)
const BAD := Color(1.0, 0.35, 0.3)

## What replaces a stand-in: {"figure:<key>" or "terrain:<look>": PackedScene or Callable}.
## A figure is placed on the model's spot facing +Z, one inch = TableView.INCH; a Callable
## for a figure takes (unit, model, side, index) and one for terrain takes the
## TableMap.Piece, so it can fit the piece (OwnerLook registers Callables). Either may
## return null to fall back to the stand-in.
static var overrides: Dictionary = {}

static var _mats: Dictionary = {}

## Which look is in use: "open" (built from what is in the repository) or "owner" (fetched
## models over it, see OwnerLook). Decided once, on first use: `look=open|owner` after `--`
## on the command line, else the SKIRMISH_LOOK environment variable, else the owner's look
## when its files have been fetched and the game has a screen (headless runs, the tests and
## the smoke, use the open look). Without fetched files it is always the open look.
static var look_mode := ""

static func _ensure_look() -> void:
	if look_mode != "":
		return
	look_mode = "open"
	var want := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("look="):
			want = a.substr(5)
	if want == "":
		want = OS.get_environment("SKIRMISH_LOOK")
	if want == "":
		want = "owner" if DisplayServer.get_name() != "headless" else "open"
	if want == "owner" and OwnerLook.register(overrides):
		look_mode = "owner"

## The outline a figure gets for a ring state (UnitView.set_ring): [colour, pixels].
static func outline_for(state: String) -> Array:
	match state:
		"selected":
			return [Color(1.0, 0.88, 0.35), 3.2]
		"hover":
			return [Color(0.95, 0.95, 0.95), 2.6]
		"target":
			return [BAD, 3.2]
		"target2":
			return [Color(1.0, 0.55, 0.85), 3.0]
		"can_charge":
			return [GOOD, 2.6]
		"active":
			return [Color(0.55, 0.48, 0.25), 2.0]
		"shaken":
			return [Color(0.95, 0.65, 0.15), 2.6]
		"burning":
			return [Color(1.0, 0.35, 0.1), 2.8]
		"battered":
			return [Color(0.75, 0.12, 0.12), 2.4]
		"spell", "spell_on":
			return [Color(0.8, 0.6, 1.0), 2.8 if state == "spell_on" else 2.2]
	return [Color(0.04, 0.035, 0.035), 2.1]

static func mat(c: Color, rough: float = 0.85, metal: float = 0.0, emit: float = 0.0) -> StandardMaterial3D:
	var key := "%.3f,%.3f,%.3f,%.3f|%.2f|%.2f|%.2f" % [c.r, c.g, c.b, c.a, rough, metal, emit]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	if c.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mats[key] = m
	return m

## The terrain shader (terrain.gdshader): triplanar textures with normal maps, grime, and
## the cut-away: it draws nothing above its per-instance `cut` (world height), with a light
## line where it is cut, so a floor or roof that hides a unit can be cut away. Every
## material that can sit above a unit uses it (or terrain_uv.gdshader, its twin for fetched
## models with their own UVs).
const CUT_SHADER := preload("res://game/looks/shaders/terrain.gdshader")
const CUT_SHADER_UV := preload("res://game/looks/shaders/terrain_uv.gdshader")

## Surface kinds: texture, repeats per world unit, roughness, metallic, normal depth, grime.
const SURFACES := {
	"concrete": ["concrete", 0.3, 0.9, 0.0, 1.0, 0.6],
	"metal": ["metal", 0.45, 0.55, 0.55, 1.0, 0.6],
	"corrugated": ["corrugated", 0.65, 0.6, 0.4, 1.0, 0.5],
	"grate": ["grate", 0.9, 0.5, 0.6, 1.0, 0.4],
	"planks": ["planks", 0.45, 0.85, 0.0, 1.0, 0.5],
	"brick": ["brick", 0.5, 0.9, 0.0, 1.0, 0.6],
	"rock": ["rock", 0.38, 0.95, 0.0, 0.8, 0.4],
	"foliage": ["foliage", 0.5, 0.95, 0.0, 1.0, 0.2],
	"ground": ["ground", 0.1, 0.95, 0.0, 1.0, 0.3],
	"plain": ["concrete", 0.15, 0.85, 0.0, 0.35, 0.4],
}

## A shared terrain material: a surface kind with a tint (multiplied with the texture, so
## white keeps the texture's own colour). Cached; the cut-away is per instance, so every
## piece of the same kind and tint shares it.
static func surf(kind: String, tint: Color = Color.WHITE, emit: float = 0.0) -> ShaderMaterial:
	# Tints may go over 1 (to brighten a texture): key on the numbers, not on to_html(),
	# which clamps and would make two different tints share a material.
	var key := "s|%s|%.3f,%.3f,%.3f,%.3f|%.2f" % [kind, tint.r, tint.g, tint.b, tint.a, emit]
	if _mats.has(key):
		return _mats[key]
	var spec: Array = SURFACES.get(kind, SURFACES.plain)
	var m := ShaderMaterial.new()
	m.shader = CUT_SHADER
	m.set_shader_parameter("albedo_tex", load("res://game/looks/textures/%s.png" % spec[0]))
	if not compat():
		m.set_shader_parameter("normal_tex", load("res://game/looks/textures/%s_n.png" % spec[0]))
	m.set_shader_parameter("tex_scale", spec[1])
	m.set_shader_parameter("roughness", spec[2])
	m.set_shader_parameter("metallic", spec[3])
	m.set_shader_parameter("normal_depth", spec[4])
	m.set_shader_parameter("grime", spec[5])
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("emission", emit)
	m.set_shader_parameter("detail", not compat())
	_mats[key] = m
	return m

## True on the Compatibility renderer (browser, phones): the look drops normal maps, ambient
## occlusion and shadowed local lights there, and keeps the rest.
static func compat() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"

## Makes every mesh under `root` take part in the cut-away: each terrain material gets a
## copy of its own for this piece (any other opaque material becomes a terrain material of
## its colour, or of its texture for fetched models). Returns the copies, whose "cut"
## (world height) TableView.set_cut sets.
static func make_cuttable(root: Node) -> Array:
	var made := {}
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if not (n is MeshInstance3D):
			continue
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		if mi.material_override != null:
			var conv := _piece_copy(mi.material_override, made)
			if conv != null:
				mi.material_override = conv
		else:
			for si in mi.mesh.get_surface_count():
				var conv := _piece_copy(mi.get_active_material(si), made)
				if conv != null:
					mi.set_surface_override_material(si, conv)
	return made.values()

## Merges the static meshes under `root` that share a terrain material into one mesh per
## material (each box of a code-built piece would otherwise be a draw call of its own, and
## a phone wants few). Bulbs, halos ("Lamp" nodes) and particles are left alone. The
## terrain shader lays its textures on from world space, so only positions and normals
## are kept.
static func merge_meshes(root: Node3D) -> void:
	var groups := {}
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var item: Array = stack.pop_back()
		var n: Node = item[0]
		var xf: Transform3D = item[1]
		for c in n.get_children():
			# Lamps, and parts that move (a door's leaf), stay as they are.
			if c.name.begins_with("Lamp") or c.has_meta("moves") or not (c is Node3D):
				continue
			var cx: Transform3D = xf * (c as Node3D).transform
			stack.append([c, cx])
			if c is MeshInstance3D and c.get_child_count() == 0:
				var mi := c as MeshInstance3D
				var m := mi.material_override as ShaderMaterial
				if m == null or m.shader != CUT_SHADER or mi.mesh == null or mi.mesh.get_surface_count() != 1:
					continue
				if not groups.has(m):
					groups[m] = []
				groups[m].append([mi, cx])
	for m in groups:
		var list: Array = groups[m]
		if list.size() < 2:
			continue
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var index := PackedInt32Array()
		for e in list:
			var mi: MeshInstance3D = e[0]
			var xf: Transform3D = e[1]
			var arr := mi.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
			var nb := xf.basis.inverse().transposed()
			var base := verts.size()
			for i in v.size():
				verts.append(xf * v[i])
				norms.append((nb * nn[i]).normalized())
			var idx: Variant = arr[Mesh.ARRAY_INDEX]
			if idx == null or (idx as PackedInt32Array).is_empty():
				for i in v.size():
					index.append(base + i)
			else:
				for i in idx:
					index.append(base + i)
			mi.get_parent().remove_child(mi)
			mi.free()
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_INDEX] = index
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var out := MeshInstance3D.new()
		out.name = "Merged"
		out.mesh = am
		out.material_override = m
		root.add_child(out)

static func _piece_copy(m: Material, made: Dictionary) -> Material:
	var shared := _cuttable(m)
	if shared == null:
		return null
	if not made.has(shared):
		made[shared] = shared.duplicate()
	return made[shared]

static func _cuttable(m: Material) -> Material:
	if m is ShaderMaterial:
		var sh := (m as ShaderMaterial).shader
		return m if sh == CUT_SHADER or sh == CUT_SHADER_UV else null
	var src := m as BaseMaterial3D
	if src == null or src.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA:
		return null
	var key := "c|%s" % src.get_instance_id()
	if _mats.has(key):
		return _mats[key]
	var out: ShaderMaterial
	if src.albedo_texture != null:
		out = ShaderMaterial.new()
		out.shader = CUT_SHADER_UV
		out.set_shader_parameter("albedo_tex", src.albedo_texture)
		out.set_shader_parameter("tint", src.albedo_color)
		out.set_shader_parameter("roughness", src.roughness)
		out.set_shader_parameter("metallic", src.metallic)
		out.set_shader_parameter("grime", 0.35)
		out.set_shader_parameter("detail", false)
	else:
		var c := src.albedo_color
		out = surf("plain", Color(c.r * 1.7, c.g * 1.7, c.b * 1.7), src.emission_energy_multiplier if src.emission_enabled else 0.0)
	_mats[key] = out
	return out

static func unshaded(c: Color, no_depth: bool = false) -> StandardMaterial3D:
	var key := "u|%.3f,%.3f,%.3f,%.3f|%s" % [c.r, c.g, c.b, c.a, no_depth]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if c.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if no_depth:
		m.no_depth_test = true
		m.render_priority = 2
	_mats[key] = m
	return m

static func box(size: Vector3, m: Material, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	return mi

static func cylinder(r: float, h: float, m: Material, at: Vector3 = Vector3.ZERO, top: float = -1.0, sides: int = 24) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r if top < 0.0 else top
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = sides
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = m
	mi.position = at
	return mi

static func sphere(r: float, m: Material, at: Vector3 = Vector3.ZERO, h: float = -1.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0 if h < 0.0 else h
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	mi.material_override = m
	mi.position = at
	return mi

static func capsule(r: float, h: float, m: Material, at: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = r
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 4
	mi.mesh = cm
	mi.material_override = m
	mi.position = at
	return mi

# ── Miniatures ───────────────────────────────────────────────────────────────

## Which stand-in a model gets: hero, big, tough, shooter or brawler, from the model's
## "look" in the ruleset's view ({"kind": hero | big | tough | plain, "gear": [...]}): a
## plain fighter holding a gun is a shooter.
static func figure_key(_unit: Dictionary, model: Dictionary) -> String:
	var lk: Dictionary = model.get("look", {})
	var k := str(lk.get("kind", "plain"))
	if k in ["hero", "big", "tough"]:
		return k
	for g in lk.get("gear", []):
		if str(g) in ["rifle", "long_rifle", "heavy_gun", "launcher", "pistol"]:
			return "shooter"
	return "brawler"

## A miniature on its base, feet at the node's origin, facing +Z. The base is one inch
## with a rim in the side's colour; the figure is cel-shaded (FigureKit, figure.gdshader)
## with the side's colour on its jacket and in its rim light, and an ink outline that
## selection and targeting recolour (figure_outline). `index` is the model's place in its
## unit, so a crowd varies but the same model always looks the same.
## Children: "Base", and "Body" (scaled by the kind of fighter) holding the figure.
static func figure(unit: Dictionary, model: Dictionary, side: int, index: int = 0) -> Node3D:
	_ensure_look()
	var key := figure_key(unit, model)
	var root := Node3D.new()
	root.name = "Figure"
	var team: Color = SIDE_COLORS[side % SIDE_COLORS.size()]
	var base := MeshInstance3D.new()
	base.name = "Base"
	base.mesh = FigureKit.base_mesh(team)
	base.material_override = base_material()
	root.add_child(base)
	var body := Node3D.new()
	body.name = "Body"
	body.position.y = 0.12 * TableView.INCH
	root.add_child(body)
	var geoms: Array = []
	var fetched: Node3D = null
	if overrides.has("figure:" + key):
		var o: Variant = overrides["figure:" + key]
		fetched = o.call(unit, model, side, index) if o is Callable else (o as PackedScene).instantiate()
	if fetched != null:
		body.add_child(fetched)
		geoms.append_array(toon_scene(fetched))
		root.set_meta("fetched", fetched)
	else:
		var r := FigureKit.recipe(unit, model, key, index)
		# A shade over true scale, so a lone fighter reads at playing distance.
		body.scale = Vector3.ONE * 1.18 * float({"big": 1.3, "tough": 1.1, "hero": 1.08}.get(key, 1.0))
		var mi := MeshInstance3D.new()
		mi.name = "Mesh"
		mi.mesh = FigureKit.mesh(r)
		mi.material_override = figure_material(true)
		body.add_child(mi)
		geoms.append(mi)
	root.set_meta("geoms", geoms)
	root.set_meta("key", key)
	for g in geoms:
		(g as GeometryInstance3D).set_instance_shader_parameter("team", team)
	var pose := Vector4(0, 0, 0, fposmod(index * 0.37 + side * 0.5, 1.0))
	root.set_meta("pose", pose)
	figure_set(root, "pose", pose)
	return root

static var _fig_mat: ShaderMaterial
static var _base_mat: StandardMaterial3D
static var _fig_tex_mats: Dictionary = {}

## The one material every open-look figure shares (with its outline pass). Its per-figure
## state is per instance (one slot block per figure: keep other meshes off this shader).
static func figure_material(_outlined: bool = true) -> ShaderMaterial:
	if _fig_mat == null:
		_fig_mat = ShaderMaterial.new()
		_fig_mat.shader = load("res://game/looks/shaders/figure.gdshader")
		var ol := ShaderMaterial.new()
		ol.shader = load("res://game/looks/shaders/figure_outline.gdshader")
		_fig_mat.next_pass = ol
		ol.next_pass = ghost_material(false)
	return _fig_mat

## The pass that shows a figure through whatever hides it (figure_ghost.gdshader).
static func ghost_material(textured: bool) -> ShaderMaterial:
	var g := ShaderMaterial.new()
	g.shader = load("res://game/looks/shaders/figure_tex_ghost.gdshader" if textured else "res://game/looks/shaders/figure_ghost.gdshader")
	g.render_priority = 2
	return g

## The bases' material: their colours are in the mesh (one mesh per side).
static func base_material() -> StandardMaterial3D:
	if _base_mat == null:
		_base_mat = StandardMaterial3D.new()
		_base_mat.vertex_color_use_as_albedo = true
		_base_mat.vertex_color_is_srgb = true
		_base_mat.roughness = 0.6
	return _base_mat

## Gives every mesh of a fetched figure the toon shader (its own texture kept), with the
## outline pass; returns the meshes, whose per-figure state UnitView sets.
static func toon_scene(root: Node) -> Array:
	var out: Array = []
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		if not mi.visible or mi.mesh == null:
			continue
		for si in mi.mesh.get_surface_count():
			var src := mi.get_active_material(si) as BaseMaterial3D
			var tex: Texture2D = src.albedo_texture if src != null else null
			var tint: Color = src.albedo_color if src != null else Color.WHITE
			var key := [tex, tint]
			if not _fig_tex_mats.has(key):
				var m := ShaderMaterial.new()
				m.shader = load("res://game/looks/shaders/figure_tex.gdshader")
				m.set_shader_parameter("albedo_tex", tex)
				m.set_shader_parameter("tint", tint)
				# Fetched figures wear their own clothes: a stronger rim says whose they are.
				m.set_shader_parameter("rim", 0.9)
				var ol := ShaderMaterial.new()
				ol.shader = load("res://game/looks/shaders/figure_tex_outline.gdshader")
				m.next_pass = ol
				ol.next_pass = ghost_material(true)
				_fig_tex_mats[key] = m
			mi.set_surface_override_material(si, _fig_tex_mats[key])
		out.append(mi)
	return out

## Plays an animation on a fetched figure (OwnerFigure: idle, walk, ready, shoot, melee,
## hit, death); returns false for the open look's figures, which pose in their shader.
static func figure_play(fig: Node3D, state: String, then: String = "idle") -> bool:
	if not fig.has_meta("fetched"):
		return false
	var f: Variant = fig.get_meta("fetched")
	if not is_instance_valid(f) or not f.has_method("play"):
		return false
	if state in ["shoot", "melee", "hit"]:
		f.play_then(state, then)
	else:
		f.play(state)
	return true

## Sets a per-figure shader value (team, dim, flash, walk, pose, outline, outline_px) on
## every mesh of a figure built by figure().
static func figure_set(fig: Node3D, param: String, value: Variant) -> void:
	for g in fig.get_meta("geoms", []):
		if is_instance_valid(g):
			(g as GeometryInstance3D).set_instance_shader_parameter(param, value)

static func figure_get(fig: Node3D, param: String) -> Variant:
	for g in fig.get_meta("geoms", []):
		if is_instance_valid(g):
			return (g as GeometryInstance3D).get_instance_shader_parameter(param)
	return null

## Figures of a unit that has activated are greyed out: set or clear that.
static func dim_figure(fig: Node3D, dim: bool) -> void:
	if bool(fig.get_meta("dim", false)) == dim:
		return
	figure_set(fig, "dim", 1.0 if dim else 0.0)
	fig.set_meta("dim", dim)

# ── Terrain ──────────────────────────────────────────────────────────────────

const STONE := Color(0.56, 0.54, 0.5)
const STONE_DARK := Color(0.4, 0.39, 0.37)
const RUST := Color(0.55, 0.3, 0.18)
const WOOD := Color(0.5, 0.36, 0.22)
const LEAF := Color(0.24, 0.42, 0.2)
const HAZARD := Color(0.36, 0.5, 0.14)

## Which stand-in a layout piece gets: its own "look" when the layout gives one, else one
## picked by its kind.
const LOOK_OF_KIND := {
	"watch tower": "tower", "wall": "ruin_wall", "ruin wall": "ruin_wall", "fence": "fence",
	"live wires": "wires", "acid pool": "hazard", "geyser": "geyser", "bone field": "rubble",
	"rock outcrop": "rock", "ridge": "ridge", "burning wreck": "wreck", "scrub": "scrub",
}

static func look_for(pc: Dictionary) -> String:
	var src: Dictionary = pc.get("src", {})
	if src.has("look"):
		return str(src.look)
	var k := str(pc.get("kind", ""))
	return str(LOOK_OF_KIND.get(k, k.replace(" ", "_")))

## The stand-in for a terrain piece, built at the piece's centre (its footprint is laid on
## the table separately by TableView). Deterministic: the same piece always looks the same.
static func terrain(p: TableMap.Piece) -> Node3D:
	_ensure_look()
	if overrides.has("terrain:" + p.look):
		var root := Node3D.new()
		root.name = "Terrain_" + p.look
		var o: Variant = overrides["terrain:" + p.look]
		var n: Node3D = o.call(p) if o is Callable else (o as PackedScene).instantiate()
		if n != null:
			root.add_child(n)
			return root
	var built := TerrainKit.build(p)
	merge_meshes(built)
	return built

## What the footprint of an area looks like on the table (cover, difficult, dangerous).
static func area_color(p: TableMap.Piece) -> Color:
	if p.has_trait("dangerous"):
		return Color(0.6, 0.7, 0.15, 0.3)
	if p.has_trait("difficult"):
		return Color(0.25, 0.45, 0.2, 0.45)
	if p.has_trait("cover"):
		return Color(0.45, 0.42, 0.35, 0.45)
	return Color(0.3, 0.3, 0.3, 0.3)

static func area_edge(p: TableMap.Piece) -> Color:
	if p.has_trait("dangerous"):
		return Color(0.95, 0.9, 0.15, 0.9)
	if p.has_trait("difficult"):
		return Color(0.55, 0.85, 0.35, 0.75)
	return Color(0.9, 0.85, 0.6, 0.7)
