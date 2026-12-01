## One unit on the 3D table: a figure per living model standing in its formation, rings for
## selection and targeting, and pick colliders. It shows a unit of the session's view (the
## ruleset's plain data, TTPack's shape); it never reads the battle or knows a ruleset.
##
## How the figures read at a glance: the side's colour on jackets, rims and bases; a unit
## that has activated goes grey; one that "cowers" (pinned, shaken) crouches; one "down"
## lies on the ground; the outline turns amber or red for a state the ruleset names;
## models that have lost health carry a red arc on the base. Selection and targets recolour
## the outline as well as drawing rings. In playback the figures turn to face where they
## walk and what they attack, walk with a stride, aim and fire or swing, flinch when hit
## and fall when removed.
class_name UnitView
extends Node3D

const I := TableView.INCH

var id := 0
var side := 0
var data: Dictionary = {}
var figures: Array[Node3D] = []
var _rings: Node3D
var _picks: StaticBody3D
var _ring_state := ""
## Models still standing as far as the playback has got (it removes casualties as they
## fall, before the view at the end of the packet catches up).
var shown_alive := 0
## Hidden because the table is cut away below where it stands.
var cut_hidden := false
var _tween: Tween
## Which way the figures face (radians about the vertical; 0 is toward +Z).
var facing := 0.0
var _outline := [Color(0.04, 0.035, 0.035), 1.6]
## The pose shown: "stand", "cower" or "down".
var pose := "stand"
## The table's centre (inches): until it has walked, a unit faces it.
var face_center := Vector2(18, 18)
var _walked := false

func setup(d: Dictionary) -> void:
	id = int(d.id)
	side = int(d.side)
	name = "Unit_%d" % id
	facing = 0.0
	_rings = Node3D.new()
	add_child(_rings)
	_picks = StaticBody3D.new()
	_picks.collision_layer = TableView.LAYER_UNITS
	_picks.collision_mask = 0
	_picks.set_meta("unit", id)
	add_child(_picks)
	show_state(d, true)

## Show a unit's view. `snap` puts the unit straight on its spot (otherwise playback has
## moved it there already).
func show_state(d: Dictionary, snap: bool = false) -> void:
	data = d
	if d.removed:
		_clear_figures()
		_rebuild_picks()  # no figures, no colliders: a hidden unit must not be pickable
		visible = false
		shown_alive = 0
		return
	visible = not cut_hidden
	var pos := Vector2(float(d.pos[0]), float(d.pos[1]))
	if snap or _tween == null or not _tween.is_running():
		position = TableView.world(pos, float(d.get("z", 0.0)))
	_build_figures(d)
	shown_alive = _alive_models(d).size()
	set_pose_state(str(d.get("pose", "stand")), true)
	_set_fire(bool(d.get("fire", false)))

## Flames and smoke on a burning unit's figures.
func _set_fire(on: bool) -> void:
	for f in figures:
		var fx: Node = f.get_node_or_null("Fire")
		if on and fx == null:
			var smoke := LooksFx.smoke(f, Vector3(0, 1.0 * I, 0), 1.4 * I, true)
			smoke.name = "Fire"
			var glow := MeshInstance3D.new()
			var q := SphereMesh.new()
			q.radius = 0.22 * I
			q.height = 0.44 * I
			glow.mesh = q
			glow.material_override = LooksFx.glow_mat(Color(1.0, 0.45, 0.1, 0.8), true, false)
			glow.position = Vector3(0, 0.6 * I, 0)
			smoke.add_child(glow)
		elif not on and fx != null:
			fx.queue_free()

static func _alive(m: Dictionary) -> bool:
	return bool(m.get("alive", true))

func _alive_models(d: Dictionary) -> Array:
	var out: Array = []
	for m in d.get("models", []):
		if _alive(m):
			out.append(m)
	return out

func _build_figures(d: Dictionary) -> void:
	var alive := _alive_models(d)
	var spots: Array = d.get("formation", [])
	var center := Vector2(float(d.pos[0]), float(d.pos[1]))
	var cz := float(d.get("z", 0.0))
	var key := str([alive.size(), spots, center, cz])
	if get_meta("fig_key", "") != key:
		_clear_figures()
		if not _walked:
			var to := face_center - center
			if to.length() > 0.5:
				facing = atan2(to.x, to.y)
		var all: Array = d.models
		for i in alive.size():
			var m: Dictionary = alive[i]
			var f := Looks.figure(d, m, side, all.find(m))
			var spot: Array = spots[i] if i < spots.size() else [center.x, center.y, cz]
			var sz := float(spot[2]) if spot.size() > 2 else cz
			f.position = TableView.world(Vector2(float(spot[0]), float(spot[1])) - center, sz - cz)
			f.rotation.y = facing
			add_child(f)
			figures.append(f)
			Looks.figure_set(f, "outline", _outline[0])
			Looks.figure_set(f, "outline_px", _outline[1])
		set_meta("fig_key", key)
		set_meta("pose_shown", "")
		_rebuild_picks()
	_counters(alive, bool(d.get("activated", false)))
	if _ring_state == "":
		_outline = Looks.outline_for(str(d.get("outline", "")))
		for f in figures:
			Looks.figure_set(f, "outline", _outline[0])
			Looks.figure_set(f, "outline_px", _outline[1])

## The figures' pose: standing, cowering (crouched, head down), or down on the ground.
func set_pose_state(p: String, at_once: bool = false) -> void:
	pose = p
	for f in figures:
		_set_pose(f, 0, 1.0 if p == "cower" else 0.0)
		var body: Node3D = f.get_node_or_null("Body")
		if body == null:
			continue
		var lie := -PI * 0.46 if p == "down" else 0.0
		var drop := -0.3 * I if p == "down" else 0.0
		if at_once or not f.is_inside_tree():
			body.rotation.x = lie
			body.position.z = drop
		else:
			var t := f.create_tween()
			t.tween_property(body, "rotation:x", lie, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN if p == "down" else Tween.EASE_OUT)
			t.parallel().tween_property(body, "position:z", drop, 0.35)
		if p == "down":
			Looks.figure_play(f, "death")

## Playback: health per model as it is now; counters and arcs follow at once, and a model
## that lost health flinches.
func apply_hp(hp: Array) -> void:
	if data.is_empty():
		return
	var ms: Array = data.get("models", [])
	var hurt: Array = []
	for i in mini(hp.size(), ms.size()):
		if int(hp[i]) < int(ms[i].get("hp", 0)):
			hurt.append(i)
		ms[i]["hp"] = int(hp[i])
	_counters(_alive_models(data), bool(data.get("activated", false)))
	for k in hurt:
		if k < figures.size():
			_flinch(figures[k], Vector3.ZERO)

## Stand at a spot at once (placed, or a move with no path to walk).
func place_at(p: Vector2, z: float) -> void:
	if _tween != null and _tween.is_running():
		_tween.kill()
	position = TableView.world(p, z)

## Fall or be pushed to a spot: a short slide and a drop.
func drop_to(p: Vector2, z: float, at_once: bool = false) -> void:
	var to := TableView.world(p, z)
	if at_once:
		position = to
		return
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = create_tween()
	var mid := Vector3(to.x, position.y, to.z)
	_tween.tween_property(self, "position", mid, 0.15)
	_tween.tween_property(self, "position", to, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tween.tween_callback(func(): for f in figures: LooksFx.dust(f, Vector3(0, 0.1 * I, 0)))

## Marks on models that have lost health: a red arc round the base for the share lost, and
## a counter over the figures of a unit of several (a single model's health is on its tag).
func _counters(alive: Array, dim: bool) -> void:
	for i in mini(figures.size(), alive.size()):
		var f := figures[i]
		var m: Dictionary = alive[i]
		var most := int(m.get("hp_max", 1))
		var lost := maxi(0, most - int(m.get("hp", most)))
		var tag: Label3D = f.get_node_or_null("Wounds")
		var show := most > 1 and lost > 0 and alive.size() > 1
		if show:
			if tag == null:
				tag = _small_label()
				tag.name = "Wounds"
				tag.position = Vector3(0, 1.75 * I, 0)
				f.add_child(tag)
			tag.text = "%d/%d" % [most - lost, most]
			tag.modulate = Looks.BAD.lightened(0.2)
		elif tag != null:
			tag.queue_free()
		_wound_arc(f, most, lost)
		Looks.dim_figure(f, dim)

func _wound_arc(f: Node3D, tough: int, wounds: int) -> void:
	var key := "%d/%d" % [wounds, tough]
	if str(f.get_meta("arc", "")) == key:
		return
	f.set_meta("arc", key)
	var old := f.get_node_or_null("WoundArc")
	if old != null:
		old.free()
	if tough <= 1 or wounds <= 0:
		return
	var arc := Node3D.new()
	arc.name = "WoundArc"
	f.add_child(arc)
	# One notch per point of health, the lost ones lit red, from the front round.
	var n := mini(tough, 12)
	var lost := int(ceil(float(wounds) / tough * n))
	for k in n:
		var a0 := PI * 0.5 + TAU * k / n + 0.06
		var a1 := PI * 0.5 + TAU * (k + 1) / n - 0.06
		var pts := PackedVector3Array()
		for s in 5:
			var a := lerpf(a0, a1, s / 4.0)
			pts.append(Vector3(cos(a), 0, sin(a)) * 0.53 * I)
		var c := Looks.BAD if k < lost else Color(0.15, 0.15, 0.15, 0.9)
		arc.add_child(Draw.ribbon(pts, 0.09 * I, c, false, 0.125 * I))

func set_cut_hidden(hide: bool) -> void:
	cut_hidden = hide
	if not data.is_empty() and not data.removed:
		visible = not hide

func _small_label() -> Label3D:
	var l := Label3D.new()
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = true
	l.pixel_size = 0.0008
	l.font_size = 18
	l.outline_size = 7
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.no_depth_test = true
	l.render_priority = 5
	l.outline_render_priority = 4
	return l

func _clear_figures() -> void:
	for f in figures:
		f.queue_free()
	figures.clear()
	set_meta("fig_key", "")

func _rebuild_picks() -> void:
	for c in _picks.get_children():
		c.queue_free()
	for f in figures:
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = 0.6 * I
		cyl.height = 1.6 * I
		cs.shape = cyl
		cs.position = f.position + Vector3(0, 0.8 * I, 0)
		_picks.add_child(cs)

## The name tag is drawn in 2D by UnitTags; nothing to do here now.
func _update_labels() -> void:
	pass

## Take casualties off the table during playback, before the snapshot catches up: each
## flashes, falls over backwards and sinks away.
func remove_figures(n: int) -> void:
	for k in n:
		if figures.is_empty():
			break
		var f: Node3D = figures.pop_back()
		_fall(f, k * 0.08)
		shown_alive = maxi(0, shown_alive - 1)
	set_meta("fig_key", "")
	_rebuild_picks()
	_update_labels()

func _fall(f: Node3D, delay: float) -> void:
	if not f.is_inside_tree():
		f.queue_free()
		return
	var t := f.create_tween()
	if delay > 0.0:
		t.tween_interval(delay)
	Looks.figure_set(f, "flash", 1.0)
	_set_pose(f, 3, 0.0)
	t.tween_method(func(v: float): Looks.figure_set(f, "flash", v), 1.0, 0.0, 0.25)
	var body: Node3D = f.get_node_or_null("Body")
	var fell: Node3D = body if body != null else f
	if Looks.figure_play(f, "death"):
		t.parallel().tween_interval(0.35)
	else:
		t.parallel().tween_property(fell, "rotation:x", -PI * 0.47, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(fell, "position:z", -0.25 * I, 0.35)
	t.tween_callback(func(): LooksFx.dust(f, Vector3(0, 0.1 * I, -0.6 * I)))
	t.tween_interval(0.7 if not f.has_meta("fetched") else 1.4)
	t.tween_property(f, "position:y", f.position.y - 0.6 * I, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(f, "scale", Vector3.ONE * 0.6, 0.5)
	t.tween_callback(f.queue_free)

## Walk along a table path ([[x, y, height], ...]) at `speed` inches a second; climbs
## and drops go straight up or down. The figures turn to face each stretch and stride.
func walk(path: Array, speed: float) -> Tween:
	_walked = true
	if _tween != null and _tween.is_running():
		_tween.kill()
	_tween = create_tween()
	var prev := position / I
	var moved := false
	_tween.tween_callback(_set_walking.bind(true))
	for p in path:
		var q := Vector3(float(p[0]), float(p[2]) if (p as Array).size() > 2 else prev.y, float(p[1]))
		var d := prev.distance_to(q)
		if d < 0.001:
			continue
		var flat := Vector2(q.x - prev.x, q.z - prev.z)
		if flat.length() > 0.3:
			_tween.tween_callback(turn_to.bind(atan2(flat.x, flat.y), 0.12))
		_tween.tween_property(self, "position", q * I, maxf(0.05, d / speed))
		prev = q
		moved = true
	_tween.tween_callback(_set_walking.bind(false))
	if not moved:
		_tween.tween_interval(0.01)
	return _tween

func _set_walking(on: bool) -> void:
	for f in figures:
		Looks.figure_set(f, "walk", 1.0 if on else 0.0)
		Looks.figure_play(f, "walk" if on else "idle")

## Turn every figure to face an angle (radians about the vertical, 0 toward +Z).
func turn_to(angle: float, time: float = 0.2) -> void:
	facing = angle
	for f in figures:
		var a := f.rotation.y + wrapf(angle - f.rotation.y, -PI, PI)
		if time <= 0.0:
			f.rotation.y = a
		else:
			f.create_tween().tween_property(f, "rotation:y", a, time)

## Face a world point.
func face(at: Vector3, time: float = 0.2) -> void:
	var d := at - global_position
	if Vector2(d.x, d.z).length() > 0.01:
		turn_to(atan2(d.x, d.z), time)

## Playback hook: the unit attacks something at a world point. "shoot": the figures turn,
## raise their guns and fire (a flash at each muzzle); "melee": they turn and swing.
func attack(at: Vector3, kind: String = "shoot") -> void:
	face(at, 0.15)
	var k := 0
	for f in figures:
		Looks.figure_play(f, "melee" if kind == "melee" else "shoot", "ready")
		var fig := f
		var t := fig.create_tween()
		t.tween_interval(0.12 + k * 0.05)
		if kind == "melee":
			t.tween_method(func(v: float): _set_pose(fig, 2, v), 0.0, 1.0, 0.45)
			t.tween_callback(func(): _set_pose(fig, 2, 0.0))
		else:
			t.tween_method(func(v: float): _set_pose(fig, 1, v), 0.0, 1.0, 0.12)
			t.tween_callback(func(): LooksFx.muzzle(fig, _muzzle_point(fig), k == 0))
			t.tween_interval(0.5)
			t.tween_method(func(v: float): _set_pose(fig, 1, v), 1.0, 0.0, 0.25)
		k += 1

## Playback hook: the unit is hit from a world point: figures flash and flinch away, and
## sparks fly where it was struck.
func hit(from: Vector3 = Vector3.ZERO) -> void:
	for f in figures:
		_flinch(f, from)

func _flinch(f: Node3D, from: Vector3) -> void:
	var body: Node3D = f.get_node_or_null("Body")
	if body == null or not f.is_inside_tree():
		return
	var t := f.create_tween()
	Looks.figure_play(f, "hit")
	Looks.figure_set(f, "flash", 0.9)
	t.tween_method(func(v: float): Looks.figure_set(f, "flash", v), 0.9, 0.0, 0.3)
	t.parallel().tween_property(body, "rotation:x", -0.35, 0.08)
	t.tween_property(body, "rotation:x", 0.0, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	LooksFx.sparks(f, Vector3(0, 0.75 * I * body.scale.y, 0), from)

func _muzzle_point(f: Node3D) -> Vector3:
	var body: Node3D = f.get_node_or_null("Body")
	var s := body.scale.y if body != null else 1.0
	return Vector3(0.07 * I, 0.9 * I * s, 0.75 * I * s)

## Sets one part of a figure's pose (0 cower, 1 aim, 2 strike, 3 unused).
func _set_pose(f: Node3D, axis: int, v: float) -> void:
	var p: Vector4 = f.get_meta("pose", Vector4(0, 0, 0, fposmod(f.get_index() * 0.37, 1.0)))
	p[axis] = v
	f.set_meta("pose", p)
	Looks.figure_set(f, "pose", p)

func table_pos() -> Vector2:
	return TableView.table(position)

## Ring states: "" (none), "selected", "hover", "target", "target2", "can_charge",
## "no_charge", "active", "spell", "spell_on".
func set_ring(state: String) -> void:
	if state == _ring_state:
		return
	_ring_state = state
	for c in _rings.get_children():
		c.queue_free()
	_outline = Looks.outline_for(state if state != "" else str(data.get("outline", "")))
	for f in figures:
		Looks.figure_set(f, "outline", _outline[0])
		Looks.figure_set(f, "outline_px", _outline[1])
	if state == "":
		return
	var col := Color.WHITE
	var width := 0.12
	match state:
		"selected":
			col = Color(1.0, 0.95, 0.5)
			width = 0.18
		"hover":
			col = Color(1, 1, 1, 0.75)
		"target":
			col = Looks.BAD
			width = 0.18
		"target2":
			col = Color(1.0, 0.55, 0.85)
			width = 0.18
		"can_charge":
			col = Looks.GOOD
		"no_charge":
			col = Color(0.6, 0.6, 0.6, 0.55)
		"active":
			col = Color(1.0, 0.92, 0.55, 0.8)
			width = 0.12
		"spell":
			col = Color(0.75, 0.6, 1.0, 0.85)
		"spell_on":
			col = Color(0.8, 0.55, 1.0)
			width = 0.2
	# Selection and targets also get one wide ring round the whole unit, to be seen from afar.
	for f in figures:
		_rings.add_child(Draw.ring(f.position, 0.62 * I, width * I, col, 0.06))
	if state in ["selected", "target", "target2"]:
		var reach := 0.0
		for f in figures:
			reach = maxf(reach, f.position.length())
		_rings.add_child(Draw.ring(Vector3.ZERO, reach + 1.1 * I, 0.14 * I, Color(col.r, col.g, col.b, 0.85), 0.07, true))
	if figures.is_empty():
		_rings.add_child(Draw.ring(Vector3.ZERO, 0.62 * I, width * I, col, 0.06))

## Model positions in table inches (for tracers).
func model_points() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for f in figures:
		out.append(f.global_position)
	if out.is_empty():
		out.append(global_position)
	return out
