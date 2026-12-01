## A match on the 3D table. It talks to a GameSession only: it sends orders as plain-data
## commands and plays back the packets that come back, one step at a time (moves along
## their paths, shots, fights, falls, casualties, round banners), with the words and dice
## the ruleset gives each event. It knows no ruleset: the orders a unit may give, what each
## needs (a spot, a target, a weapon, friends to pick), the previews and the odds all come
## from the session (TTPack's shapes). Input is taken only when the playback queue is empty
## and a person at this screen is to act.
class_name PlayScreen
extends Node

signal finished(choice: String)

const WALK_SPEED := 9.0  # inches a second at normal playback speed
const SPEEDS := [1.0, 2.0, 4.0]

var session: GameSession
var table: TableView
var cam: TableCamera
var hud: PlayHUD
var units_root: Node3D
var overlay: Node3D
var views := {}
var st: Dictionary = {}
var names: Array = ["Side A", "Side B"]

# Playback
var queue: Array = []
var wait := 0.0
var playing := false
var speed_i := 0
## No waiting and no animation (the smoke run): every step completes at once.
var instant := false

# Orders (all in TTPack's shapes)
var sel := 0
## session.orders(sel): {"text", "orders": [...], "prefer"}.
var ords: Dictionary = {}
## The order picked, or {}.
var order: Dictionary = {}
var weapon := ""
var dest: Variant = null
var dest_z := -1.0
## Doors to shut as part of the move being ordered (ids), toggled in the order bar.
var shut_doors: Array = []
var target := 0
## Per-weapon targets: {weapon id: unit id}.
var assign := {}
var picks: Array = []
## An extra picked with the order (a spell): {"id", "name", "picks": {...}, "chosen": [ids]}.
var extra: Dictionary = {}
## The candidates for the order's target (session.targets).
var cands: Array = []
var _cand_cache := {}
var move_pre: Dictionary = {}
var target_pre: Dictionary = {}
var hover_unit := 0
var hover_point: Variant = null
## The level of the surface under the mouse (inches), with hover_point.
var hover_z := 0.0
## The level control: heights the table can be cut down to (1000 = everything shown).
var level_options: Array = [1000.0]
var level_i := 0
var range_mm: MultiMeshInstance3D
## Deployment: the unit picked to place next, and the last spot checked.
var deploy_sel := 0
var _deploy_check := {}
var _hover_key := ""
var _range_key := ""
var asked: Dictionary = {}
var ended := false
var looking := false
var _leaving := false
var errors: Array = []
## A screen position to treat as the mouse (screenshot tools); null for the real mouse.
var fake_mouse: Variant = null
## Touch: fingers down (index -> {"at", "t", "moved", "multi"}), where the last touch was
## (the pointer while a finger is used instead of the mouse), and a tooltip held up by a
## long press. A tap is a click there; a press held still is the hover (the tooltip).
var _fingers := {}
var touch_at: Variant = null
var _held := false
## Taps taken as clicks and long presses shown (tests read these).
var taps := 0
var holds := 0
const TAP_SLOP := 12.0
const TAP_MS := 450
const HOLD_MS := 550

func _ready() -> void:
	table = TableView.new()
	table.name = "Table"
	add_child(table)
	units_root = Node3D.new()
	units_root.name = "Units"
	add_child(units_root)
	overlay = Node3D.new()
	overlay.name = "Overlay"
	add_child(overlay)
	cam = TableCamera.new()
	cam.name = "Camera"
	add_child(cam)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = PlayHUD.new()
	layer.add_child(hud)
	hud.order.connect(pick_order)
	hud.confirm.connect(_confirm)
	hud.cancel.connect(_cancel)
	hud.cycle_weapon.connect(_cycle_weapon)
	hud.weapon_picked.connect(pick_weapon)
	hud.extra_picked.connect(_pick_extra)
	hud.result_choice.connect(_on_result)
	hud.levels_clicked.connect(_cycle_levels)
	hud.level_step.connect(_step_level)
	hud.answered.connect(_answer)
	hud.next_unit.connect(func(): if _my_turn() and not _deploying(): _next_unit())
	hud.recenter.connect(func(): cam.recenter())
	hud.speed_toggled.connect(func(): speed_i = (speed_i + 1) % SPEEDS.size())

## Start showing a session's match. The session must be open, not yet started.
func begin(s: GameSession) -> void:
	session = s
	names = s.info.get("names", names)
	hud.names = names
	table.side_names = names
	var m := TableMap.from_layout(s.map_data())
	table.build(m)
	var c := table.center()
	cam.bounds = AABB(Vector3(-4, 0, -4) * TableView.INCH, Vector3(m.size.x + 8, 0, m.size.y + 8) * TableView.INCH)
	cam.home = c
	# Behind the (first) human side's edge, looking across; the whole table if nobody plays.
	var first_human := -1
	for side in s.sides():
		if s.is_human(side):
			first_human = side
			break
	var watching := first_human < 0
	st = s.state()
	var look := m.size * 0.5
	var yaw := 0.0
	if not watching:
		var home := _side_home(first_human, m.size)
		look = home.lerp(m.size * 0.5, 0.45)
		yaw = _yaw_from(home, m.size)
	# Close enough that every fighter reads, far enough to see the side's half: half the
	# table's width for a player (18" on a 36" table), more when only watching.
	cam.snap(TableView.world(look), m.size.x * (0.72 if watching else 0.5), yaw)
	range_mm = MultiMeshInstance3D.new()
	range_mm.name = "MoveRange"
	range_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	range_mm.visible = false
	add_child(range_mm)
	level_options = level_cuts(m.terrain)
	level_i = 0
	_show_levels()
	_build_views(st)
	hud.tags.short_names = UnitTags.shorten(st.units, s.sides())
	table.set_objectives(st.get("objectives", []))
	table.set_doors(st.get("doors", {}))
	_update_hud()
	s.packet.connect(_on_packet)
	s.question.connect(_on_question)
	s.notice.connect(_on_notice)
	hud.save_btn.visible = s.can_save()
	var vs: Array = []
	for i in names.size():
		vs.append("[color=side%d][b]%s[/b][/color]" % [i, names[i]])
	var head := "%s on %s" % [" vs ".join(vs), s.info.get("map", "?")]
	if int(s.info.get("budget", 0)) > 0:
		head += ", %d each" % int(s.info.budget)
	if s.info.has("seed"):
		head += ", seed %d" % int(s.info.seed)
	if s.info.has("code"):
		head += ", online game %s" % str(s.info.code)
	hud.log_line(UI.paint(head))
	var q := s.pending_question()
	if not q.is_empty():
		asked = q
	s.start()

## Where a side's units start, roughly: the middle of its deployment zone if the view
## gives one, else its table edge (side 0 south, side 1 north, more sides in corners).
func _side_home(side: int, size: Vector2) -> Vector2:
	var dp: Dictionary = st.get("deploy", {})
	for z in dp.get("zones", []):
		if int(z.side) == side and not (z.rects as Array).is_empty():
			var r: Array = z.rects[0]
			return Vector2(float(r[0]) + float(r[2]) * 0.5, float(r[1]) + float(r[3]) * 0.5)
	var sum := Vector2.ZERO
	var n := 0
	for u in st.get("units", []):
		if int(u.side) == side and not u.removed:
			sum += Vector2(float(u.pos[0]), float(u.pos[1]))
			n += 1
	if n > 0:
		return sum / n
	return Vector2(size.x * 0.5, size.y * (0.9 if side == 0 else 0.1))

## The camera's turn that puts this spot nearest the viewer, looking across the table.
static func _yaw_from(home: Vector2, size: Vector2) -> float:
	var d := home - size * 0.5
	if d.length() < 0.5:
		return 0.0
	# TableCamera's offset from its focus is (sin yaw, cos yaw) in table inches: yaw 0 sits
	# on the +y (south) side looking north.
	return atan2(d.x, d.y)

func _build_views(state: Dictionary) -> void:
	for u in state.units:
		var v := UnitView.new()
		v.face_center = table.map.size * 0.5
		units_root.add_child(v)
		v.setup(u)
		views[int(u.id)] = v

func unit_data(id: int) -> Dictionary:
	for u in st.get("units", []):
		if int(u.id) == id:
			return u
	return {}

# ── Packets and playback ─────────────────────────────────────────────────────

func _on_packet(p: Dictionary) -> void:
	var moves: Array = (p.get("moves", []) as Array).duplicate()
	var shows: Array = p.get("shows", [])
	var focused := false
	for n in p.get("notes", []):
		queue.append(_step_note.bind(str(n)))
	for i in (p.events as Array).size():
		var ev: Dictionary = p.events[i]
		var sh: Dictionary = shows[i] if i < shows.size() else {}
		if not focused and ev.has("unit") and str(ev.type) not in ["round", "deploy"]:
			focused = true
			var d := unit_data(int(ev.unit))
			if not d.is_empty() and not session.is_human(int(d.side)):
				queue.append(_step_focus.bind(int(ev.unit)))
		queue.append(_step_event.bind(ev, sh, moves))
	queue.append(_step_state.bind(p.state))
	playing = true

func _process(delta: float) -> void:
	if session != null:
		session.poll()
	_check_hold()
	if playing:
		wait -= delta
		var guard := 0
		while wait <= 0.0 and not queue.is_empty() and guard < 10000:
			guard += 1
			var step: Callable = queue.pop_front()
			var d: Variant = step.call()
			wait += 0.0 if instant else float(d if d != null else 0.0)
		if queue.is_empty() and wait <= 0.0:
			playing = false
			Engine.time_scale = 1.0
			_after_playback()
		else:
			Engine.time_scale = SPEEDS[speed_i]
	hud.set_speed(SPEEDS[speed_i], playing)
	if not playing and not ended:
		_update_hover()
	# Tags last, once the tooltip and the panels have moved for this frame.
	hud.layout()
	hud.tags.focus = _focus_ids()
	hud.tags.blockers = hud.panel_rects()
	hud.tags.sync(views, cam.camera, sel, hover_unit, delta)

## While aiming: the selected unit and what it is aimed at (other tags fade).
func _focus_ids() -> Array:
	if sel == 0 or not _my_turn() or order.is_empty() or not order.has("target"):
		return []
	var out: Array = [sel]
	for w in assign:
		if not out.has(int(assign[w])):
			out.append(int(assign[w]))
	if target != 0:
		out.append(target)
	return out

func _step_note(n: String) -> float:
	hud.log_line("[color=#%s][i]%s[/i][/color]" % [UI.hex(UI.DIM), n])
	return 0.0

func _step_focus(id: int) -> float:
	var v: UnitView = views.get(id)
	if v != null and v.visible:
		cam.look_at_point(v.global_position)
	return 0.35

func _step_event(ev: Dictionary, sh: Dictionary, moves: Array) -> float:
	var line := str(sh.get("line", ""))
	if line != "":
		hud.log_line(UI.paint(line))
	if not instant and str(sh.get("dice", "")) != "":
		hud.show_dice(UI.paint(str(sh.dice)))
	# Health as it changes: counters and tags follow each event, not the activation's end.
	var hp: Dictionary = sh.get("hp", {})
	for id in hp:
		var wv: UnitView = views.get(int(id))
		if wv != null:
			wv.apply_hp(hp[id])
	for f in sh.get("floats", []):
		var fv: UnitView = views.get(int(f[0]))
		if fv != null:
			_float(fv, str(f[1]), UI.named_color(str(f[2]) if f.size() > 2 else ""))
	var cue: Dictionary = sh.get("cue", {})
	var v: UnitView = views.get(int(cue.get("unit", 0)))
	var t: UnitView = views.get(int(cue.get("target", 0)))
	var w := float(sh.get("wait", 0.0))
	match str(cue.get("kind", "")):
		"round":
			for u in views.values():
				u.data.activated = false
				u.show_state(u.data)
			hud.show_banner("Round %d" % int(cue.get("round", ev.get("round", 0))))
			hud.round_lbl.text = "Round %d / %d" % [int(cue.get("round", 0)), int(st.get("rounds", 0))]
			return maxf(w, 1.2)
		"banner":
			var side := int(cue.get("side", -1))
			hud.show_banner(str(cue.get("text", "")), UI.side_color(side) if side >= 0 else UI.ACCENT, 0.8)
			if cue.has("remove_side"):
				for u in views.values():
					if u.side == int(cue.remove_side) and u.visible:
						u.remove_figures(u.figures.size())
			return maxf(w, 0.9)
		"walk":
			if v == null:
				return w
			var path: Array = cue.get("path", [])
			if path.size() < 2:
				var mv := _take_move(moves, v.id, str(cue.get("move", "move")))
				path = mv.get("path", [])
			if path.size() >= 2:
				return _walk(v, path, float(cue.get("speed", 1.0))) + 0.15
			return maxf(w, 0.3)
		"place":
			if v != null:
				var d := unit_data(v.id)
				if ev.get("at") is Array:
					var at: Array = ev.at
					v.place_at(Vector2(float(at[0]), float(at[1])), float(ev.get("z", 0.0)))
				elif not d.is_empty():
					v.show_state(d, true)
			return maxf(w, 0.15)
		"drop":
			if v != null and cue.get("at") is Array:
				var at: Array = cue.at
				var z := float(cue.get("z", -1.0))
				v.drop_to(Vector2(float(at[0]), float(at[1])), z if z >= 0.0 else v.position.y / TableView.INCH, instant)
			return maxf(w, 0.5)
		"shot":
			if v != null and t != null:
				_tracers(v, t)
				if not instant:
					v.attack(t.global_position, "shoot")
					if bool(cue.get("hit", false)):
						var tv2 := t
						var from := v.global_position
						var hw := create_tween()
						hw.tween_interval(0.3)
						hw.tween_callback(func(): if is_instance_valid(tv2): tv2.hit(from))
				var kills := int(cue.get("kills", 0))
				if kills > 0:
					var tv := t
					if instant:
						tv.remove_figures(kills)
					else:
						var tw := create_tween()
						tw.tween_interval(0.45)
						tw.tween_callback(func(): tv.remove_figures(kills))
			return maxf(w, 1.2)
		"clash":
			if v != null and t != null:
				_clash(v, t)
				if bool(cue.get("hit", false)) and not instant:
					t.hit(v.global_position)
			var d2 := maxf(w, 1.2)
			for who in [int(cue.get("unit", 0)), int(cue.get("target", 0))]:
				var sep := _take_move(moves, who, "separate")
				var sv: UnitView = views.get(who)
				if sv != null and not sep.is_empty():
					var path: Array = sep.path
					var sv2 := sv
					var tw := create_tween()
					tw.tween_interval(0.0 if instant else 1.2)
					tw.tween_callback(func(): _walk(sv2, path, 0.6))
					d2 = 2.0
			return d2
		"pose":
			if v != null:
				v.set_pose_state(str(cue.get("pose", "stand")), instant)
			return maxf(w, 0.3)
		"remove":
			if v != null:
				v.remove_figures(int(cue.get("count", v.figures.size())))
			return maxf(w, 0.8)
		"objectives":
			return maxf(w, 0.4)
		"door":
			table.set_doors({str(cue.get("door", "")): bool(cue.get("open", false))}, not instant)
			return maxf(w, 0.0 if instant else 0.4)
	return w

func _step_state(state: Dictionary) -> float:
	st = state
	for u in state.units:
		var v: UnitView = views.get(int(u.id))
		if v != null:
			v.show_state(u, true)
	table.update_objectives(state.get("objectives", []))
	table.set_doors(state.get("doors", {}))
	_update_hud()
	return 0.05

## The first move of this kind for this unit not yet shown, taken off the list.
func _take_move(moves: Array, unit: int, kind: String) -> Dictionary:
	for i in moves.size():
		if int(moves[i].unit) == unit and moves[i].kind == kind:
			var m: Dictionary = moves[i]
			moves.remove_at(i)
			return m
	return {}

func _float(v: UnitView, text: String, color: Color, delay: float = 0.0, size: int = 20) -> void:
	if instant:
		return
	hud.tags.add_floater(v.id, text, color, delay, size)

func _walk(v: UnitView, path: Array, speed_mult: float) -> float:
	if instant:
		var end: Array = path[-1]
		v.position = TableView.world(Vector2(float(end[0]), float(end[1])), float(end[2]) if end.size() > 2 else v.position.y / TableView.INCH)
		return 0.0
	var length := 0.0
	for i in range(1, path.size()):
		length += Vector2(float(path[i][0]), float(path[i][1])).distance_to(Vector2(float(path[i - 1][0]), float(path[i - 1][1])))
	v.walk(path, WALK_SPEED * speed_mult)
	var trail := Draw.ribbon(Draw.path_points(path, 0.02), 0.12 * TableView.INCH, Color(1, 1, 1, 0.35), false, 0.03)
	overlay.add_child(trail)
	var tw := create_tween()
	tw.tween_interval(length / (WALK_SPEED * speed_mult) + 0.6)
	tw.tween_callback(trail.queue_free)
	return length / (WALK_SPEED * speed_mult)

func _tracers(a: UnitView, t: UnitView) -> void:
	if instant:
		return
	var targets := t.model_points()
	if targets.is_empty():
		targets = [t.global_position]
	var k := 0
	for p in a.model_points():
		var q: Vector3 = targets[k % targets.size()]
		k += 1
		var pts := PackedVector3Array([p + Vector3.UP * 0.75 * TableView.INCH, q + Vector3.UP * 0.65 * TableView.INCH])
		var line := Draw.ribbon(pts, 0.06 * TableView.INCH, Color(1.0, 0.85, 0.4, 0.9), false, 0.0)
		overlay.add_child(line)
		var tw := create_tween()
		tw.tween_interval(0.12 + 0.05 * k)
		tw.tween_callback(line.queue_free)

func _clash(a: UnitView, t: UnitView) -> void:
	if instant:
		return
	a.attack(t.global_position, "melee")
	var mid := (a.global_position + t.global_position) * 0.5
	var ring := Draw.ring(mid, 1.6 * TableView.INCH, 0.18 * TableView.INCH, Color(1.0, 0.6, 0.2, 0.9), 0.05)
	overlay.add_child(ring)
	var tw := create_tween()
	tw.tween_property(ring, "scale", Vector3.ONE * 1.6, 0.6)
	tw.tween_callback(ring.queue_free)

func _after_playback() -> void:
	if st.get("over", false):
		_show_result()
		return
	if not asked.is_empty():
		_show_question()
		return
	var side := int(st.get("active_side", 0))
	if session.is_human(side):
		_start_human_turn()
	else:
		_update_hud()
		session.ack()

func _start_human_turn() -> void:
	if _deploying():
		_drop_selection()
		var dp: Dictionary = st.deploy
		var ids: Array = dp.get("units", [])
		if not ids.has(deploy_sel):
			deploy_sel = int(ids[0]) if not ids.is_empty() else 0
		if not instant:
			var a: Array = dp.get("area", [0, 0, 36, 36])
			var mid := Vector2(float(a[0]) + float(a[2]) * 0.5, float(a[1]) + float(a[3]) * 0.5)
			if dp.get("anywhere", false):
				mid = table.map.size * 0.5
			cam.look_at_point(TableView.world(mid))
		_update_hud()
		_redraw()
		return
	# A unit in the middle of its activation goes on: it stays picked.
	var acting := 0
	for u in st.get("units", []):
		if bool(u.get("acting", false)) and bool(u.get("ready", false)) and int(u.side) == int(st.active_side):
			acting = int(u.id)
	if acting != 0:
		if sel != acting:
			select_unit(acting)
		else:
			_refresh_orders(true)
		return
	if sel != 0:
		var d := unit_data(sel)
		if d.is_empty() or not bool(d.get("ready", false)) or int(d.side) != int(st.active_side):
			_drop_selection()
		else:
			_refresh_orders(true)
	# Hot-seat: the camera swings round behind the side whose turn it is.
	var people := 0
	for s in session.sides():
		if session.is_human(s):
			people += 1
	if people > 1 and not instant:
		cam.turn_to(_yaw_from(_side_home(int(st.active_side), table.map.size), table.map.size))
	# Back to where the units still to act are.
	var on: Array = _ready_ids().filter(func(id): return not bool(unit_data(id).get("removed", false)))
	if not on.is_empty() and not instant:
		var sum := Vector3.ZERO
		for id in on:
			sum += views[id].global_position
		# A third of the way to the table's centre, so the view shows where they can go.
		cam.look_at_point((sum / on.size()).lerp(table.center(), 0.35))
	_update_hud()
	_redraw()

# ── HUD ──────────────────────────────────────────────────────────────────────

func _update_hud() -> void:
	if st.is_empty():
		return
	var side := int(st.get("active_side", 0))
	var human := session.is_human(side)
	var who := session.controller(side)
	var phase := "watching the computer" if who == "computer" else "the other player's turn"
	if st.get("over", false):
		phase = "battle over"
	elif not asked.is_empty():
		side = int(asked.side)
		human = true
		who = "you"
		phase = "answer the question"
	elif session.busy() and human and not playing:
		phase = session.busy_reason()
	elif _deploying() and human:
		phase = "deployment"
	elif _deploying():
		phase = "the computer deploys" if who == "computer" else "the other player deploys"
	elif playing:
		phase = "playing back"
	elif human:
		phase = "pick a fighter" if sel == 0 else "give orders"
	hud.set_turn(int(st.get("round", 0)), int(st.get("rounds", 0)), side, human, phase, who)
	hud.set_score(UI.paint(str(st.get("score_text", ""))), st.get("objectives", []))
	hud.set_panel(UI.paint(str(st.get("panel", ""))))
	var show := hover_unit if hover_unit != 0 else sel
	hud.show_unit(unit_data(show))
	_update_orders_panel()

func _deploying() -> bool:
	return str(st.get("phase", "")) == "deploy" and not (st.get("deploy", {}) as Dictionary).is_empty()

func _my_turn() -> bool:
	return not playing and not ended and asked.is_empty() and not st.is_empty() \
		and not st.get("over", false) and session.is_human(int(st.get("active_side", 0))) and not session.busy()

## What a network session tells the screen: a refused command, the other player deciding,
## a player away or back, the connection lost or back.
func _on_notice(n: Dictionary) -> void:
	match str(n.get("kind", "")):
		"refused":
			errors.append(str(n.error))
			hud.show_banner(str(n.error), Looks.BAD, 1.2)
		"waiting", "presence", "connection":
			var bad: bool = str(n.get("state", "")) in ["lost", "gone"] or (n.kind == "presence" and (n.get("away", []) as Array).has(true))
			hud.show_banner(str(n.get("text", "")), Looks.WARN if bad else UI.ACCENT, 1.6)
			hud.log_line("[color=#%s][i]%s[/i][/color]" % [UI.hex(UI.DIM), str(n.get("text", ""))])
	_hover_key = ""
	_update_hud()
	_redraw()

func _update_orders_panel() -> void:
	if _my_turn() and _deploying():
		_update_deploy_panel()
		return
	if not _my_turn() or sel == 0:
		hud.set_orders([], "")
		hud.show_targets([])
		if _my_turn():
			var h := "Tap one of your fighters that can still act (ringed), or Next." if UI.touch else "Click one of your fighters that can still act (ringed), or press Tab."
			# Fighters who may act but are not on the table (arriving late): a button each.
			var specs: Array = []
			for id in _ready_ids():
				var d := unit_data(id)
				if bool(d.get("removed", false)):
					var uid: int = id
					specs.append(["%s (off the table)" % str(d.get("name", "?")), func(): select_unit(uid)])
			if not specs.is_empty():
				h += "
Arriving: pick one to bring on at your edge."
			hud.set_extra(specs)
			hud.show_orders(true, false, h)
		else:
			hud.set_extra([])
			hud.show_orders(false)
		return
	hud.set_orders(ords.get("orders", []), str(order.get("id", "")))
	var h := UI.paint(str(ords.get("text", "")))
	var specs: Array = []
	var go := false
	if order.is_empty():
		h += "\n" + ("Tap" if UI.touch else "Click") + " the table to move, an enemy to attack, or pick an order."
	else:
		if UI.compact:
			# A phone: the order and what it still needs first, then the chances; the
			# general status line is in the unit panel's header already.
			h = "[b]%s[/b]: %s" % [order.name, _need_words()]
		else:
			h += "\n[b]%s[/b] [color=#%s]%s[/color]" % [order.name, UI.hex(UI.DIM), UI.paint(str(order.get("text", "")))]
			h += "\n" + _need_words()
		go = not command().is_empty()
		# A weapon to fire: one button each, the chosen one pressed.
		if order.has("weapon"):
			for wd in order.weapon.among:
				var wid := str(wd.id)
				specs.append([str(wd.name), func(): pick_weapon(wid), wid == weapon, bool(wd.ok), str(wd.get("why", ""))])
		for ex in order.get("extras", []):
			var xid := str(ex.id)
			specs.append([str(ex.name), func(): _pick_extra(xid), str(extra.get("id", "")) == xid, bool(ex.get("ok", true)), str(ex.get("text", ""))])
		# Doors this move may shut as it goes (2" each): one toggle each.
		if order.has("dest") and dest != null and not move_pre.is_empty():
			var offered: Array = (move_pre.get("doors", []) as Array).duplicate()
			var n_door := 0
			for did in shut_doors:
				offered.append({"id": did, "word": "Shut the door"})
			for dd in offered:
				n_door += 1
				var door_id := str(dd.id)
				var label := "Shut door" if offered.size() == 1 else "Shut door %d" % n_door
				specs.append([label, func(): toggle_shut(door_id), shut_doors.has(door_id), true, str(dd.get("word", "")) + ": part of this move"])
		if not target_pre.is_empty():
			if not bool(target_pre.get("ok", true)):
				h += "\n[color=#%s]%s[/color]" % [UI.hex(Looks.BAD), str(target_pre.get("why", ""))]
			for l in target_pre.get("lines", []):
				h += "\n" + UI.paint(str(l))
		if not move_pre.is_empty() and str(move_pre.get("warn", "")) != "":
			h += "\n[color=#%s]%s[/color]" % [UI.hex(Looks.WARN), str(move_pre.warn)]
		if not move_pre.is_empty() and move_pre.has("why") and str(move_pre.why) != "":
			h += "\n[color=#%s]Not there: %s[/color]" % [UI.hex(Looks.BAD), str(move_pre.why)]
	hud.set_extra(specs)
	hud.show_orders(true, go, h)
	hud.show_targets(_target_rows())

## What the picked order still needs, in words.
func _need_words() -> String:
	var tapc := "Tap" if UI.touch else "Click"
	if order.has("weapon") and weapon == "":
		return "Pick a weapon."
	if order.has("target"):
		var tn: Dictionary = order.target
		if tn.has("per_weapon"):
			if assign.is_empty():
				return "%s enemies to aim each weapon (switch moves a weapon to another target)." % tapc
			return "Go fires every weapon aimed."
		if target == 0:
			var any := false
			for c in cands:
				if c.ok:
					any = true
			if not any:
				return "[color=#%s]Nobody can be picked.[/color]" % UI.hex(Looks.BAD)
			return "%s %s ringed green." % [tapc, "a friend" if str(tn.get("side", "enemy")) == "friend" else "an enemy"]
	if order.has("picks"):
		var pk: Dictionary = order.picks
		return "%s up to %d %s (ringed violet): %d picked." % [tapc, int(pk.get("max", 1)), str(pk.get("word", "units")), picks.size()]
	if order.has("dest") and dest == null:
		if str(order.dest.get("kind", "move")) == "spot":
			return "%s where to come on." % tapc
		return "%s where to go." % tapc
	if not extra.is_empty():
		return "%s targets for %s, then Go." % [tapc, str(extra.name)]
	return "Go to carry it out." if not UI.touch else "Go to carry it out."

## The placement step's panel: what to do, the units waiting (click one, then the table),
## and the step's own buttons.
func _update_deploy_panel() -> void:
	var dp: Dictionary = st.deploy
	hud.set_orders([], "")
	hud.show_targets([])
	var h := UI.paint(str(dp.get("text", "Place a unit.")))
	if not _deploy_check.is_empty() and str(_deploy_check.get("why", "")) != "":
		h += "\n[color=#%s]Not there: %s[/color]" % [UI.hex(Looks.BAD), _deploy_check.why]
	var specs: Array = []
	for id in dp.get("units", []):
		var uid := int(id)
		specs.append([str(unit_data(uid).get("name", "?")), func(): _pick_deploy(uid), uid == deploy_sel])
	for bt in dp.get("buttons", []):
		var c: Dictionary = (bt.cmd as Dictionary).duplicate(true)
		specs.append([str(bt.label), func(): _deploy_cmd(c)])
	hud.set_extra(specs)
	hud.show_orders(true, false, h)

func _pick_deploy(id: int) -> void:
	deploy_sel = id
	_deploy_check = {}
	_hover_key = ""
	_update_hud()
	_redraw()

## Sends a placement command; the packet that comes back shows it. "unit": -1 means the
## unit picked.
func _deploy_cmd(cmd: Dictionary) -> void:
	if int(cmd.get("unit", 0)) == -1:
		cmd["unit"] = deploy_sel
	var res := session.submit(cmd)
	if res.has("error"):
		errors.append(res.error)
		hud.show_banner(res.error, Looks.BAD, 1.0)
		return
	_deploy_check = {}
	_clear_marks()

# ── Orders ───────────────────────────────────────────────────────────────────

func _find_order(id: String) -> Dictionary:
	for o in ords.get("orders", []):
		if str(o.id) == id:
			return o
	return {}

## The order the unit is being given, as the command the session takes, or {} while it
## still needs something.
func command() -> Dictionary:
	if sel == 0 or order.is_empty():
		return {}
	var cmd := {"type": "activate", "unit": sel, "action": str(order.id)}
	if order.has("weapon"):
		if weapon == "":
			return {}
		cmd["weapon"] = weapon
	if order.has("dest"):
		if dest == null:
			if not bool(order.dest.get("optional", false)):
				return {}
		else:
			cmd["dest"] = _point(dest, dest_z)
	if order.has("target"):
		var tn: Dictionary = order.target
		if tn.has("per_weapon"):
			if assign.is_empty():
				if not bool(tn.get("optional", false)):
					return {}
			else:
				cmd["targets"] = assign.duplicate()
		elif target == 0:
			if not bool(tn.get("optional", false)):
				return {}
		else:
			cmd["target"] = target
	if order.has("picks"):
		if picks.size() < int(order.picks.get("min", 1)):
			return {}
		cmd["picks"] = picks.duplicate()
	if not extra.is_empty() and not (extra.chosen as Array).is_empty():
		cmd["spells"] = [{"spell": extra.id, "targets": (extra.chosen as Array).duplicate()}]
	if order.has("dest") and not shut_doors.is_empty():
		cmd["close"] = shut_doors.duplicate()
	return cmd

static func _point(p: Vector2, z: float) -> Array:
	return [p.x, p.y, z] if z >= 0.0 else [p.x, p.y]

func select_unit(id: int) -> void:
	_clear_orders()
	sel = id
	_range_key = ""
	_refresh_orders(false)
	_update_hud()
	_redraw()

func _drop_selection() -> void:
	sel = 0
	ords = {}
	_clear_orders()

## Asks the session again what the selected unit may do (after it acted).
func _refresh_orders(keep: bool) -> void:
	var was := str(order.get("id", "")) if keep else ""
	ords = session.orders(sel) if sel != 0 else {}
	_cand_cache = {}
	_range_key = ""
	if was != "":
		var o := _find_order(was)
		_clear_orders()
		if not o.is_empty() and bool(o.ok):
			_set_order(o)
	else:
		_clear_orders()
	_update_hud()
	_redraw()

func _clear_orders() -> void:
	order = {}
	weapon = ""
	dest = null
	dest_z = -1.0
	shut_doors = []
	target = 0
	assign = {}
	picks = []
	extra = {}
	cands = []
	move_pre = {}
	target_pre = {}

func _set_order(o: Dictionary) -> void:
	order = o
	if o.has("weapon"):
		weapon = str(o.weapon.get("default", ""))
	_refresh_cands()

## Picks an order by its id (a button, a key, a tool). An order that needs nothing is
## carried out at once; the same order again drops it.
func pick_order(id: String) -> void:
	if not _my_turn() or sel == 0:
		return
	if str(order.get("id", "")) == id:
		_cancel()
		return
	var o := _find_order(id)
	if o.is_empty():
		return
	if not bool(o.ok):
		hud.show_banner(str(o.why), Looks.BAD, 1.0)
		return
	var keep_dest: Variant = dest
	var keep_z := dest_z
	_clear_orders()
	_set_order(o)
	if _needs_nothing(o):
		_confirm()
		return
	# Switching between two moves keeps the spot picked, measured again for the new one.
	if o.has("dest") and keep_dest != null:
		_set_dest(keep_dest, keep_z)
	_update_hud()
	_redraw()

static func _needs_nothing(o: Dictionary) -> bool:
	for k in ["dest", "target", "weapon", "picks"]:
		if o.has(k):
			return false
	return (o.get("extras", []) as Array).is_empty()

func pick_weapon(id: String) -> void:
	if order.is_empty() or not order.has("weapon"):
		return
	weapon = id
	target = 0
	target_pre = {}
	_refresh_cands()
	_update_hud()
	_redraw()

## Shuts (or no longer shuts) a door as part of the move being ordered, and measures the
## move again.
func toggle_shut(id: String) -> void:
	if shut_doors.has(id):
		shut_doors.erase(id)
	else:
		shut_doors.append(id)
	if dest != null:
		_set_dest(dest, dest_z)
	_update_hud()
	_redraw()

func _pick_extra(id: String) -> void:
	if str(extra.get("id", "")) == id:
		extra = {}
	else:
		for ex in order.get("extras", []):
			if str(ex.id) == id:
				extra = {"id": id, "name": str(ex.name), "picks": ex.get("picks", {}), "chosen": []}
	_update_hud()
	_redraw()

func _refresh_cands() -> void:
	cands = []
	if order.has("target"):
		cands = _cands_for(str(order.id), weapon)

func _cands_for(action: String, wid: String) -> Array:
	var key := "%s|%s|%s" % [action, wid, str(_shoot_from())]
	if not _cand_cache.has(key):
		var cmd := {"unit": sel, "action": action, "weapon": wid}
		var from := _shoot_from()
		if not from.is_empty():
			cmd["from"] = from
		_cand_cache[key] = session.targets(cmd)
	return _cand_cache[key]

func _cand(id: int, list: Array = cands) -> Dictionary:
	for c in list:
		if int(c.unit) == id:
			return c
	return {}

## Where a shot after moving would be taken from (an order that moves and then shoots).
func _shoot_from() -> Array:
	if not order.is_empty() and order.has("dest") and order.has("target") and dest != null and not move_pre.is_empty():
		var p: Array = move_pre.get("path", [])
		return p[-1] if not p.is_empty() else []
	return []

func _set_dest(p: Vector2, z: float = -1.0) -> void:
	dest = p
	dest_z = z
	var pc := {"unit": sel, "action": str(order.id), "dest": _point(p, z)}
	if not shut_doors.is_empty():
		pc["close"] = shut_doors.duplicate()
	move_pre = session.preview(pc)
	if order.has("target"):
		_refresh_cands()
		_drop_bad_assignments()

## Click on the table at p, on the surface at height z (-1: the one nearest the unit's own).
func click_ground(p: Vector2, z: float = -1.0) -> void:
	if sel == 0:
		return
	if order.is_empty():
		var o := _ground_order(p, z)
		if o.is_empty():
			return
		_set_order(o)
	if not order.has("dest"):
		return
	shut_doors = []
	_set_dest(p, z)
	_update_hud()
	_redraw()

## The move a click on the table picks: the shortest one that gets there (by the longest's
## path), in the pack's order of preference.
func _ground_order(p: Vector2, z: float) -> Dictionary:
	var moves: Array = []
	for id in (ords.get("prefer", {}) as Dictionary).get("ground", []):
		var o := _find_order(str(id))
		if not o.is_empty() and bool(o.ok) and o.has("dest"):
			moves.append(o)
	if moves.is_empty():
		for o in ords.get("orders", []):
			if bool(o.ok) and o.has("dest"):
				moves.append(o)
	if moves.is_empty():
		return {}
	var far: Dictionary = moves[0]
	for o in moves:
		if float(o.dest.get("reach", 0.0)) > float(far.dest.get("reach", 0.0)):
			far = o
	if str(far.dest.get("kind", "move")) == "spot":
		return far
	var pre := session.preview({"unit": sel, "action": str(far.id), "dest": _point(p, z)})
	var need := float(pre.get("inches", 0.0))
	for o in moves:
		if str(o.dest.get("kind", "move")) == "move" and float(o.dest.get("reach", 0.0)) + 1e-3 >= need:
			return o
	return far

func click_enemy(id: int, shift: bool = false) -> void:
	_click_unit(id, shift)

## A click on a unit other than the selected one: a pick for the order (a target, a weapon's
## target, a friend to call, a spell's target), or with no order the first order that can
## take it.
func _click_unit(id: int, shift: bool) -> void:
	if not extra.is_empty() and _extra_click(id):
		return
	if not order.is_empty() and order.has("picks"):
		var among: Array = order.picks.get("among", [])
		if among.has(id):
			if picks.has(id):
				picks.erase(id)
			elif picks.size() < int(order.picks.get("max", 1)):
				picks.append(id)
			_update_hud()
			_redraw()
			return
	var u := unit_data(id)
	var friend := not u.is_empty() and int(u.side) == int(unit_data(sel).get("side", -1))
	if order.is_empty() or not order.has("target"):
		if not order.is_empty() and order.has("dest") and dest == null and not friend:
			return
		var o := _unit_order(id, friend)
		if o.is_empty():
			if not friend:
				hud.show_banner("Nothing reaches it", Looks.BAD, 0.6)
			return
		_clear_orders()
		_set_order(o)
	var c := _cand(id)
	if c.is_empty():
		return
	if not bool(c.ok):
		hud.show_banner(str(c.get("why", "Not that one")), Looks.BAD, 0.8)
		return
	if order.target.has("per_weapon"):
		aim_at(id, shift)
	else:
		target = id
		target_pre = session.preview(_target_cmd(id))
	_update_hud()
	_redraw()

func _target_cmd(id: int) -> Dictionary:
	var cmd := {"unit": sel, "action": str(order.id), "target": id}
	if weapon != "":
		cmd["weapon"] = weapon
	if dest != null:
		cmd["dest"] = _point(dest, dest_z)
	return cmd

## The first order that can take this unit as its target, in the pack's preference.
func _unit_order(id: int, friend: bool) -> Dictionary:
	var pref: Array = (ords.get("prefer", {}) as Dictionary).get("friend" if friend else "enemy", [])
	var list: Array = []
	for p in pref:
		list.append(_find_order(str(p)))
	if list.is_empty():
		list = ords.get("orders", [])
	for o in list:
		if o.is_empty() or not bool(o.ok) or not o.has("target"):
			continue
		if str(o.target.get("side", "enemy")) != ("friend" if friend else "enemy"):
			continue
		var wid := str((o.get("weapon", {}) as Dictionary).get("default", ""))
		if o.has("weapon"):
			# Any weapon that reaches it will do: the first.
			for wd in o.weapon.among:
				if bool(wd.ok) and bool(_cand(id, _cands_for(str(o.id), str(wd.id))).get("ok", false)):
					wid = str(wd.id)
					break
		if bool(_cand(id, _cands_for(str(o.id), wid)).get("ok", false)):
			var pick: Dictionary = o.duplicate(true)
			if o.has("weapon"):
				pick.weapon["default"] = wid
			return pick
	return {}

func _extra_click(id: int) -> bool:
	var among: Array = (extra.get("picks", {}) as Dictionary).get("among", [])
	if not among.has(id):
		return false
	var ch: Array = extra.chosen
	if ch.has(id):
		ch.erase(id)
	elif ch.size() < int(extra.picks.get("max", 1)):
		ch.append(id)
	else:
		return false
	_update_hud()
	_redraw()
	return true

## Point every weapon that can reach this enemy at it. With `second`, only weapons that
## have nothing to shoot at yet, so the fire splits.
func aim_at(id: int, second: bool = false) -> void:
	var c := _cand(id)
	var ws: Array = c.get("weapons", [])
	if ws.is_empty():
		hud.show_banner("No weapon reaches it", Looks.BAD, 0.6)
		return
	for w in ws:
		if not second or not assign.has(w):
			assign[w] = id
	_limit_targets(id)

## No more distinct targets than the order allows: drop the oldest other one.
func _limit_targets(keep: int) -> void:
	var most := int(order.target.get("max_targets", 99))
	var distinct: Array = []
	for w in assign:
		if not distinct.has(assign[w]):
			distinct.append(assign[w])
	while distinct.size() > most:
		var drop: int = distinct[0] if distinct[0] != keep else distinct[1]
		for w in assign.keys():
			if assign[w] == drop:
				assign.erase(w)
		distinct.erase(drop)

func _drop_bad_assignments() -> void:
	for w in assign.keys():
		if not (_cand(int(assign[w])).get("weapons", []) as Array).has(w):
			assign.erase(w)

func _cycle_weapon(w: String) -> void:
	var options: Array = [0]
	for c in cands:
		if (c.get("weapons", []) as Array).has(w):
			options.append(int(c.unit))
	var cur: int = assign.get(w, 0)
	var i := options.find(cur)
	i = (i + 1) % options.size()
	if options[i] == 0:
		assign.erase(w)
	else:
		assign[w] = options[i]
		_limit_targets(options[i])
	_update_hud()
	_redraw()

## Per-weapon aiming: one row per weapon, with where it is aimed and the odds.
func _target_rows() -> Array:
	if order.is_empty() or not order.has("target") or not order.target.has("per_weapon"):
		return []
	var rows: Array = []
	for w in order.target.per_weapon:
		var wid := str(w.id)
		var tid: int = assign.get(wid, 0)
		var options := 0
		for c in cands:
			if (c.get("weapons", []) as Array).has(wid):
				options += 1
		var text := ""
		var count := "%d× " % int(w.count) if int(w.get("count", 1)) > 1 else ""
		if tid == 0:
			text = "%s%s → [color=#%s]%s[/color]" % [count, w.name, UI.hex(UI.DIM), "nothing in reach" if options == 0 else "not aimed"]
		else:
			var c := _cand(tid)
			var odds := str((c.get("odds", {}) as Dictionary).get(wid, ""))
			text = "%s%s → [color=#%s][b]%s[/b][/color]%s" % [count, w.name, UI.hex(Looks.BAD), str(unit_data(tid).get("name", "?")), ("  " + UI.paint(odds)) if odds != "" else ""]
		rows.append({"weapon": wid, "text": text, "can_cycle": options > 0})
	return rows

func _cancel() -> void:
	if not _my_turn():
		return
	if not extra.is_empty():
		extra = {}
	elif target != 0:
		target = 0
		target_pre = {}
	elif not assign.is_empty():
		assign = {}
	elif not picks.is_empty():
		picks = []
	elif dest != null:
		dest = null
		move_pre = {}
		_refresh_cands()
	elif not order.is_empty():
		_clear_orders()
	elif sel != 0 and not bool(unit_data(sel).get("acting", false)):
		_drop_selection()
	_update_hud()
	_redraw()

func _confirm() -> void:
	if not _my_turn():
		return
	var cmd := command()
	if cmd.is_empty():
		return
	var res := session.submit(cmd)
	if res.has("error"):
		errors.append(res.error)
		hud.show_banner(res.error, Looks.BAD, 1.0)
		return
	_clear_orders()
	_clear_marks()
	_update_hud()

func _ready_ids() -> Array:
	var out: Array = []
	if _deploying():
		return out
	for u in st.get("units", []):
		if int(u.side) == int(st.get("active_side", 0)) and bool(u.get("ready", false)):
			out.append(int(u.id))
	return out

func _next_unit() -> void:
	var ids := _ready_ids()
	if ids.is_empty():
		return
	if sel != 0 and bool(unit_data(sel).get("acting", false)):
		return
	var i := ids.find(sel)
	select_unit(ids[(i + 1) % ids.size()])
	var v: UnitView = views.get(sel)
	if v != null:
		cam.look_at_point(v.global_position)

# ── Questions ────────────────────────────────────────────────────────────────

func _on_question(q: Dictionary) -> void:
	asked = q
	hud.show_tooltip("", Vector2.ZERO)
	if not playing:
		_show_question()
	_update_hud()

func _show_question() -> void:
	# The camera goes to the fighter the question is about.
	var about := int(asked.get("unit", 0))
	if views.has(about) and views[about].visible and not instant:
		cam.look_at_point(views[about].global_position, minf(cam.distance, 16.0))
	var opts: Array = []
	for o in asked.get("options", []):
		var label := str(o.label)
		var k := str(o.get("key", ""))
		if k != "" and not UI.touch:
			label += " [%s]" % k.to_upper()
		opts.append([label, o.value])
	hud.ask(UI.paint(str(asked.get("text", ""))), opts)

## Answers what is asked with the option of this key ("y" / "n"), or the first (tools).
func answer_key(k: String) -> void:
	for o in asked.get("options", []):
		if str(o.get("key", "")) == k:
			_answer(o.value)
			return
	if not (asked.get("options", []) as Array).is_empty():
		_answer(asked.options[0].value)

## Answers whatever is asked (tools): yes takes the first option, no the last.
func answer_any(yes: bool, _n: int = 0) -> void:
	var opts: Array = asked.get("options", [])
	if opts.is_empty():
		return
	_answer(opts[0].value if yes else opts[-1].value)

func _answer(v: Variant) -> void:
	if asked.is_empty():
		return
	var q := asked
	asked = {}
	hud.close_question()
	_clear_marks()
	var res := session.submit({"type": "answer", "id": q.get("id"), "value": v})
	if res.has("error"):
		errors.append(res.error)
	_update_hud()

# ── Hover ────────────────────────────────────────────────────────────────────

func _update_hover() -> void:
	var mp: Vector2 = fake_mouse if fake_mouse != null else (touch_at if touch_at != null else get_viewport().get_mouse_position())
	var over_ui := fake_mouse == null and touch_at == null and _mouse_over_ui()
	var hit := {} if over_ui else cam.pick(mp, TableView.LAYER_UNITS)
	var hu := 0
	if not hit.is_empty() and hit.collider.has_meta("unit"):
		hu = int(hit.collider.get_meta("unit"))
	var pk: Variant = null
	if not over_ui:
		var r := cam.ray(mp)
		pk = table.pick_surface(r[0], r[1])
	var hp: Variant = pk.p if pk != null else null
	var hz: float = float(pk.z) if pk != null else 0.0
	var key := "%d|%s|%.1f|%s|%s|%s|%s|%d" % [hu, str(hp.snapped(Vector2(0.2, 0.2))) if hp != null else "-", hz, sel, str(order.get("id", "")), str(dest), weapon, target]
	if key == _hover_key:
		return
	_hover_key = key
	if hu != hover_unit:
		hover_unit = hu
		_update_hud()
	hover_point = hp
	hover_z = hz
	_hover_preview()
	_redraw()
	_tooltip(mp)

func _mouse_over_ui() -> bool:
	var c := get_viewport().gui_get_hovered_control()
	return c != null and c != hud and not (c is UnitTags) and c.get_parent() != hud.tags

## The way a move would go, under the mouse, before a destination is picked.
func _hover_preview() -> void:
	if not _my_turn() or sel == 0 or dest != null:
		return
	if hover_unit != 0 or hover_point == null:
		if order.is_empty() or order.has("dest"):
			move_pre = {}
		return
	var o := order
	if o.is_empty():
		o = _ground_order(hover_point, hover_z)
	if o.is_empty() or not o.has("dest"):
		move_pre = {}
		return
	move_pre = session.preview({"unit": sel, "action": str(o.id), "dest": [hover_point.x, hover_point.y, hover_z]})
	move_pre["action"] = str(o.id)
	move_pre["fast"] = _is_fast(o)

## Is this the longer of the unit's moves (shaded amber)?
func _is_fast(o: Dictionary) -> bool:
	var least := INF
	for x in ords.get("orders", []):
		if bool(x.ok) and x.has("dest") and str(x.dest.get("kind", "move")) == "move":
			least = minf(least, float(x.dest.get("reach", 0.0)))
	return o.has("dest") and float(o.dest.get("reach", 0.0)) > least + 1e-3

func _tooltip(mp: Vector2) -> void:
	if hover_unit == 0 or ended or not asked.is_empty():
		hud.show_tooltip("", mp)
		return
	var u := unit_data(hover_unit)
	if u.is_empty():
		hud.show_tooltip("", mp)
		return
	var t := UI.paint(str(u.get("tip", u.get("name", ""))))
	if _my_turn() and sel != 0 and hover_unit != sel:
		var c := {}
		if not order.is_empty() and order.has("target"):
			c = _cand(hover_unit)
		elif order.is_empty():
			var friend := int(u.side) == int(unit_data(sel).get("side", -1))
			var o := _unit_order(hover_unit, friend)
			if not o.is_empty():
				c = _cand(hover_unit, _cands_for(str(o.id), str((o.get("weapon", {}) as Dictionary).get("default", ""))))
				if not c.is_empty():
					t += "\n[color=#%s]%s:[/color]" % [UI.hex(UI.ACCENT), str(o.name)]
		if not c.is_empty():
			t += "\n" + UI.paint(str(c.get("tip", c.get("why", ""))))
	hud.show_tooltip(t, mp)

# ── Input ────────────────────────────────────────────────────────────────────

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_touch(event)
		return
	# A touch screen also sends a mouse click for each touch: the touch itself is used.
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		touch_at = null
	if event.is_action_pressed("playback_fast"):
		speed_i = (speed_i + 1) % SPEEDS.size()
		return
	if event.is_action_pressed("toggle_log"):
		hud.toggle_log()
		return
	if event.is_action_pressed("level_down"):
		_step_level(-1)
		return
	if event.is_action_pressed("level_up"):
		_step_level(1)
		return
	if ended and looking and event.is_action_pressed("cancel"):
		_back_to_result()
		return
	if not asked.is_empty() and not playing:
		if event.is_action_pressed("answer_yes"):
			answer_key("y")
		elif event.is_action_pressed("answer_no"):
			answer_key("n")
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_click(event.shift_pressed)
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_cancel()
		return
	if not _my_turn():
		return
	if event.is_action_pressed("confirm"):
		_confirm()
	elif event.is_action_pressed("cancel"):
		_cancel()
	elif event.is_action_pressed("next_unit"):
		_next_unit()
	elif event is InputEventKey and event.pressed and not event.echo and event.keycode >= KEY_1 and event.keycode <= KEY_9:
		var i: int = event.keycode - KEY_1
		var os: Array = ords.get("orders", [])
		if i < os.size():
			pick_order(str(os[i].id))

## Fingers: a short touch that stays put is a click where it lands; one held still shows
## what hovering there shows (the tooltip); drags and two fingers are the camera's.
func _touch(event: InputEvent) -> void:
	var now := Time.get_ticks_msec()
	if event is InputEventScreenTouch:
		if event.pressed:
			var multi := not _fingers.is_empty()
			for k in _fingers:
				_fingers[k].multi = true
			_fingers[event.index] = {"at": event.position, "t": now, "f": Engine.get_process_frames(), "moved": false, "multi": multi}
			touch_at = event.position
			return
		var f: Dictionary = _fingers.get(event.index, {})
		_fingers.erase(event.index)
		if _held:
			_held = false
			hud.show_tooltip("", Vector2.ZERO)
			return
		# Short in time, or over within two frames however slow they are (a slow device).
		var frames := Engine.get_process_frames() - int(f.get("f", 0))
		if f.is_empty() or f.moved or f.multi or (now - int(f.t) > TAP_MS and frames > 2):
			return
		tap(event.position)
	elif event is InputEventScreenDrag:
		var f: Dictionary = _fingers.get(event.index, {})
		if not f.is_empty() and event.position.distance_to(f.at) > TAP_SLOP:
			f.moved = true
			if _held:
				_held = false
				hud.show_tooltip("", Vector2.ZERO)

## A tap at a screen position: the hover there, then a click.
func tap(at: Vector2) -> void:
	taps += 1
	touch_at = at
	_hover_key = ""
	if not playing and not ended:
		_update_hover()
	if ended and looking:
		return
	if not asked.is_empty():
		return
	_click(false)

## A finger held still long enough: what the mouse would show hovering there.
func _check_hold() -> void:
	if _held or _fingers.size() != 1:
		return
	var f: Dictionary = _fingers.values()[0]
	if f.moved or f.multi or Time.get_ticks_msec() - int(f.t) < HOLD_MS or Engine.get_process_frames() - int(f.f) < 3:
		return
	_held = true
	holds += 1
	touch_at = f.at
	_hover_key = ""
	_update_hover()
	if hover_unit == 0:
		hud.show_tooltip("", Vector2.ZERO)

func _click(shift: bool) -> void:
	_hover_key = ""
	_update_hover()
	if not _my_turn():
		return
	if _deploying():
		_deploy_click()
		return
	if hover_unit != 0:
		var u := unit_data(hover_unit)
		var mine := int(u.side) == int(st.active_side)
		var acting := sel != 0 and bool(unit_data(sel).get("acting", false))
		var wants_friend: bool = not order.is_empty() and ((order.has("target") and str(order.target.get("side", "")) == "friend") or order.has("picks")) or not extra.is_empty()
		if mine and hover_unit != sel and not wants_friend and not acting and bool(u.get("ready", false)):
			select_unit(hover_unit)
			return
		if sel != 0 and hover_unit != sel:
			_click_unit(hover_unit, shift)
		return
	if sel != 0 and hover_point != null:
		click_ground(hover_point, hover_z)

## A click while placing: the picked unit where the mouse is; a click on one of the units
## waiting picks it.
func _deploy_click() -> void:
	var dp: Dictionary = st.deploy
	if hover_unit != 0 and (dp.get("units", []) as Array).has(hover_unit):
		_pick_deploy(hover_unit)
		return
	if hover_point == null:
		return
	# A step that places something other than a unit (an objective) says what a click sends.
	if dp.has("click"):
		var c: Dictionary = (dp.click as Dictionary).duplicate(true)
		c["at"] = [hover_point.x, hover_point.y, hover_z]
		_deploy_cmd(c)
	elif deploy_sel != 0:
		_deploy_cmd({"type": "deploy", "unit": deploy_sel, "at": [hover_point.x, hover_point.y, hover_z]})

## Places as a person would through this screen (the smoke and screenshot tools): the
## computer's suggestion for this step, made by clicking and pressing the same buttons.
func deploy_as_suggested() -> String:
	var c := session.suggest()
	match str(c.get("type", "")):
		"deploy":
			_pick_deploy(int(c.unit))
			var at: Array = c.at
			hover_point = Vector2(float(at[0]), float(at[1]))
			hover_z = float(at[2]) if at.size() > 2 else float(c.get("z", -1.0))
			hover_unit = 0
			_deploy_click()
		"":
			return ""
		_:
			_deploy_cmd(c)
	return str(c.type)

# ── Marks on the table ───────────────────────────────────────────────────────

func _clear_marks() -> void:
	for c in overlay.get_children():
		if c.has_meta("mark"):
			c.queue_free()
	range_mm.visible = false
	for v in views.values():
		v.set_ring("")

func _mark(n: Node3D) -> void:
	n.set_meta("mark", true)
	# Words on the table keep their size to the eye: a phone's short canvas makes them bigger.
	if n is Label3D:
		(n as Label3D).pixel_size *= label_scale()
	overlay.add_child(n)

## How much bigger words on the table are drawn than on a 720-unit-high canvas.
func label_scale() -> float:
	var h := get_viewport().get_visible_rect().size.y
	return clampf(720.0 / maxf(1.0, h), 1.0, 2.0)

func _redraw() -> void:
	_clear_marks()
	_update_cut()
	if not _my_turn():
		return
	if _deploying():
		_redraw_deploy()
		return
	for id in _ready_ids():
		views[id].set_ring("active")
	if hover_unit != 0 and views.has(hover_unit):
		views[hover_unit].set_ring("hover")
	if sel == 0 or not views.has(sel):
		return
	var sv: UnitView = views[sel]
	sv.set_ring("selected")
	var I := TableView.INCH
	# Where the unit could get to, before a destination is picked.
	if dest == null and (order.is_empty() or (order.has("dest") and str(order.dest.get("kind", "move")) == "move")):
		_show_range()
	if order.has("dest") and str(order.dest.get("kind", "")) == "spot" and move_pre.has("area"):
		_mark(_rect_outline(move_pre.area, 0.0, Color(0.45, 1.0, 0.55, 0.9)))
	# Which level the mouse is on: a ring there, and a line down to the table from up high.
	if (order.is_empty() or order.has("dest")) and hover_unit == 0 and hover_point != null and dest == null:
		var hp := TableView.world(hover_point, hover_z)
		var good := not move_pre.has("ok") or bool(move_pre.ok)
		_mark(Draw.ring(hp, 0.35 * I, 0.07 * I, Color(1, 1, 1, 0.8) if good else Looks.BAD, 0.04, true))
		if hover_z > 0.2:
			_mark(Draw.pole(TableView.world(hover_point, 0.0), hp, 0.05 * I, Color(1, 1, 1, 0.45)))
			# The path's own tag says the height at its end; this label is for no path.
			if move_pre.is_empty() or not move_pre.has("path"):
				_mark(Draw.label("%.0f\" up" % hover_z, hp + Vector3(0, 0.6 * I, 0), Color(1, 1, 1, 0.9), 18))
	# The path: hovered, or locked in.
	if not move_pre.is_empty() and move_pre.has("path"):
		_draw_path(move_pre)
	# Targets: candidates ringed, the chosen ones red with a line from the unit.
	if not order.is_empty() and order.has("target"):
		var from := _shoot_from()
		var fp := sv.global_position if from.is_empty() else TableView.world(Vector2(float(from[0]), float(from[1])), float(from[2]) if from.size() > 2 else 0.0)
		if order.has("weapon"):
			for wd in order.weapon.among:
				if str(wd.id) == weapon and float(wd.get("range", 0.0)) > 0.0:
					_mark(Draw.dashed_ring(fp, (float(wd.range) + 0.5) * I, 0.08 * I, Color(1, 0.85, 0.5, 0.5), maxi(24, int(wd.range) * 3), 0.04))
		var chosen: Array = assign.values()
		if target != 0:
			chosen.append(target)
		var first := target if target != 0 else (int(chosen[0]) if not chosen.is_empty() else 0)
		for c in cands:
			var id := int(c.unit)
			if not views.has(id):
				continue
			if chosen.has(id):
				views[id].set_ring("target" if id == first else "target2")
				_mark(Draw.ribbon(PackedVector3Array([fp, views[id].global_position]), 0.08 * I, Color(1, 0.35, 0.3, 0.85) if id == first else Color(1, 0.55, 0.85, 0.85), false, 0.06, true))
			elif id != hover_unit:
				views[id].set_ring("can_charge" if bool(c.ok) else "no_charge")
		if not target_pre.is_empty() and (target_pre.get("path", []) as Array).size() >= 2:
			_mark(Draw.ribbon(Draw.path_points(target_pre.path), 0.22 * I, Color(1.0, 0.6, 0.2, 0.95), false, 0.05, true))
	# Picks (friends to call) and an extra's targets: violet.
	var pick_among: Array = []
	var pick_on: Array = []
	if not order.is_empty() and order.has("picks"):
		pick_among = order.picks.get("among", [])
		pick_on = picks
	elif not extra.is_empty():
		pick_among = (extra.get("picks", {}) as Dictionary).get("among", [])
		pick_on = extra.chosen
	for id in pick_among:
		if views.has(int(id)) and int(id) != sel:
			views[int(id)].set_ring("spell_on" if pick_on.has(int(id)) else "spell")

## A move's way: green within the shorter move, amber within the longer; the rest of the
## way it can't make red; each climb, drop and jump labelled; its length at the end.
func _draw_path(pre: Dictionary) -> void:
	var I := TableView.INCH
	var col := Looks.WARN if bool(pre.get("fast", false)) else Looks.GOOD
	if dest != null and not order.is_empty():
		col = Looks.WARN if _is_fast(order) else Looks.GOOD
	var path: Array = pre.path
	if path.is_empty():
		return
	if path.size() >= 2:
		_mark(Draw.ribbon(Draw.path_points(path), 0.22 * I, Color(col.r, col.g, col.b, 0.95), false, 0.05, true))
	var full: Array = pre.get("full", [])
	if not bool(pre.get("reached", true)) and full.size() >= 2:
		var rest: Array = [path[-1]]
		var walked := 0.0
		var cut := float(pre.get("inches", 0.0))
		for i in range(1, full.size()):
			walked += Vector2(float(full[i][0]), float(full[i][1])).distance_to(Vector2(float(full[i - 1][0]), float(full[i - 1][1])))
			if walked > cut + 0.01:
				rest.append(full[i])
		if rest.size() >= 2:
			_mark(Draw.ribbon(Draw.path_points(rest), 0.14 * I, Color(1, 0.3, 0.25, 0.7), false, 0.045, true))
	var end: Array = path[-1]
	var endp := TableView.world(Vector2(float(end[0]), float(end[1])), float(end[2]) if end.size() > 2 else 0.0)
	_mark(Draw.ring(endp, 0.55 * I, 0.12 * I, Color(col.r, col.g, col.b, 0.95), 0.05, true))
	# Steps stacked in one spot (a ladder up several storeys) share one label at the top: the
	# first step's words and how many there are.
	var steps: Array = pre.get("steps", [])
	var k := 0
	while k < steps.size():
		var stp: Dictionary = steps[k]
		var at: Array = stp.at
		var here := Vector2(float(at[0]), float(at[1]))
		var top := maxf(float(stp.get("z", 0.0)), float(stp.get("to_z", 0.0)))
		var n := 1
		while k + n < steps.size():
			var nx: Dictionary = steps[k + n]
			var nat: Array = nx.at
			if str(nx.get("kind", "")) != str(stp.get("kind", "")) or Vector2(float(nat[0]), float(nat[1])).distance_to(here) > 1.0:
				break
			top = maxf(top, maxf(float(nx.get("z", 0.0)), float(nx.get("to_z", 0.0))))
			n += 1
		var word := str(stp.get("word", stp.get("kind", "")))
		if n > 1:
			word += " ×%d" % n
		_mark(Draw.label(word, TableView.world(here, top) + Vector3(0, 0.5 * I, 0), Color(0.85, 0.9, 1.0), 20))
		k += n
	var tag := Label3D.new()
	tag.text = str(pre.get("word", "%.1f\"" % float(pre.get("inches", 0.0))))
	var end_z := float(end[2]) if end.size() > 2 else 0.0
	if end_z > 0.2:
		tag.text += "  (%.0f\" up)" % end_z
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.fixed_size = true
	tag.pixel_size = 0.00085
	tag.font_size = 26
	tag.outline_size = 10
	tag.modulate = col.lightened(0.3)
	tag.no_depth_test = true
	tag.render_priority = 6
	tag.outline_render_priority = 5
	tag.position = endp + Vector3(0, 1.8 * I, 0)
	_mark(tag)

## How far the selected unit can go, shaded on whatever level each spot is: green within
## the shorter of its moves, amber within the longer. One small square per reachable spot.
func _show_range() -> void:
	var moves: Array = []
	for o in ords.get("orders", []):
		if bool(o.ok) and o.has("dest") and str(o.dest.get("kind", "move")) == "move":
			moves.append(o)
	if not order.is_empty():
		moves = [order] if order.has("dest") else []
	if moves.is_empty():
		return
	var far: Dictionary = moves[0]
	var near := float(moves[0].dest.reach)
	for o in moves:
		if float(o.dest.reach) > float(far.dest.reach):
			far = o
		near = minf(near, float(o.dest.reach))
	var d := unit_data(sel)
	var key := "%d|%s|%s|%s|%s|%d" % [sel, str(d.get("pos")), str(d.get("z", 0.0)), str(far.id), str(near), level_i]
	if key != _range_key:
		_range_key = key
		var mr := session.move_range(sel, str(far.id))
		if mr.is_empty():
			return
		var reach := float(mr.get("reach", far.dest.reach))
		# Spots on levels the level control has cut away are not shaded (they would float).
		var cut_at: float = level_options[level_i]
		var spots: Array = (mr.get("spots", []) as Array).filter(func(sp): return float(sp[3]) <= reach and float(sp[2]) < cut_at - 0.05)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var pm := PlaneMesh.new()
		pm.size = Vector2(TTFlatSpace.CELL, TTFlatSpace.CELL) * TableView.INCH * 0.96
		mm.mesh = pm
		mm.instance_count = spots.size()
		for k in spots.size():
			var sp: Array = spots[k]
			mm.set_instance_transform(k, Transform3D(Basis(), TableView.world(Vector2(float(sp[0]), float(sp[1])), float(sp[2]) + 0.04)))
			mm.set_instance_color(k, Color(0.35, 0.95, 0.45, 0.32) if float(sp[3]) <= near + 1e-3 else Color(1.0, 0.75, 0.25, 0.22))
		range_mm.multimesh = mm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.vertex_color_use_as_albedo = true
		range_mm.material_override = m
	range_mm.visible = true

## Placing units: where they may go, and whether the spot under the mouse will do (with
## the reason when not).
func _redraw_deploy() -> void:
	var dp: Dictionary = st.deploy
	var I := TableView.INCH
	var side := int(dp.get("side", 0))
	for z in dp.get("zones", []):
		var mine := int(z.side) == side
		var col: Color = Looks.SIDE_COLORS[int(z.side) % Looks.SIDE_COLORS.size()]
		col.a = 0.9 if mine else 0.35
		for r in z.get("rects", []):
			_mark(_rect_outline(r, 0.0, col.lightened(0.35) if mine else col))
		var circ: Array = z.get("circle", [])
		if not circ.is_empty():
			_mark(Draw.ring(TableView.world(Vector2(float(circ[0]), float(circ[1]))), float(circ[2]) * I, 0.12 * I, col, 0.05, true))
	# This step's own area (grown by how far it may stand outside it), a spot to stay near,
	# and rings to keep out of.
	if dp.has("area") and not bool(dp.get("anywhere", false)) and not dp.has("click"):
		_mark(_rect_outline(dp.area, float(dp.get("margin", 0.0)), Color(0.45, 1.0, 0.55, 0.9)))
	if dp.get("near") is Array:
		_mark(Draw.ring(TableView.world(Vector2(float(dp.near[0]), float(dp.near[1]))), (float(dp.get("near_in", 0.0)) + 0.5) * I, 0.08 * I, Color(0.45, 1.0, 0.55, 0.85), 0.05, true))
	for rg in dp.get("rings", []):
		_mark(Draw.dashed_ring(TableView.world(Vector2(float(rg[0]), float(rg[1]))), float(rg[2]) * I, 0.06 * I, Color(1.0, 0.4, 0.3, 0.55), 48, 0.05))
	for id in dp.get("away_from", []):
		var e := unit_data(int(id))
		if not e.is_empty() and not e.removed:
			_mark(Draw.dashed_ring(TableView.world(Vector2(float(e.pos[0]), float(e.pos[1])), float(e.get("z", 0.0))), (float(dp.get("away_in", 0.0)) + 1.0) * I, 0.07 * I, Color(1.0, 0.4, 0.3, 0.7), 48, 0.05))
	for id in dp.get("units", []):
		if views.has(int(id)) and views[int(id)].visible:
			views[int(id)].set_ring("selected" if int(id) == deploy_sel else "active")
	if hover_point == null or hover_unit != 0:
		return
	var key := "%d|%s|%.1f" % [deploy_sel, str(hover_point.snapped(Vector2(0.1, 0.1))), hover_z]
	if str(_deploy_check.get("key", "")) != key:
		var why := session.deploy_check(deploy_sel, [hover_point.x, hover_point.y, hover_z])
		_deploy_check = {"key": key, "why": why}
		_update_orders_panel()
	var good: bool = str(_deploy_check.why) == ""
	_mark(Draw.ring(TableView.world(hover_point, hover_z), 0.55 * I, 0.12 * I, Looks.GOOD if good else Looks.BAD, 0.05, true))

## A rectangle [x, y, w, h] of the table, grown by margin inches, as a bright outline.
func _rect_outline(r: Array, margin: float, color: Color) -> MeshInstance3D:
	var a := Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3])).grow(margin)
	var s := table.map.size
	a = a.intersection(Rect2(Vector2.ZERO, s)).grow(-0.1)
	var pts := PackedVector3Array([TableView.world(a.position), TableView.world(Vector2(a.end.x, a.position.y)),
		TableView.world(a.end), TableView.world(Vector2(a.position.x, a.end.y))])
	return Draw.ribbon(pts, 0.14 * TableView.INCH, color, true, 0.05, true)

# ── Levels: what is cut away ─────────────────────────────────────────────────

## The heights the level control cuts at, highest first: everything, then just over each
## level people stand on (roofs, floors, decks 2" up or more; levels within an inch of each
## other are one), down to the ground.
static func level_cuts(t: TTTerrain) -> Array:
	var hs: Array = []
	for sf in t.surfaces:
		var h := snappedf(float(sf.h), 0.5)
		if h >= 2.0 and not hs.has(h) and sf.kind != "slope":
			hs.append(h)
	hs.sort()
	hs.reverse()
	var kept: Array = []
	for h in hs:
		if kept.is_empty() or float(kept[-1]) - h > 1.0:
			kept.append(h)
	var out: Array = [1000.0]
	for h in kept.slice(1) if kept.size() > 1 else []:
		out.append(h + 1.0)
	if not kept.is_empty():
		out.append(1.0)
	return out

func _cycle_levels() -> void:
	level_i = (level_i + 1) % level_options.size()
	_levels_changed()

## One level lower (step -1) or higher (+1), stopping at the ground and at everything.
func _step_level(step: int) -> void:
	var i := clampi(level_i - step, 0, level_options.size() - 1)
	if i == level_i:
		return
	level_i = i
	_levels_changed()

func _levels_changed() -> void:
	_show_levels()
	_hover_key = ""
	_range_key = ""
	_redraw()

func _show_levels() -> void:
	var h: float = level_options[level_i]
	hud.set_levels("Levels: all" if h >= 999.0 else ("Levels: ground" if h <= 1.0 else "Levels: up to %d\"" % roundi(h - 1.0)), level_options.size())
	_update_cut()

## Cuts the table away where it hides the unit being ordered or what it aims at (roofs,
## floors and decks over it, and taller pieces between it and the camera), and above the
## level the level control is set to. Picking goes through what is cut away.
func _update_cut() -> void:
	var c := {}
	var manual: float = level_options[level_i]
	var cam_p: Vector3 = cam.camera.global_position / TableView.INCH if cam != null and cam.camera != null else Vector3.ZERO
	var eye := Vector3(cam_p.x, cam_p.z, cam_p.y)
	var focus: Array = []
	for id in _focus_units():
		var u := unit_data(id)
		if not u.is_empty() and not u.removed:
			focus.append(Vector3(float(u.pos[0]), float(u.pos[1]), float(u.get("z", 0.0))))
	for p in table.map.pieces:
		if not p.solid:
			continue
		var h := manual
		for f in focus:
			if p.height > f.z + 1.0 and _hides(p, f, eye):
				h = minf(h, f.z + 1.1)
		if h < 999.0:
			c[p.index] = h
	# A ladder inside a piece that is cut is cut with it, and so is a door in its wall.
	for p in table.map.pieces:
		if (p.has_trait("ladder") or p.door_id != "") and not c.has(p.index):
			for q in table.map.pieces:
				if c.has(q.index) and q.contains(p.at):
					c[p.index] = c[q.index]
	table.set_cut(c)
	# Units standing at or over a cut, on that piece, would float: they are hidden with it.
	for v in views.values():
		var d: Dictionary = v.data
		if d.is_empty() or d.removed:
			continue
		var at := Vector2(float(d.pos[0]), float(d.pos[1]))
		var z := float(d.get("z", 0.0))
		var hide := z > manual - 0.05
		for q in table.map.pieces:
			if c.has(q.index) and z > float(c[q.index]) - 0.05 and q.contains(at):
				hide = true
		v.set_cut_hidden(hide)

func _focus_units() -> Array:
	var out: Array = []
	for id in [sel, hover_unit, target]:
		if int(id) != 0 and not out.has(int(id)):
			out.append(int(id))
	for id in assign.values():
		if not out.has(int(id)):
			out.append(int(id))
	return out

## Does the piece stand over the point, or between it and the camera's eye?
static func _hides(p: TableMap.Piece, f: Vector3, eye: Vector3) -> bool:
	var at := Vector2(f.x, f.y)
	if p.contains(at):
		return true
	for span in TTTerrain._spans(Vector2(eye.x, eye.y), at, p.poly):
		var z0 := lerpf(eye.z, f.z + 1.0, span[0])
		var z1 := lerpf(eye.z, f.z + 1.0, span[1])
		if minf(z0, z1) < p.height:
			return true
	return false

# ── The end ──────────────────────────────────────────────────────────────────

func _show_result() -> void:
	if ended:
		return
	ended = true
	# Nothing is focused any more: whatever was cut away for it comes back.
	sel = 0
	hover_unit = 0
	_clear_orders()
	_clear_marks()
	_update_cut()
	hud.show_tooltip("", Vector2.ZERO)
	var t := UI.paint(str(st.get("result", "The battle is over.")))
	if session.info.has("seed"):
		t += "\n[color=#%s]Seed %d — the same setup and seed replays this battle exactly.[/color]" % [UI.hex(UI.DIM), int(session.info.seed)]
	hud.show_result(t)
	hud.set_turn(int(st.get("round", 0)), int(st.get("rounds", 0)), int(st.get("active_side", 0)), false, "battle over", session.controller(int(st.get("active_side", 0))))

func _back_to_result() -> void:
	looking = false
	hud.result_btn.visible = false
	hud.result_panel.visible = true

## Saves the battle (between activations) to go on later from the menu.
func save_battle() -> String:
	var ls := session as LocalSession
	if ls == null:
		return "this battle can't be saved"
	if playing or not asked.is_empty():
		return "wait for the playback and any question first"
	var why := ls.save_to()
	hud.show_banner("Saved: Continue from the menu" if why == "" else why, UI.ACCENT if why == "" else Looks.BAD, 1.4)
	return why

func _on_result(choice: String) -> void:
	match choice:
		"save":
			save_battle()
			return
		"look":
			hud.result_panel.visible = false
			hud.result_btn.visible = true
			hud.show_banner("Result (right): back to the result" if UI.touch else "Esc or Result: back to the result", UI.DIM, 1.5)
			looking = true
			return
		"result":
			_back_to_result()
			return
		"leave":
			# Mid-battle: ask first. After the end: straight to the menu.
			if not ended and not _leaving:
				_leaving = true
				hud.show_banner("Press Leave again to abandon the battle", Looks.WARN, 1.5)
				get_tree().create_timer(2.5).timeout.connect(func(): _leaving = false)
				return
			finished.emit("menu")
			return
	finished.emit(choice)
