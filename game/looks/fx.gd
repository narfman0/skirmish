## Small, cheap effects for playback: a muzzle flash (with a short-lived light on the first
## gun of a volley), sparks where a figure is hit, dust where one falls, smoke over burning
## things. CPU particles and unshaded quads only, so they look the same on both renderers;
## each frees itself when done.
class_name LooksFx
extends RefCounted

static var _mats: Dictionary = {}

## An unshaded, additive or alpha-blended, camera-facing material for particles and flashes.
static func glow_mat(c: Color, additive: bool = true, particles: bool = true) -> StandardMaterial3D:
	var key := "%.3f,%.3f,%.3f,%.3f|%s|%s" % [c.r, c.g, c.b, c.a, additive, particles]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if additive else BaseMaterial3D.BLEND_MODE_MIX
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if particles else BaseMaterial3D.BILLBOARD_ENABLED
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.disable_receive_shadows = true
	# A soft round spot rather than a square.
	m.albedo_texture = _spot()
	_mats[key] = m
	return m

static var _spot_tex: Texture2D

## A radial falloff, white in the middle, clear at the edge (made once, 32 pixels).
static func _spot() -> Texture2D:
	if _spot_tex != null:
		return _spot_tex
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	_spot_tex = ImageTexture.create_from_image(img)
	return _spot_tex

static func _burst(parent: Node3D, at: Vector3, amount: int, life: float, color: Color, size: float, speed: Vector2, spread: float, dir: Vector3, gravity: float, additive: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.position = at
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	p.mesh = q
	p.material_override = glow_mat(color, additive)
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed.x
	p.initial_velocity_max = speed.y
	p.gravity = Vector3(0, gravity, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.0
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	p.emitting = true
	p.create_tween().tween_interval(life + 0.3).finished.connect(p.queue_free)
	return p

## A flash at a gun's muzzle (a point in the figure's own space), a few sparks forward and,
## if `light`, a brief light on what is round it.
static func muzzle(fig: Node3D, at: Vector3, light: bool = false) -> void:
	if not fig.is_inside_tree():
		return
	var I := TableView.INCH
	var flash := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 0.7 * I
	flash.mesh = q
	flash.material_override = glow_mat(Color(1.0, 0.75, 0.35), true, false)
	flash.position = at
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fig.add_child(flash)
	var t := flash.create_tween()
	t.tween_property(flash, "scale", Vector3.ONE * 0.2, 0.1)
	t.tween_callback(flash.queue_free)
	_burst(fig, at, 6, 0.25, Color(1.0, 0.7, 0.3), 0.1 * I, Vector2(2.0, 4.0), 12.0, fig.global_transform.basis.z, -2.0, true)
	if light:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.7, 0.35)
		l.light_energy = 2.5
		l.omni_range = 3.0 * I
		l.shadow_enabled = false
		l.position = at
		fig.add_child(l)
		var lt := l.create_tween()
		lt.tween_property(l, "light_energy", 0.0, 0.12)
		lt.tween_callback(l.queue_free)

## Sparks off a figure that is hit (at a point in its own space), thrown away from `from`.
static func sparks(fig: Node3D, at: Vector3, from: Vector3 = Vector3.ZERO) -> void:
	if not fig.is_inside_tree():
		return
	var dir := Vector3.UP
	if from != Vector3.ZERO:
		dir = (fig.global_position - from)
		dir.y = 0.0
		dir = (dir.normalized() + Vector3.UP * 0.8).normalized()
	_burst(fig, at, 10, 0.35, Color(1.0, 0.6, 0.25), 0.08 * TableView.INCH, Vector2(1.5, 3.5), 45.0, dir, -6.0, true)

## A puff of dust where something falls (a point in the node's own space).
static func dust(n: Node3D, at: Vector3) -> void:
	if not n.is_inside_tree():
		return
	_burst(n, at, 8, 0.9, Color(0.55, 0.5, 0.42, 0.6), 0.5 * TableView.INCH, Vector2(0.2, 0.6), 80.0, Vector3.UP, 0.15, false)

## Smoke rising for as long as the node lives (a burning wreck, a vent): a slow column.
static func smoke(parent: Node3D, at: Vector3, height: float, dark: bool = true) -> CPUParticles3D:
	var I := TableView.INCH
	var p := CPUParticles3D.new()
	p.position = at
	p.amount = 14
	p.lifetime = 4.0
	p.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2.ONE * 1.4 * I
	p.mesh = q
	var c := Color(0.12, 0.11, 0.1, 0.45) if dark else Color(0.7, 0.72, 0.7, 0.3)
	p.material_override = glow_mat(c, false)
	p.direction = Vector3.UP
	p.spread = 12.0
	p.initial_velocity_min = height * 0.18
	p.initial_velocity_max = height * 0.28
	p.gravity = Vector3(0.25, 0.1, 0.1)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(1, 1.6))
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 1), Color(1, 1, 1, 0)])
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.preprocess = 4.0
	parent.add_child(p)
	return p
