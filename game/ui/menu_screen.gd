## The title screen: start a battle, watch one, or quit. A slowly turning table behind it.
class_name MenuScreen
extends Control

signal chosen(choice: String)

var _backdrop: Node3D
var _cam: Camera3D
var _t := 0.0

func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_backdrop()
	var shade := ColorRect.new()
	shade.color = Color(0.03, 0.04, 0.05, 0.45)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 40 if UI.compact else 90)
	margin.add_theme_constant_override("margin_bottom", 34)
	margin.add_theme_constant_override("margin_top", 10)
	add_child(margin)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)
	box.add_theme_constant_override("separation", 8 if UI.compact else 14)
	var title := UI.label("NO MAN'S TURF", 36 if UI.compact else 64, UI.ACCENT)
	title.add_theme_constant_override("outline_size", 12)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	box.add_child(title)
	var sub := UI.label("Gang battles on a tabletop, played by the rules", 15 if UI.compact else 18, UI.TEXT)
	sub.add_theme_constant_override("outline_size", 6)
	sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	box.add_child(sub)
	var dp := TTPacks.default_pack()
	var rules := UI.label(("Rules: %s. %s" % [dp.title(), dp.blurb()]) if dp != null else "No ruleset found", 14, UI.DIM)
	rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rules.custom_minimum_size.x = 420
	box.add_child(rules)
	if not UI.compact:
		box.add_child(Control.new())
	# A phone's short screen: the buttons in two columns.
	var buttons: Container = box
	if UI.compact:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 8)
		box.add_child(grid)
		buttons = grid
	var bw := 330.0 if UI.compact else 380.0
	var specs := [["New battle", "setup"], ["Quick battle against the computer", "quick"],
			["Play online", "online"], ["Watch the computer play itself", "watch"], ["Campaign", "campaign"]]
	if FileAccess.file_exists(LocalSession.SAVE_PATH):
		specs.push_front(["Continue the saved battle", "resume"])
	for spec in specs:
		var c: String = spec[1]
		var b := UI.button(spec[0], func(): chosen.emit(c), bw)
		b.add_theme_font_size_override("font_size", 17 if UI.compact else 19)
		b.custom_minimum_size.y = 44
		b.name = "Btn_" + c
		buttons.add_child(b)
	if OS.get_name() != "Web":
		var q := UI.button("Quit", func(): chosen.emit("quit"), bw)
		q.add_theme_font_size_override("font_size", 17 if UI.compact else 19)
		q.custom_minimum_size.y = 44
		buttons.add_child(q)
	if TTPacks.all().is_empty():
		var warn := UI.label("No ruleset found under rulesets/.", 15, Looks.WARN)
		warn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(warn)
	var foot := UI.label("No Man's Turf, on an open tabletop engine.", 12, UI.DIM)
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	foot.offset_left = 20
	foot.offset_top = -30
	foot.offset_right = 700
	foot.offset_bottom = -8
	add_child(foot)

func _build_backdrop() -> void:
	var vpc := SubViewportContainer.new()
	vpc.stretch = true
	vpc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vpc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vpc)
	var vp := SubViewport.new()
	vp.msaa_3d = Viewport.MSAA_2X
	vpc.add_child(vp)
	var tv := TableView.new()
	vp.add_child(tv)
	var dp := TTPacks.default_pack()
	var maps := TableMap.available(dp.id() if dp != null else "")
	var m := TableMap.load_named(maps[0]) if not maps.is_empty() else null
	if m != null:
		tv.build(m)
	_backdrop = tv
	_cam = Camera3D.new()
	_cam.fov = 45
	vp.add_child(_cam)
	_place_cam()

func _process(delta: float) -> void:
	_t += delta
	_place_cam()

func _place_cam() -> void:
	if _cam == null or _backdrop == null or (_backdrop as TableView).map == null:
		return
	var c := (_backdrop as TableView).center()
	var a := _t * 0.05 + 0.6
	_cam.position = c + Vector3(cos(a), 0.0, sin(a)) * 22.0 + Vector3(0, 13.0, 0)
	_cam.look_at(c + Vector3(-3.0, 0, 0), Vector3.UP)
