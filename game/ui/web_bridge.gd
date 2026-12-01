## A window into the web build for a browser driver (tools/reach_web_check.cjs), only when
## the page is opened with ?driver=1. Each frame it publishes what is on the screen as JSON
## in window.skirmishState: the screen, the canvas, named buttons with their rectangles,
## and on the table the phase, the units with where they are drawn, the placement the
## computer would make; all positions in the canvas's own pixels. The driver then clicks,
## types and taps at those spots with real browser input. It takes a few requests from
## window.skirmishCmds: {"do": "auto", "on": bool} lets the screens' own order code
## (OrderBot) play this player's side; {"do": "look", "x", "y", "z"} turns the camera to a
## table point; {"do": "speed", "i"}; {"do": "instant", "on"}.
class_name WebBridge
extends Node

var main: Main
var auto := false
## A table point the driver asked about: [x, y, z]; its place on the screen is published.
var point: Array = []
var _frame := 0

static func wanted() -> bool:
	if not OS.has_feature("web"):
		return false
	var q: Variant = JavaScriptBridge.eval("window.location.search || ''")
	return q is String and (q as String).contains("driver=1")

func _ready() -> void:
	JavaScriptBridge.eval("window.skirmishCmds = window.skirmishCmds || []; window.skirmishState = '{}';")

func _process(_delta: float) -> void:
	_frame += 1
	var raw: Variant = JavaScriptBridge.eval("JSON.stringify((window.skirmishCmds || []).splice(0))")
	if raw is String and raw != "[]":
		var cmds: Variant = JSON.parse_string(raw)
		if cmds is Array:
			for c in cmds:
				if c is Dictionary:
					_do(c)
	var p := main.screen as PlayScreen if main != null else null
	if auto and p != null and not p.ended:
		if not p.asked.is_empty() and not p.playing:
			p.answer_any(true, 0)
		elif p._my_turn():
			OrderBot.order_one(p, [])
	JavaScriptBridge.eval("window.skirmishState = " + JSON.stringify(JSON.stringify(state())) + ";")

func _do(c: Dictionary) -> void:
	var p := main.screen as PlayScreen
	match str(c.get("do", "")):
		"auto":
			auto = bool(c.get("on", true))
		"look":
			if p != null:
				p.cam.snap(TableView.world(Vector2(float(c.x), float(c.y)), float(c.get("z", 0.0))), float(c.get("dist", 22.0)))
		"speed":
			if p != null:
				p.speed_i = clampi(int(c.get("i", 2)), 0, 2)
		"instant":
			if p != null:
				p.instant = bool(c.get("on", true))
		"point":
			point = [float(c.x), float(c.y), float(c.get("z", 0.0))]

func state() -> Dictionary:
	var win := get_window()
	var xf := get_viewport().get_final_transform()
	var out := {"frame": _frame, "screen": main.screen.get_script().get_global_name() if main != null and main.screen != null else "",
		"window": [win.size.x, win.size.y], "canvas": [get_viewport().get_visible_rect().size.x, get_viewport().get_visible_rect().size.y],
		"scale": UI.scale, "touch": UI.touch, "compact": UI.compact, "saved": FileAccess.file_exists(LocalSession.SAVE_PATH),
		"buttons": _buttons(main.screen if main != null else null, xf)}
	var p := main.screen as PlayScreen if main != null else null
	if p != null and not p.st.is_empty():
		var units: Array = []
		var vp := get_viewport().get_visible_rect().size
		for u in p.st.units:
			var v: UnitView = p.views.get(int(u.id))
			var sp := [-1, -1]
			if v != null and v.visible and not p.cam.camera.is_position_behind(v.global_position):
				var q := p.cam.camera.unproject_position(v.global_position + Vector3.UP * 0.4 * TableView.INCH)
				if Rect2(Vector2.ZERO, vp).has_point(q):
					var w := xf * q
					sp = [w.x, w.y]
			units.append({"id": u.id, "name": u.name, "side": u.side, "pos": u.pos, "z": u.get("z", 0), "removed": u.removed,
				"activated": u.activated, "ready": bool(u.get("ready", false)), "acting": bool(u.get("acting", false)), "screen": sp})
		var play := {"phase": p.st.get("phase", ""), "round": p.st.get("round", 0), "active": p.st.get("active_side", 0),
			"my_turn": p._my_turn(), "deploying": p._deploying(), "sel": p.sel, "mode": str(p.order.get("id", "")), "dest": p.dest != null,
			"orders": (p.ords.get("orders", []) as Array).map(func(o): return str(o.id)),
			"ended": p.ended, "playing": p.playing, "errors": p.errors, "asked": p.asked.get("kind", ""), "units": units,
			"taps": p.taps, "online": p.session is RemoteSession, "score": p.st.get("score_text", ""),
			"names": p.names, "speed": p.speed_i, "log_lines": p.hud.log_text.get_paragraph_count(),
			"log_visible": p.hud.log_panel.visible, "seed": p.session.info.get("seed", -1),
			"cam": [p.cam._goal.x / TableView.INCH, p.cam._goal.z / TableView.INCH, p.cam._goal_distance, p.cam.yaw]}
		if not point.is_empty():
			var q := xf * p.cam.camera.unproject_position(TableView.world(Vector2(point[0], point[1]), point[2]))
			play["point_screen"] = [q.x, q.y]
		if p.session is RemoteSession:
			play["code"] = (p.session as RemoteSession).code
			play["side"] = (p.session as RemoteSession).side
		if p._my_turn() and p._deploying():
			var c := p.session.suggest()
			if c.has("at"):
				var at := TableView.world(Vector2(float(c.at[0]), float(c.at[1])), maxf(0.0, float(c.at[2]) if (c.at as Array).size() > 2 else float(c.get("z", 0.0))))
				var q := xf * p.cam.camera.unproject_position(at)
				c["screen"] = [q.x, q.y]
			play["suggest"] = c
			play["deploy_units"] = p.st.deploy.get("units", [])
			play["deploy_sel"] = p.deploy_sel
		out["play"] = play
	var on := main.screen as OnlineScreen if main != null else null
	if on != null:
		out["online"] = {"status": on.status.text, "lobby": on.lobby.visible, "lobby_text": on.lobby_text.get_parsed_text(),
			"code": on.session.code if on.session != null else ""}
	return out

## Every visible button with a name or text: {key: [x, y, w, h]} in window pixels.
func _buttons(root_node: Node, xf: Transform2D) -> Dictionary:
	var out := {}
	if root_node == null:
		return out
	for b in root_node.find_children("*", "BaseButton", true, false):
		var bt := b as BaseButton
		if not bt.is_visible_in_tree() or bt.is_queued_for_deletion():
			continue
		var r := bt.get_global_rect()
		var p0 := xf * r.position
		var p1 := xf * r.end
		var key := str(bt.name) if not str(bt.name).begins_with("@") else ("text:" + str(bt.get("text")))
		out[key] = [p0.x, p0.y, p1.x - p0.x, p1.y - p0.y]
		if bt is Button and (bt as Button).text != "":
			out["text:" + (bt as Button).text] = [p0.x, p0.y, p1.x - p0.x, p1.y - p0.y]
	for e in root_node.find_children("*", "LineEdit", true, false):
		var le := e as LineEdit
		if le.is_visible_in_tree():
			var r := le.get_global_rect()
			var p0 := xf * r.position
			var p1 := xf * r.end
			out["edit:" + str(le.name)] = [p0.x, p0.y, p1.x - p0.x, p1.y - p0.y]
	return out
