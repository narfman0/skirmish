## The tactical camera: perspective, orbiting a focus point on the table. WASD or the arrow
## keys pan, Q/E (or a middle-button drag) rotate, the wheel zooms, and the view tips
## towards top-down as it pulls out. Home goes back to the focus it was given (the active
## unit, or the table's centre). Adapted from the owner's glitchbound camera rig.
## On a touch screen: drag one finger to pan (the table follows the finger), pinch two to
## zoom, turn two round each other to turn the view.
class_name TableCamera
extends Node3D

@export var min_distance := 5.0
@export var max_distance := 48.0
@export var pan_speed := 16.0
@export var rotate_speed := 2.0
@export var smoothing := 9.0
@export var min_pitch_deg := 34.0
@export var max_pitch_deg := 66.0

var distance := 30.0
var yaw := PI
var bounds := AABB(Vector3.ZERO, Vector3(24, 0, 24))
var home := Vector3.ZERO
var input_enabled := true
var _focus := Vector3.ZERO
var _goal := Vector3.ZERO
var _goal_distance := 30.0
var _drag := false
## A yaw to swing round to (hot-seat: behind the side whose turn it is); INF for none.
var _goal_yaw := INF
## Fingers on the screen: index -> position; and the two-finger gesture's last span and angle.
var _touches := {}
var _pinch := 0.0
var _twist := 0.0
## Inches of pan, zoom steps and radians of turn the fingers have made (tests read these).
var touch_panned := 0.0
var touch_zoomed := 0.0
var touch_turned := 0.0

var camera: Camera3D

func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = 50.0
	camera.near = 0.05
	camera.far = 400.0
	add_child(camera)
	_apply()

## Jump straight to a view.
func snap(focus: Vector3, dist: float = -1.0, yaw_rad: float = INF) -> void:
	_focus = focus
	_goal = focus
	if dist > 0.0:
		distance = dist
		_goal_distance = dist
	if yaw_rad != INF:
		yaw = yaw_rad
	_apply()

## Ease over to a point (and optionally a zoom).
func look_at_point(p: Vector3, dist: float = -1.0) -> void:
	_goal = p
	if dist > 0.0:
		_goal_distance = clampf(dist, min_distance, max_distance)

## Swing round to look from this yaw (radians), smoothly.
func turn_to(yaw_rad: float) -> void:
	_goal_yaw = yaw_rad

func recenter() -> void:
	look_at_point(home)

func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		_pinch = 0.0
		return
	if event is InputEventScreenDrag:
		_touch_drag(event)
		return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					_goal_distance = maxf(min_distance, _goal_distance * 0.9)
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					_goal_distance = minf(max_distance, _goal_distance * 1.1)
			MOUSE_BUTTON_MIDDLE:
				_drag = event.pressed
	elif event is InputEventMouseMotion and _drag:
		yaw -= event.relative.x * 0.008
		_goal_yaw = INF
	elif event.is_action_pressed("cam_recenter"):
		recenter()
	elif event is InputEventKey and event.pressed:
		if event.is_action("cam_zoom_in"):
			_goal_distance = maxf(min_distance, _goal_distance * 0.85)
		elif event.is_action("cam_zoom_out"):
			_goal_distance = minf(max_distance, _goal_distance * 1.15)

func _touch_drag(event: InputEventScreenDrag) -> void:
	if not _touches.has(event.index):
		_touches[event.index] = event.position - event.relative
	_touches[event.index] = event.position
	if _touches.size() == 1:
		# The table follows the finger: a drag of the screen's height pans about as far as
		# the view is tall at the focus.
		var vp := get_viewport().get_visible_rect().size
		var per_px := 2.0 * distance * tan(deg_to_rad(camera.fov * 0.5)) / maxf(1.0, vp.y)
		var move := Basis(Vector3.UP, yaw) * Vector3(event.relative.x, 0, event.relative.y) * per_px
		_goal -= move
		touch_panned += move.length() / TableView.INCH
		return
	var keys := _touches.keys()
	keys.sort()
	var a: Vector2 = _touches[keys[0]]
	var b: Vector2 = _touches[keys[1]]
	var span := a.distance_to(b)
	var ang := (b - a).angle()
	if _pinch > 0.0 and span > 1.0:
		var f := _pinch / span
		_goal_distance = clampf(_goal_distance * f, min_distance, max_distance)
		touch_zoomed += absf(log(f))
		var turn := angle_difference(_twist, ang)
		yaw -= turn
		touch_turned += absf(turn)
		_goal_yaw = INF
	_pinch = span
	_twist = ang

func _process(delta: float) -> void:
	if input_enabled and not _typing():
		var pan := Vector2(Input.get_axis("cam_left", "cam_right"), Input.get_axis("cam_forward", "cam_back"))
		if pan != Vector2.ZERO:
			var basis := Basis(Vector3.UP, yaw)
			_goal += basis * Vector3(pan.x, 0, pan.y).normalized() * pan_speed * delta * (distance / 24.0)
		var turn := Input.get_axis("cam_rotate_left", "cam_rotate_right")
		if turn != 0.0:
			yaw += turn * rotate_speed * delta
			_goal_yaw = INF
	_goal.x = clampf(_goal.x, bounds.position.x, bounds.end.x)
	_goal.z = clampf(_goal.z, bounds.position.z, bounds.end.z)
	var k := 1.0 - exp(-smoothing * delta)
	if _goal_yaw != INF:
		yaw = lerp_angle(yaw, _goal_yaw, 1.0 - exp(-4.0 * delta))
		if absf(angle_difference(yaw, _goal_yaw)) < 0.002:
			yaw = _goal_yaw
			_goal_yaw = INF
	_focus = _focus.lerp(_goal, k)
	distance = lerpf(distance, _goal_distance, k)
	_apply()

func _typing() -> bool:
	var f := get_viewport().gui_get_focus_owner()
	return f is LineEdit or f is TextEdit or f is SpinBox

func _apply() -> void:
	if camera == null:
		return
	# Close in: a lower angle to see the miniatures. Pulled out: nearer top-down for tactics.
	var t := inverse_lerp(min_distance, max_distance, distance)
	var pitch := deg_to_rad(lerpf(min_pitch_deg, max_pitch_deg, t))
	global_position = _focus
	var offset := Vector3(0, sin(pitch), cos(pitch)) * distance
	camera.position = Basis(Vector3.UP, yaw) * offset
	camera.look_at(_focus + Vector3.UP * 0.3, Vector3.UP)

## The table point under a screen position, or null.
## The camera's ray through a screen position, in world space: [origin, direction].
func ray(screen: Vector2) -> Array:
	return [camera.project_ray_origin(screen), camera.project_ray_normal(screen)]

## Whatever collider is under a screen position: {"collider", "position"} or {}.
func pick(screen: Vector2, mask: int) -> Dictionary:
	var from := camera.project_ray_origin(screen)
	var to := from + camera.project_ray_normal(screen) * 500.0
	var q := PhysicsRayQueryParameters3D.create(from, to, mask)
	q.collide_with_areas = true
	return get_world_3d().direct_space_state.intersect_ray(q)
