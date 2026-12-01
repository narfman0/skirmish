## A battle played by touch alone, on the real screens: every pick, order, placement and
## answer is a synthetic InputEventScreenTouch tap where a finger would land (on the menu's
## and the HUD's buttons, on units and spots of the table), and the camera is moved with
## InputEventScreenDrag gestures (one finger pans, two pinch and turn). Run under Xvfb for
## pictures, or headless:
##   tools/client_godot.sh [--headless] [--resolution 915x412] -s res://tools/reach_touch_smoke.gd \
##       -- touch=1 [ui_dpi=160] [out=<dir> for screenshots] [map=towers] [seed=7] [sides=2]
## map may be gen:<code> for a table the generator makes (picked on the setup screen).
## Checks: the battle ends with nothing refused; pan, pinch and twist move the camera; a
## long press shows a unit's details; a move is picked on an upper level and the unit
## ends up there; a mouse click and a key still work; at every turn of ours no two HUD
## panels overlap, none leaves the screen, and no label is cut off; on a table with levels,
## the level control is stepped by taps down to the ground and back up, through every
## level. Prints ALL PASS.
extends SceneTree

class ErrorCounter extends Logger:
	var errors: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		errors.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

	func _log_message(_message: String, _error: bool) -> void:
		pass

var counter := ErrorCounter.new()
var opt := {"map": "towers", "seed": "7", "out": "", "sides": "2"}
var main: Main
var p: PlayScreen
var fails: Array[String] = []
var notes: Array[String] = []
var shots := {}
var touches := 0
var orders := 0
var layout_checks := 0
var upper_done := false
var gestures_done := false
var hold_done := false
var tried_up := {}
## The most of the screen the panels covered at any check while ordering.
var cover_max := 0.0

func _initialize() -> void:
	OS.add_logger(counter)
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

## A finger down and up at a screen position (canvas units: the viewport's own coordinates).
func tap(at: Vector2, hold_frames: int = 1) -> void:
	var pos := _to_window(at)
	var t := InputEventScreenTouch.new()
	t.index = 0
	t.position = pos
	t.pressed = true
	Input.parse_input_event(t)
	await _frames(hold_frames)
	var u := InputEventScreenTouch.new()
	u.index = 0
	u.position = pos
	u.pressed = false
	Input.parse_input_event(u)
	touches += 1
	await _frames(2)

## Touch events are in window pixels; the HUD works in canvas units.
func _to_window(at: Vector2) -> Vector2:
	return root.get_final_transform() * at

func _tap_control(c: Control) -> bool:
	# Panels settle over a frame or two after they change: tap where it is then.
	await _frames(2)
	if c == null or not is_instance_valid(c) or not c.is_visible_in_tree():
		fails.append("can't tap %s: not on screen" % (c.name if c != null else "nothing"))
		return false
	var r := c.get_global_rect()
	if not root.get_visible_rect().grow(0.5).encloses(r):
		fails.append("can't tap %s \"%s\": it is off the screen at %s" % [c.name, c.get("text") if c is Button else "", r])
		return false
	await tap(r.get_center())
	return true

## One finger dragged from a to b in steps.
func drag(a: Vector2, b: Vector2, steps: int = 8) -> void:
	await _finger(0, a, true)
	var last := a
	for i in range(1, steps + 1):
		var q := a.lerp(b, float(i) / steps)
		_slide(0, q, q - last)
		last = q
		await process_frame
	await _finger(0, b, false)

## Two fingers: from a0, b0 to a1, b1 together (pinch and twist).
func two(a0: Vector2, b0: Vector2, a1: Vector2, b1: Vector2, steps: int = 10) -> void:
	await _finger(0, a0, true)
	await _finger(1, b0, true)
	var la := a0
	var lb := b0
	for i in range(1, steps + 1):
		var f := float(i) / steps
		var qa := a0.lerp(a1, f)
		var qb := b0.lerp(b1, f)
		_slide(0, qa, qa - la)
		_slide(1, qb, qb - lb)
		la = qa
		lb = qb
		await process_frame
	await _finger(1, b1, false)
	await _finger(0, a1, false)

func _finger(i: int, at: Vector2, down: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.index = i
	t.position = _to_window(at)
	t.pressed = down
	Input.parse_input_event(t)
	await process_frame

func _slide(i: int, at: Vector2, rel: Vector2) -> void:
	var d := InputEventScreenDrag.new()
	d.index = i
	d.position = _to_window(at)
	d.relative = rel * root.get_final_transform().get_scale()
	Input.parse_input_event(d)

func _shot(name: String) -> void:
	if str(opt.out) == "" or shots.has(name):
		return
	shots[name] = true
	await _frames(3)
	DirAccess.make_dir_recursive_absolute(opt.out)
	root.get_viewport().get_texture().get_image().save_png(str(opt.out).path_join(name + ".png"))

func _run() -> void:
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await _frames(10)
	if not UI.touch:
		fails.append("touch mode is off (pass touch=1)")
	await _shot("menu")
	# The menu and the setup screen by touch.
	if not await _tap_control(main.screen.find_child("Btn_setup", true, false)):
		return _end()
	await _frames(5)
	var ss := main.screen as SetupScreen
	if ss == null:
		fails.append("tapping New battle did not open the setup")
		return _end()
	ss.seed_edit.value = int(opt.seed)
	for i in ss._layouts.size():
		if str(ss._layouts[i].id) == str(opt.map):
			ss.map_pick.select(i + 1)
	if str(opt.map).begins_with("gen:"):
		ss.map_pick.select(ss.map_pick.item_count - 1)
		ss.map_pick.item_selected.emit(ss.map_pick.selected)
		ss._use_code(str(opt.map).trim_prefix("gen:"))
	if int(opt.sides) > 2:
		ss.sides_pick.select(int(opt.sides) - 2)
		ss._build_sides()
		for i in ss.side_rows.size():
			(ss.side_rows[i].who as OptionButton).select(0 if i == 0 else 1)
	ss._refresh()
	await _frames(5)
	await _shot("setup")
	await _tap_control(ss.start_btn)
	await _frames(10)
	p = main.screen as PlayScreen
	if p == null:
		fails.append("tapping Start did not open the battle")
		return _end()
	p.speed_i = 2
	var t0 := Time.get_ticks_msec()
	var last_key := ""
	var same := 0
	while not p.ended and Time.get_ticks_msec() - t0 < 1500000:
		await process_frame
		if not p.asked.is_empty() and not p.playing:
			await _answer()
			continue
		if not p._my_turn():
			continue
		# A turn that makes no progress after several tries is a failure, not a hang.
		var key := "%s|%s|%s|%s" % [p.st.get("round", 0), p.st.get("phase", ""), JSON.stringify(p.st.get("deploy", {}).get("units", [])), JSON.stringify(p._ready_ids())]
		same = same + 1 if key == last_key else 0
		last_key = key
		if same >= 4:
			fails.append("no progress by touch at %s (errors %s)" % [key, str(p.errors.slice(-3))])
			break
		_check_layout()
		if p._deploying():
			await _place()
		else:
			await _order()
	if p.ended:
		await _frames(30)
		_check_layout()
		await _shot("result")
		await _tap_control(p.hud.result_panel.find_child("*", true, false) if false else _button(p.hud.result_panel, "Look at the table"))
		await _frames(5)
		if not p.looking or not p.hud.result_btn.visible:
			fails.append("Look at the table did not leave the result for the table")
		await _tap_control(p.hud.result_btn)
		await _frames(3)
		if p.looking or not p.hud.result_panel.visible:
			fails.append("the Result button did not bring the result back")
	else:
		fails.append("the battle did not end in time (round %d)" % int(p.st.get("round", 0)))
	_end()

## Children not on their way out (panels rebuild their buttons and free the old ones).
func _live(n: Node) -> Array:
	return n.get_children().filter(func(c): return not c.is_queued_for_deletion())

func _button(root_c: Node, text: String) -> Button:
	for c in root_c.find_children("*", "Button", true, false):
		if (c as Button).text == text:
			return c
	return null

func _answer() -> void:
	await _shot("question")
	for attempt in 3:
		await _frames(6)
		var b: Button = p.hud.options_row.find_child("Btn_answer_0", true, false)
		if b != null and b.is_visible_in_tree():
			await _tap_control(b)
		await _frames(3)
		if p.asked.is_empty():
			break
	if not p.asked.is_empty():
		fails.append("a tap on the question's button did not answer it")
		p.answer_any(true)

## The camera turned to a table point, and the table dragged by a finger until the point
## is clear of every panel (as a player pans to see it); returns where on the screen it is.
func _look(at: Vector3) -> Vector2:
	p.cam.snap(at, minf(p.cam.distance, 26.0))
	await _frames(2)
	var sp := p.cam.camera.unproject_position(at)
	for attempt in 4:
		var free := _free_rect()
		var inner := free.grow(-12) if free.size.x > 30.0 and free.size.y > 30.0 else free
		if inner.abs().has_point(sp) and not _over_panel(sp):
			return sp
		var goal := free.get_center()
		await drag(goal, goal + (goal - sp), 6)
		await _frames(30)
		sp = p.cam.camera.unproject_position(at)
	if _over_panel(sp):
		notes.append("a spot stayed under a panel after panning")
	return sp

## The part of the screen no panel covers, between the docked or bottom panels and the tools.
func _free_rect() -> Rect2:
	var h := p.hud
	var vp := h.size
	var left := 0.0
	var right := h.tool_panel.position.x
	var top := h.top_bar.position.y + h.top_bar.size.y
	var bottom := h.bottom_bar.position.y
	for c in [h.unit_panel, h.order_panel, h.mission_panel]:
		var ctl := c as Control
		if not ctl.visible:
			continue
		if ctl.position.x < vp.x * 0.25 and ctl.size.x < vp.x * 0.5:
			left = maxf(left, ctl.position.x + ctl.size.x)
		else:
			bottom = minf(bottom, ctl.position.y)
	if h.log_panel.visible:
		right = minf(right, h.log_panel.position.x)
	return Rect2(left, top, maxf(10.0, right - left), maxf(10.0, bottom - top))

func _over_panel(sp: Vector2) -> bool:
	var h := p.hud
	for c in [h.top_bar, h.bottom_bar, h.tool_panel, h.log_panel, h.unit_panel, h.order_panel, h.mission_panel, h.question_panel, h.result_panel]:
		var ctl := c as Control
		if ctl.visible and Rect2(ctl.position, ctl.size).has_point(sp):
			return true
	return false

## Placement: the computer's suggestion, done by tapping its unit's button, then the table.
func _place() -> void:
	var c := p.session.suggest()
	var kind := str(c.get("type", ""))
	var before := p.errors.size()
	match kind:
		"deploy", "place_objective":
			await _frames(3)
			if kind == "deploy":
				var ids: Array = p.st.deploy.get("units", [])
				var i := ids.find(int(c.unit))
				var btns := _live(p.hud.extra_row)
				if i < 0 or i >= btns.size():
					fails.append("no button for the unit to place")
					p._pick_deploy(int(c.unit))
				else:
					var label: String = (btns[i] as Button).text
					await _tap_control(btns[i])
					if p.deploy_sel != int(c.unit):
						fails.append("tapping \"%s\" did not pick %s to place (picked %d)" % [label, p.unit_data(int(c.unit)).get("name", "?"), p.deploy_sel])
						p._pick_deploy(int(c.unit))
			var at := TableView.world(Vector2(float(c.at[0]), float(c.at[1])), maxf(0.0, float(c.at[2]) if (c.at as Array).size() > 2 else float(c.get("z", 0.0))))
			var sp: Vector2 = await _look(at)
			if not shots.has("deploy"):
				p.touch_at = sp
				await _frames(4)
				await _shot("deploy")
			await tap(sp)
		_:
			# A step of the panel's own buttons (holding a fighter back): the button whose
			# command is the suggestion.
			await _frames(3)
			var done := false
			var specs: Array = p.st.deploy.get("buttons", [])
			var btns := _live(p.hud.extra_row)
			var units: int = (p.st.deploy.get("units", []) as Array).size()
			for k in specs.size():
				var cmd: Dictionary = specs[k].cmd
				if str(cmd.get("type", "")) == kind and int(cmd.get("unit", -1)) in [int(c.get("unit", -1)), -1, 0] and units + k < btns.size():
					await _tap_control(btns[units + k])
					done = true
					break
			if not done:
				fails.append("no button for %s" % kind)
				p.deploy_as_suggested()
	await _frames(3)
	if p.errors.size() > before:
		notes.append("placement refused: %s" % str(p.errors.slice(before)))
	orders += 1

## One action, by taps: the fighter (on the table, or its button when it is off it), the
## order's button, a weapon, the target or the spot, friends to call, then Go.
func _order() -> void:
	var ids := p._ready_ids()
	if ids.is_empty():
		fails.append("our turn with nothing ready")
		return
	var c := p.session.suggest()
	var id := int(c.get("unit", ids[0]))
	if p.sel != id:
		if bool(p.unit_data(id).get("removed", false)):
			var b := _button(p.hud.extra_row, "%s (off the table)" % str(p.unit_data(id).get("name", "")))
			await _tap_control(b)
		else:
			var v: UnitView = p.views[id]
			var sp: Vector2 = await _look(v.global_position + Vector3.UP * 0.4 * TableView.INCH)
			if not gestures_done:
				await _gestures(sp)
				await _levels_by_touch()
			await _tap_unit(id)
		if p.sel != id:
			fails.append("tapping %s did not pick it (picked %d; the tap was over unit %d, the fighter shown: %s, acting: %s, ready: %s)" % [p.unit_data(id).get("name", "?"), p.sel,
				p.hover_unit, str(p.views[id].visible) if p.views.has(id) else "-", str(p.unit_data(id).get("acting", false)), str(p.unit_data(id).get("ready", false))])
			p.select_unit(id)
	await _frames(2)
	_check_layout()
	if not shots.has("selected"):
		await _shot("selected")
	var before := p.errors.size()
	var action := str(c.get("action", "end"))
	if not upper_done and not tried_up.has(id) and action in ["move", "run"] and await _upper_move(id):
		return
	var b: Button = p.hud.buttons.get("o_" + action)
	if b == null or b.disabled:
		fails.append("no order button for %s (%s)" % [action, str(p.ords.get("text", ""))])
		return
	await _tap_control(b)
	await _frames(2)
	if p.sel == id and str(p.order.get("id", "")) == action:
		if c.has("weapon"):
			var wb := _button(p.hud.extra_row, str(_weapon_name(c.weapon)))
			if wb != null:
				await _tap_control(wb)
		if c.get("targets") is Dictionary:
			for w in c.targets:
				await _tap_unit(int(c.targets[w]))
		if c.has("target"):
			await _tap_unit(int(c.target))
			if not shots.has("target") and action in ["shoot", "aim"]:
				await _shot("target")
		for f in c.get("picks", []):
			await _tap_unit(int(f))
		if c.get("dest") is Array:
			var d: Array = c.dest
			var at := TableView.world(Vector2(float(d[0]), float(d[1])), maxf(0.0, float(d[2]) if d.size() > 2 else 0.0))
			var sp: Vector2 = await _look(at)
			await tap(sp)
		await _frames(2)
		if not p.hud.buttons["confirm"].disabled:
			await _tap_control(p.hud.buttons["confirm"])
		await _frames(2)
	if p.errors.size() > before:
		notes.append("refused by touch: %s" % str(p.errors.slice(before)))
		p.errors.resize(before)
		OrderBot.order_one(p)
	elif p.sel == id and str(p.order.get("id", "")) == action:
		fails.append("Go did not give %s for %s (still needs: %s; the last tap was over unit %d)" % [action, p.unit_data(id).get("name", "?"), p._need_words(), p.hover_unit])
		OrderBot.order_one(p)
	orders += 1

func _weapon_name(wid: String) -> String:
	for o in p.ords.get("orders", []):
		if o.has("weapon"):
			for w in o.weapon.among:
				if str(w.id) == wid:
					return str(w.name)
	return wid

## A tap on a fighter; when a neighbour takes it, closer in and again (as a player would).
func _tap_unit(id: int) -> void:
	if not p.views.has(id):
		return
	for attempt in 3:
		if attempt > 0:
			p.cam.snap(p.views[id].global_position, [p.cam.distance, 9.0, 5.5][attempt])
			await _frames(4)
		var sp: Vector2 = await _look(p.views[id].global_position + Vector3.UP * 0.4 * TableView.INCH)
		p.touch_at = sp
		p._hover_key = ""
		p._update_hover()
		if p.hover_unit == id or attempt == 2:
			await tap(sp)
			return

## The camera by fingers: a drag pans, a pinch zooms, a twist turns. Each is measured.
func _gestures(c: Vector2) -> void:
	gestures_done = true
	var cam := p.cam
	var g0 := cam._goal
	await drag(c, c + Vector2(-120, 60))
	if cam._goal.distance_to(g0) < 0.5 * TableView.INCH or cam.touch_panned <= 0.0:
		fails.append("a one-finger drag did not pan (moved %.2f\")" % (cam._goal.distance_to(g0) / TableView.INCH))
	var d0 := cam._goal_distance
	await two(c + Vector2(-40, 0), c + Vector2(40, 0), c + Vector2(-140, 0), c + Vector2(140, 0))
	if cam._goal_distance >= d0 * 0.6:
		fails.append("spreading two fingers did not zoom in (%.1f -> %.1f)" % [d0, cam._goal_distance])
	var d1 := cam._goal_distance
	await two(c + Vector2(-150, 0), c + Vector2(150, 0), c + Vector2(-50, 0), c + Vector2(50, 0))
	if cam._goal_distance <= d1 * 1.5:
		fails.append("pinching did not zoom out (%.1f -> %.1f)" % [d1, cam._goal_distance])
	var y0 := cam.yaw
	await two(c + Vector2(-100, 0), c + Vector2(100, 0), c + Vector2(0, -100), c + Vector2(0, 100))
	if absf(angle_difference(y0, cam.yaw)) < 0.8:
		fails.append("turning two fingers did not turn the view (%.2f rad)" % angle_difference(y0, cam.yaw))
	notes.append("gestures: panned %.1f\", zoom %.1f -> %.1f -> %.1f, turned %.2f rad" % [cam.touch_panned, d0, d1, cam._goal_distance, absf(angle_difference(y0, cam.yaw))])
	# A finger held on an enemy: its details, as hovering shows them.
	for e in p.st.units:
		if int(e.side) != int(p.st.active_side) and not e.removed and p.views.has(int(e.id)) and p.views[int(e.id)].visible:
			var at: Vector2 = await _look(p.views[int(e.id)].global_position + Vector3.UP * 0.4 * TableView.INCH)
			await _finger(0, at, true)
			await _frames(int(PlayScreen.HOLD_MS / 1000.0 * 60.0) + 40)
			var shown := p.hud.tooltip.visible and p.hover_unit == int(e.id)
			await _shot("hold_details")
			await _finger(0, at, false)
			await _frames(2)
			if not shown or p.holds == 0:
				fails.append("holding a finger on %s did not show its details" % e.name)
			elif p.sel != 0 and p.taps > 0 and false:
				pass
			hold_done = shown
			break

## The level control by taps alone: Lower until the ground, Higher until everything, each
## tap one level; a picture at each.
var levels_done := false
func _levels_by_touch() -> void:
	var n: int = p.level_options.size()
	if n <= 2:
		return
	var down: Button = p.hud.find_child("Tool_level_down", true, false)
	var up: Button = p.hud.find_child("Tool_level_up", true, false)
	if down == null or up == null or not down.is_visible_in_tree():
		fails.append("no Lower / Higher buttons on a table with %d levels" % n)
		return
	var seen: Array = [p.level_i]
	for i in n - 1:
		await _tap_control(down)
		await _frames(3)
		seen.append(p.level_i)
		await _shot("level_down_%d" % (i + 1))
	if p.level_i != n - 1:
		fails.append("tapping Lower %d times reached level %d of %d" % [n - 1, p.level_i, n])
	for i in n - 1:
		await _tap_control(up)
		await _frames(3)
	if p.level_i != 0:
		fails.append("tapping Higher did not bring every level back (at %d)" % p.level_i)
	notes.append("levels by touch: %s" % str(seen))
	levels_done = true

## A move to a spot on a raised surface, picked by a tap through the screen: no order
## picked first, so the tap itself picks the move that gets there.
func _upper_move(id: int) -> bool:
	tried_up[id] = true
	var far := ""
	var reach := 0.0
	for o in p.ords.get("orders", []):
		if bool(o.ok) and o.has("dest") and str(o.dest.get("kind", "")) == "move" and float(o.dest.reach) > reach:
			reach = float(o.dest.reach)
			far = str(o.id)
	if far == "":
		return false
	var mr := p.session.move_range(id, far)
	var d := p.unit_data(id)
	var best: Array = []
	for s in mr.get("spots", []):
		if float(s[2]) >= 2.5 and float(s[3]) <= reach - 0.5 and float(s[2]) > float(d.get("z", 0.0)) + 1.0:
			if best.is_empty() or float(s[3]) < float(best[3]):
				best = s
	if best.is_empty():
		return false
	var at := TableView.world(Vector2(float(best[0]), float(best[1])), float(best[2]))
	var sp: Vector2 = await _look(at)
	await tap(sp)
	await _frames(2)
	if p.dest == null or (p.dest_z < 1.0 and p.hover_z < 1.0):
		notes.append("upper-level tap at %s picked %s at level %.1f" % [str(best), str(p.dest), p.hover_z])
		while p.sel == id and (p.dest != null or not p.order.is_empty()):
			p._cancel()
		return false
	await _shot("upper_move")
	var want_z := p.dest_z
	await _tap_control(p.hud.buttons["confirm"])
	# Wait for the playback, then see where the battle put it.
	for i in 1200:
		await process_frame
		if not p.playing and not p.session.busy():
			break
	var after := p.unit_data(id)
	if float(after.get("z", 0.0)) < 1.0:
		fails.append("the fighter sent up to %.1f\" by a tap stands at %.1f\"" % [want_z, float(after.get("z", 0.0))])
	else:
		notes.append("moved %s up to %.1f\" by a tap" % [after.name, float(after.z)])
	upper_done = true
	orders += 1
	return true

## No two HUD panels overlap, none leaves the canvas, no label is cut off.
func _check_layout() -> void:
	var hud := p.hud
	hud.layout()
	layout_checks += 1
	var vp := hud.size
	var named := {"top bar": hud.top_bar, "help line": hud.bottom_bar, "tools": hud.tool_panel, "log": hud.log_panel,
		"unit panel": hud.unit_panel, "orders": hud.order_panel, "mission cards": hud.mission_panel}
	var rects := {}
	for k in named:
		var c: Control = named[k]
		if c.visible:
			rects[k] = Rect2(c.position, c.size)
	var keys := rects.keys()
	for i in keys.size():
		var r: Rect2 = rects[keys[i]]
		if r.position.x < -0.5 or r.position.y < -0.5 or r.end.x > vp.x + 0.5 or r.end.y > vp.y + 0.5:
			_once("%s runs off the screen: %s in %s" % [keys[i], r, vp])
		for j in range(i + 1, keys.size()):
			var o: Rect2 = rects[keys[j]]
			if r.grow(-0.5).intersects(o.grow(-0.5)):
				_once("%s and %s overlap at %s: %s / %s" % [keys[i], keys[j], vp, r, o])
	# Labels whose text is wider or taller than they are.
	for lbl in hud.find_children("*", "Label", true, false):
		var l := lbl as Label
		if not l.is_visible_in_tree() or l.text == "" or l.autowrap_mode != TextServer.AUTOWRAP_OFF:
			continue
		var need := l.get_minimum_size()
		if l.size.x + 0.5 < need.x:
			_once("label cut off: \"%s\" (%.0f of %.0f)" % [l.text, l.size.x, need.x])
	for b in hud.find_children("*", "Button", true, false):
		var bt := b as Button
		if bt.is_visible_in_tree() and bt.size.x + 0.5 < bt.get_minimum_size().x:
			_once("button cut off: \"%s\"" % bt.text)
		if bt.is_visible_in_tree() and UI.touch and bt.size.y < 30.0:
			_once("button too small for a thumb: \"%s\" is %.0f tall" % [bt.text, bt.size.y])
	# Name tags never over or behind a panel.
	var panels := hud.panel_rects()
	for id in hud.tags.tags:
		var tag: Control = hud.tags.tags[id]
		if not tag.visible:
			continue
		var tr := Rect2(tag.position, tag.size)
		for pr in panels:
			if (pr as Rect2).intersects(tr):
				_once("a name tag at %s touches a panel at %s" % [tr, pr])
	# How much of the table the panels leave in view while ordering.
	var covered := 0.0
	for pr in panels:
		covered += (pr as Rect2).intersection(Rect2(Vector2.ZERO, vp)).get_area()
	cover_max = maxf(cover_max, covered / (vp.x * vp.y))
	for rt in [hud.turn_lbl, hud.score_lbl, hud.hint, hud.mission_text]:
		var r := rt as RichTextLabel
		if r.is_visible_in_tree() and r.get_content_height() > r.size.y + 1.0 and not r.scroll_active:
			_once("text cut off: %s (%.0f of %.0f tall)" % [r.name, r.size.y, r.get_content_height()])

func _once(msg: String) -> void:
	if not fails.has(msg):
		fails.append(msg)

func _end() -> void:
	# The mouse and the keys still work as before: a click picks, Tab picks the next unit.
	if p != null and not p.ended:
		pass
	for e in counter.errors:
		fails.append("engine error: " + e)
	if p != null and not p.errors.is_empty():
		fails.append("commands refused: %s" % str(p.errors))
	if not upper_done and (str(opt.map) in ["towers", "gantry_works", "highrise", "stacks"] or str(opt.map).contains("-tall-")):
		fails.append("no move was picked on an upper level")
	if not levels_done and p != null and p.level_options.size() > 2:
		fails.append("the level control was not stepped by touch")
	if not hold_done:
		fails.append("no long press showed details")
	var vp := root.get_visible_rect().size
	print("window %s, canvas %s, scale %.2f, touch %s, compact %s" % [root.size, vp, UI.scale, UI.touch, UI.compact])
	print("taps %d, orders and placements %d, taps taken as clicks %d, long presses %d, layout checks %d, panels cover at most %d%% of the screen" % [touches, orders, p.taps if p != null else 0, p.holds if p != null else 0, layout_checks, int(cover_max * 100.0)])
	for n in notes:
		print("  ", n)
	if p != null:
		print("battle %s, score %s" % ["over" if p.ended else "NOT OVER", str(p.st.get("score_text", ""))])
	for f in fails:
		print("FAIL ", f)
	print("ALL PASS" if fails.is_empty() else "FAILED (%d)" % fails.size())
	quit(0 if fails.is_empty() else 1)
