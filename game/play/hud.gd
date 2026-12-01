## The play screen's 2D layer: the top bar (round, whose turn, the score), the event log,
## the unit panel, the order bar (the orders the ruleset offers, built as buttons, with
## weapon and target rows), the scenario panel, round banners, questions for the side not
## acting, the hover tooltip and the result, and a column of tool buttons for what keys do
## (next unit, centre, speed, log, levels, save, leave), so nothing needs a keyboard. It
## only shows what the play screen hands it and reports button presses back as signals;
## it knows no ruleset.
##
## Layout: every panel is placed each frame from the canvas size (layout()), so none sits
## over another at any size: side by side when there is room, the unit panel stacked over
## the order bar when not, the log only where it fits; long panels scroll.
class_name PlayHUD
extends Control

signal order(action: String)
signal confirm
signal cancel
signal cycle_weapon(weapon: String)
## A weapon button of the order bar.
signal weapon_picked(weapon: String)
## An extra (a spell) of the order bar.
signal extra_picked(id: String)
signal result_choice(choice: String)
signal speed_toggled
## The level control was clicked: show fewer levels (or all again).
signal levels_clicked
## The level control's Lower / Higher: step = -1 cuts one level lower, +1 one higher.
signal level_step(step: int)
## A button of a question was pressed (its value).
signal answered(value: Variant)
signal next_unit
signal recenter

var round_lbl: Label
var turn_lbl: RichTextLabel
var score_lbl: RichTextLabel
var chips: HBoxContainer
var levels_btn: Button
## Lower / Higher beside the level control (hidden on a table with nothing to cut).
var level_steps: HBoxContainer
var save_btn: Button
var mission_panel: PanelContainer
var mission_text: RichTextLabel
var log_panel: PanelContainer
var log_text: RichTextLabel
var unit_panel: PanelContainer
var unit_text: RichTextLabel
var order_panel: PanelContainer
var hint: RichTextLabel
var target_rows: VBoxContainer
## Buttons that come and go in the order panel: spells, deployment actions.
var extra_row: HFlowContainer
## The order buttons: a flow that wraps (desktop), or one row that scrolls sideways under a
## finger (compact), with Go and Back beside it.
var order_row: Container
var order_scroll: ScrollContainer
## A compact screen's orders that stay in reach beside Go and Back ("pin" in the order).
var pin_row: HBoxContainer
## Children at the end of order_row that are not orders (Go, Back and a separator).
var _row_tail := 3
var dice_panel: PanelContainer
var dice_text: RichTextLabel
var _dice_tween: Tween
var options_row: HFlowContainer
var buttons := {}
## The order buttons, as the ruleset gave them: [order id, ...] in the bar's order.
var order_ids: Array = []
var _orders_key := "-"
var banner: Label
var _banner_tween: Tween
var question_panel: PanelContainer
var question_text: RichTextLabel
var tooltip: PanelContainer
var tip_text: RichTextLabel
var result_panel: PanelContainer
var result_text: RichTextLabel
var speed_lbl: Label
var help_lbl: Label
var names: Array = ["Side A", "Side B"]
var tags: UnitTags
var top_bar: PanelContainer
var bottom_bar: PanelContainer
var unit_scroll: ScrollContainer
var unit_head: HBoxContainer
var unit_tip: RichTextLabel
var unit_more: Button
## The unit panel opened to the whole sheet on a compact screen.
var unit_open := false
## The scenario panel shown (the Scenario tool toggles it on a compact screen).
var panel_open := true
var panel_text := ""
var scenario_btn: Button
var tool_panel: PanelContainer
var tool_col: VBoxContainer
var speed_btn: Button
var log_btn: Button
var result_btn: Button
var leave_btn: Button
var _extra_key := "-"
var _log_for_dialog := false
## The log was hidden or shown by hand (compact screens start with it hidden).
var _log_chosen := false

func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	tags = UnitTags.new()
	tags.name = "Tags"
	add_child(tags)
	_build_top()
	_build_log()
	_build_unit_panel()
	_build_orders()
	_build_banner()
	_build_question()
	_build_dice()
	mission_panel = UI.panel(null, Color(0.07, 0.08, 0.1, 0.88))
	mission_panel.name = "Mission"
	mission_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mission_panel.position = Vector2(8, 58)
	mission_text = UI.rich(13)
	mission_text.custom_minimum_size.x = 280
	mission_text.fit_content = true
	mission_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mission_panel.add_child(mission_text)
	mission_panel.visible = false
	add_child(mission_panel)
	_build_tools()
	panel_open = not UI.compact
	_build_tooltip()
	_build_result()
	for c in [top_bar, log_panel, unit_panel, order_panel, mission_panel, bottom_bar, tool_panel, question_panel, result_panel, dice_panel]:
		(c as Control).set_anchors_preset(Control.PRESET_TOP_LEFT)
		(c as Control).grow_horizontal = Control.GROW_DIRECTION_END
		(c as Control).grow_vertical = Control.GROW_DIRECTION_END
	layout()

func _process(_delta: float) -> void:
	layout()

func _anchor(c: Control, preset: int) -> void:
	c.set_anchors_preset(preset)

const M := 8.0

## Places every panel for the canvas as it is now: the top bar across the top, the help
## line across the bottom, the tool column at the right edge; between them the order bar
## at the bottom (centred, or across when narrow), the unit panel at the bottom left (or
## stacked over the order bar when they don't both fit), the mission cards top left, the
## log top right where it fits. Panels taller than their room scroll.
func layout() -> void:
	var W := size.x
	var H := size.y
	if W < 10.0 or H < 10.0:
		return
	# A question or the result has the screen to itself: the unit panel and the log step
	# aside while it is open (the log comes back when it closes).
	var dialog := question_panel.visible or result_panel.visible
	# Name tags would be drawn over a dialog's words.
	tags.visible = not dialog
	if dialog:
		unit_panel.visible = false
		if log_panel.visible:
			log_panel.visible = false
			_log_for_dialog = true
	elif _log_for_dialog:
		_log_for_dialog = false
		log_panel.visible = true
	# Compact screens start with the log hidden; the Log button brings it back.
	if UI.compact and not _log_chosen:
		log_panel.visible = false
	_fit(top_bar, Vector2(M, 6), W - 2 * M)
	var top := top_bar.position.y + top_bar.size.y
	# A phone has no room for the help line: the tool column's buttons say what they do.
	bottom_bar.visible = not UI.compact
	var bottom := H - 6
	if bottom_bar.visible:
		_fit(bottom_bar, Vector2(M, 0), W - 2 * M)
		bottom_bar.position.y = H - 6 - bottom_bar.size.y
		bottom = bottom_bar.position.y - 4
	tool_panel.reset_size()
	tool_panel.size = tool_panel.get_combined_minimum_size()
	tool_panel.position = Vector2(W - M - tool_panel.size.x, top + M)
	var right := tool_panel.position.x - M
	var left := M
	# The scenario panel, top left.
	var upper := top + M
	if mission_panel.visible:
		mission_text.custom_minimum_size.x = minf(300, (right - left) * 0.45)
		_fit(mission_panel, Vector2(left, top + M), mission_text.custom_minimum_size.x + 24)
		upper = mission_panel.position.y + mission_panel.size.y + M
	var dock := UI.compact
	var uw := minf(352.0, maxf(240.0, (right - left) * 0.4))
	var ow := minf(700.0, right - left)
	var oy := bottom
	if dock:
		# A phone: the orders are a short band along the bottom; the unit panel is one line
		# at the top left (opened on demand); the table keeps the rest.
		uw = clampf(W * 0.4, 260.0, 380.0)
		if order_panel.visible:
			ow = right - left
			hint.custom_minimum_size.x = ow - 30
			# As tall as its words, up to four lines, and never so tall that the band would
			# pass the bottom of the screen or 42% of its height: then it scrolls.
			hint.custom_minimum_size.y = 20.0
			order_panel.size = Vector2(ow, 0)
			var rest := order_panel.get_combined_minimum_size().y - 20.0
			var room := minf(H * 0.42, bottom - top - M) - rest
			hint.custom_minimum_size.y = clampf(hint.get_content_height(), 20.0, clampf(room, 20.0, 80.0))
			order_panel.size = Vector2(ow, 0)
			var osz := order_panel.get_combined_minimum_size()
			order_panel.size = Vector2(ow, osz.y)
			order_panel.position = Vector2(left, bottom - osz.y)
			oy = order_panel.position.y - M
		if unit_panel.visible:
			unit_head.visible = true
			unit_more.visible = true
			unit_scroll.visible = unit_open
			unit_text.custom_minimum_size.x = uw - 24 - 12
			unit_tip.custom_minimum_size.x = uw - 90
			if unit_open:
				var room := oy - upper - 50.0
				unit_scroll.custom_minimum_size = Vector2(uw - 24, clampf(unit_text.get_content_height() + 2.0, 40.0, maxf(40.0, room)))
			unit_panel.size = Vector2(uw, 0)
			unit_panel.position = Vector2(left, upper)
	else:
		unit_head.visible = false
		unit_scroll.visible = true
		var side_by_side := left + uw + M + ow <= right
		if order_panel.visible:
			if not side_by_side:
				ow = right - left
			hint.custom_minimum_size.x = ow - 30
			order_panel.size = Vector2(ow, 0)
			var osz := order_panel.get_combined_minimum_size()
			ow = maxf(ow, osz.x)
			var ox := left if not side_by_side else clampf(W * 0.5 - ow * 0.5, left + uw + M, right - ow)
			order_panel.size = Vector2(ow, osz.y)
			order_panel.position = Vector2(ox, bottom - osz.y)
			oy = order_panel.position.y - M
		if unit_panel.visible:
			var ub := oy if not side_by_side and order_panel.visible else bottom
			var room := ub - upper
			unit_text.custom_minimum_size.x = uw - 24 - 12
			var want := unit_text.get_content_height() + 2.0
			var h := clampf(want, 40.0, maxf(40.0, room - 16))
			unit_scroll.custom_minimum_size = Vector2(uw - 24, h)
			unit_panel.size = Vector2(uw, 0)
			unit_panel.position = Vector2(left, ub - unit_panel.size.y)
	# The log, top right, as tall as it can be without reaching what is below it.
	if log_panel.visible:
		var lw := minf(320.0, (right - left) * 0.42)
		if dock and unit_panel.visible:
			lw = minf(320.0, right - (left + uw + M))
		var lx := right - lw
		var lb := minf(top + M + 326.0, bottom)
		if order_panel.visible and order_panel.position.x + order_panel.size.x > lx:
			lb = minf(lb, order_panel.position.y - M)
		if unit_panel.visible and unit_panel.position.x + unit_panel.size.x > lx:
			lb = minf(lb, unit_panel.position.y - M)
		log_panel.position = Vector2(lx, top + M)
		log_panel.size = Vector2(lw, maxf(60.0, lb - top - M))
	# Dice under the top bar, the banner below them, questions and the result centred.
	if dice_panel.visible:
		dice_panel.reset_size()
		dice_panel.position = Vector2((W - dice_panel.size.x) * 0.5, top + 4)
	banner.position = Vector2(W * 0.5 - 400, top + 20)
	banner.size = Vector2(800, 60)
	for pair in [[question_panel, question_text, 450.0], [result_panel, result_text, 570.0]]:
		var pnl: Control = pair[0]
		if not pnl.visible:
			continue
		(pair[1] as Control).custom_minimum_size.x = minf(float(pair[2]), W - 2 * M - 40)
		pnl.reset_size()
		pnl.size = pnl.get_combined_minimum_size()
		pnl.position = ((Vector2(W, H) - pnl.size) * 0.5).max(Vector2(M, top))
		# A question sits low, so the fighter it is about (the camera's centre) stays in view.
		if pnl == question_panel:
			pnl.position.y = maxf(top, bottom - pnl.size.y)

## Where the panels are now (canvas rects of every visible one): name tags keep out of them.
func panel_rects() -> Array:
	var out: Array = []
	for c in [top_bar, bottom_bar, tool_panel, log_panel, unit_panel, order_panel, mission_panel, question_panel, result_panel, dice_panel, tooltip]:
		var ctl := c as Control
		if ctl != null and ctl.visible:
			out.append(Rect2(ctl.position, ctl.size))
	return out

## A panel at a spot, as wide as given and as tall as its content then needs.
func _fit(c: Control, at: Vector2, width: float) -> void:
	c.size = Vector2(width, 0)
	c.position = at

# ── Top bar ──────────────────────────────────────────────────────────────────

func _build_top() -> void:
	var bar := UI.panel()
	bar.name = "TopBar"
	bar.custom_minimum_size.y = 40
	top_bar = bar
	var row := HBoxContainer.new()
	bar.add_child(row)
	round_lbl = UI.label("Round 1 / 4", 16 if UI.compact else 18, UI.ACCENT)
	round_lbl.custom_minimum_size.x = 100 if UI.compact else 150
	round_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(round_lbl)
	turn_lbl = UI.rich(15 if UI.compact else 17)
	turn_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	turn_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	turn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# Wraps onto a second line rather than run under the score on a narrow screen.
	turn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(turn_lbl)
	score_lbl = UI.rich(15 if UI.compact else 17)
	score_lbl.custom_minimum_size.x = 70 if UI.compact else 170
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	score_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	score_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(score_lbl)
	# One dot per objective in its holder's colour (shapes, not glyphs: the web build has no
	# system fonts to fall back on).
	chips = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 4)
	chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(chips)
	add_child(bar)

## The tool column at the right edge: a button for each thing only a key did.
func _build_tools() -> void:
	tool_panel = UI.panel(null, Color(0.07, 0.08, 0.1, 0.8))
	tool_panel.name = "Tools"
	var sb := UI.panel_box(Color(0.07, 0.08, 0.1, 0.8))
	sb.content_margin_left = 5
	sb.content_margin_right = 5
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	tool_panel.add_theme_stylebox_override("panel", sb)
	tool_col = VBoxContainer.new()
	tool_col.add_theme_constant_override("separation", 4)
	tool_panel.add_child(tool_col)
	var add := func(text: String, tip: String, f: Callable) -> Button:
		var b := UI.button(text, f)
		b.add_theme_font_size_override("font_size", 13)
		b.tooltip_text = tip
		tool_col.add_child(b)
		return b
	add.call("Next unit", "The next unit that can still act [Tab]", func(): next_unit.emit()).name = "Tool_next"
	add.call("Centre", "Back to the table's centre [Home]", func(): recenter.emit()).name = "Tool_centre"
	speed_btn = add.call("Speed ×1", "Playback speed ×1, ×2, ×4 [F]", func(): speed_toggled.emit())
	speed_btn.name = "Tool_speed"
	log_btn = add.call("Log", "Hide or show the battle log [L]", toggle_log)
	log_btn.name = "Tool_log"
	levels_btn = add.call("Levels: all", "Cut the table away above a level, to see and pick what is under roofs, floors and decks (steps down, then all again)", func(): levels_clicked.emit())
	levels_btn.name = "Tool_levels"
	# One level down or up at a time, so any storey of a tall building is two taps away
	# from the next.
	# On a small screen the three share one row (- Levels +), so the column grows no taller.
	var steps := HBoxContainer.new()
	steps.add_theme_constant_override("separation", 4)
	steps.name = "LevelSteps"
	tool_col.add_child(steps)
	for spec in [["Lower", -1, "Cut the table one level lower [ [ ]"], ["Higher", 1, "Show one level more [ ] ]"]]:
		var sb2 := UI.button(str(spec[0]) if not UI.compact else ("-" if int(spec[1]) < 0 else "+"), func(): level_step.emit(int(spec[1])))
		sb2.add_theme_font_size_override("font_size", 13)
		sb2.tooltip_text = str(spec[2])
		sb2.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not UI.compact else Control.SIZE_FILL
		sb2.name = "Tool_level_" + ("down" if int(spec[1]) < 0 else "up")
		steps.add_child(sb2)
		if UI.compact and int(spec[1]) < 0:
			levels_btn.reparent(steps)
			levels_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_steps = steps
	scenario_btn = add.call("Scenario", "Show or hide the scenario: what wins, how many rounds", func(): panel_open = not panel_open; set_panel(panel_text))
	scenario_btn.name = "Tool_scenario"
	save_btn = add.call("Save", "Save the battle to go on with it later", func(): result_choice.emit("save"))
	save_btn.name = "Tool_save"
	result_btn = add.call("Result", "Back to the result [Esc]", func(): result_choice.emit("result"))
	result_btn.name = "Tool_result"
	result_btn.visible = false
	leave_btn = add.call("Leave", "Leave the battle (press twice)", func(): result_choice.emit("leave"))
	leave_btn.name = "Tool_leave"
	add_child(tool_panel)

## The scenario panel (bbcode, already painted; "" hides it).
func set_panel(text: String) -> void:
	panel_text = text
	if scenario_btn != null:
		scenario_btn.visible = text != ""
	if text == "":
		mission_panel.visible = false
		return
	if mission_text.text != text:
		mission_text.text = text
	mission_panel.visible = panel_open

func set_levels(text: String, count: int = 2) -> void:
	if levels_btn != null:
		levels_btn.text = text
		levels_btn.visible = count > 1
	if level_steps != null:
		if UI.compact:
			# One row: the steps show beside the Levels button when there are several.
			level_steps.visible = count > 1
			for c in level_steps.get_children():
				if c != levels_btn:
					(c as Control).visible = count > 2
		else:
			level_steps.visible = count > 2

## who: "you", "computer" or "player" (another person, online); "" goes by `human`.
func set_turn(round_no: int, rounds: int, active: int, human: bool, phase: String, controller: String = "") -> void:
	round_lbl.text = "Setting up" if round_no == 0 else "Round %d / %d" % [round_no, rounds]
	var who := "[color=#%s][b]%s[/b][/color]" % [UI.hex(UI.side_color(active)), names[active] if active >= 0 and active < names.size() else "?"]
	if controller == "":
		controller = "you" if human else "computer"
	var tail: String = {"you": "  (you)", "computer": "  (computer)", "player": "  (other player)"}.get(controller, "")
	turn_lbl.text = "%s%s — %s" % [who, tail, phase]

## The score as the ruleset words it (bbcode, painted), and a dot per objective in its
## holder's colour.
func set_score(text: String, objectives: Array) -> void:
	if score_lbl.text != text:
		score_lbl.text = text
	while chips.get_child_count() < objectives.size():
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(13, 13)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		chips.add_child(dot)
	for i in chips.get_child_count():
		var dot: Panel = chips.get_child(i)
		dot.visible = i < objectives.size()
		if not dot.visible:
			continue
		var sb := StyleBoxFlat.new()
		sb.bg_color = TableView.owner_color(int(objectives[i].owner)).lightened(0.15)
		sb.set_corner_radius_all(7)
		sb.border_color = Color(0, 0, 0, 0.6)
		sb.set_border_width_all(1)
		dot.add_theme_stylebox_override("panel", sb)

# ── Log ──────────────────────────────────────────────────────────────────────

func _build_log() -> void:
	log_panel = UI.panel()
	log_panel.name = "Log"
	log_panel.add_theme_stylebox_override("panel", UI.panel_box(Color(0.06, 0.07, 0.09, 0.78)))
	var v := VBoxContainer.new()
	log_panel.add_child(v)
	v.add_child(UI.label("Battle log" if UI.touch else "Battle log   [L] hide", 13, UI.DIM))
	log_text = RichTextLabel.new()
	log_text.bbcode_enabled = true
	log_text.scroll_following = true
	log_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_text.add_theme_font_size_override("normal_font_size", 13)
	log_text.add_theme_font_size_override("bold_font_size", 13)
	log_text.selection_enabled = true
	v.add_child(log_text)
	add_child(log_panel)
	var bottom := PanelContainer.new()
	var sb := UI.panel_box(Color(0.05, 0.06, 0.08, 0.7))
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	bottom.add_theme_stylebox_override("panel", sb)
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_bar = bottom
	var brow := HBoxContainer.new()
	bottom.add_child(brow)
	help_lbl = UI.label(_help_text(), 12, UI.DIM)
	help_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	help_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	brow.add_child(help_lbl)
	speed_lbl = UI.label("", 12, UI.DIM)
	brow.add_child(speed_lbl)
	add_child(bottom)

static func _help_text() -> String:
	if UI.touch:
		return "Drag: pan · pinch: zoom · two fingers round: turn · tap: pick and order · hold: details · Back steps back"
	return "WASD pan · Q/E turn · wheel zoom · Home recenter · Tab next unit · right-click back"

func log_line(bb: String) -> void:
	log_text.append_text(bb + "\n")

func toggle_log() -> void:
	_log_chosen = true
	log_panel.visible = not log_panel.visible

func set_speed(mult: float, playing: bool) -> void:
	var key := "" if UI.touch else "  [F]"
	speed_lbl.text = ("Playing back ×%d" % int(mult)) if playing else ""
	if not UI.touch and not playing:
		speed_lbl.text = "Playback speed ×%d%s" % [int(mult), key]
	if speed_btn != null:
		speed_btn.text = "Speed ×%d" % int(mult)

# ── Unit panel ───────────────────────────────────────────────────────────────

func _build_unit_panel() -> void:
	unit_panel = UI.panel()
	unit_panel.name = "UnitPanel"
	unit_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	unit_panel.add_child(v)
	# On a compact screen the panel is one line (the unit's name, health and state) that
	# opens to the whole sheet and folds again, so the table stays in view.
	unit_head = HBoxContainer.new()
	v.add_child(unit_head)
	unit_tip = UI.rich(13)
	unit_tip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	unit_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	unit_head.add_child(unit_tip)
	unit_more = UI.button("More", func(): unit_open = not unit_open; unit_more.text = "Less" if unit_open else "More")
	unit_more.name = "Btn_unit_more"
	unit_more.add_theme_font_size_override("font_size", 12)
	unit_head.add_child(unit_more)
	# Scrolls when the panel is taller than the room left for it.
	unit_scroll = ScrollContainer.new()
	unit_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	unit_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	v.add_child(unit_scroll)
	unit_text = UI.rich(13)
	unit_text.custom_minimum_size.x = 296
	unit_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	unit_scroll.add_child(unit_text)
	unit_panel.visible = false
	add_child(unit_panel)

func show_unit(d: Dictionary) -> void:
	if d.is_empty():
		unit_panel.visible = false
		return
	unit_panel.visible = true
	var t := UI.paint(str(d.get("panel", d.get("name", ""))))
	if unit_text.text != t:
		unit_text.text = t
	var tip := UI.paint(str(d.get("tip", d.get("name", ""))))
	if unit_tip.text != tip:
		unit_tip.text = tip

static func _n(v: Variant) -> String:
	var f := float(v)
	return str(int(f)) if is_equal_approx(f, round(f)) else "%.1f" % f

# ── Orders ───────────────────────────────────────────────────────────────────

func _build_orders() -> void:
	order_panel = UI.panel()
	order_panel.name = "Orders"
	var v := VBoxContainer.new()
	order_panel.add_child(v)
	hint = UI.rich(14)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = 510
	v.add_child(hint)
	extra_row = HFlowContainer.new()
	extra_row.add_theme_constant_override("h_separation", 6)
	extra_row.add_theme_constant_override("v_separation", 4)
	v.add_child(extra_row)
	target_rows = VBoxContainer.new()
	target_rows.add_theme_constant_override("separation", 3)
	v.add_child(target_rows)
	var keys := not UI.touch
	buttons["confirm"] = UI.button("Go [Space]" if keys else "Go", func(): confirm.emit())
	buttons["cancel"] = UI.button("Back [Esc]" if keys else "Back", func(): cancel.emit())
	buttons["confirm"].name = "Btn_go"
	buttons["cancel"].name = "Btn_back"
	if UI.compact:
		# One row of orders that scrolls sideways, Go and Back always in reach beside it.
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		v.add_child(line)
		order_scroll = ScrollContainer.new()
		order_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		order_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		order_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		order_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
		line.add_child(order_scroll)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 5)
		order_row = row
		order_scroll.add_child(row)
		# Orders that ask to stay in reach (End) sit here, beside Go and Back.
		pin_row = HBoxContainer.new()
		pin_row.add_theme_constant_override("separation", 5)
		line.add_child(pin_row)
		line.add_child(buttons["confirm"])
		line.add_child(buttons["cancel"])
		_row_tail = 0
		hint.fit_content = false
		hint.scroll_active = true
		hint.custom_minimum_size.y = 40
	else:
		# Wraps onto more rows when the bar is narrow.
		var row := HFlowContainer.new()
		row.alignment = FlowContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("h_separation", 6)
		row.add_theme_constant_override("v_separation", 6)
		order_row = row
		v.add_child(row)
		var sep := VSeparator.new()
		sep.name = "Sep"
		row.add_child(sep)
		row.add_child(buttons["confirm"])
		row.add_child(buttons["cancel"])
	order_panel.visible = false
	add_child(order_panel)

## The order panel's extra buttons: [[label, callable, pressed?, enabled?, tooltip], ...].
func set_extra(specs: Array) -> void:
	# The same buttons as now: keep them. Rebuilding on every refresh would free a button
	# under a finger between its touch and its release.
	var key := ""
	for sp in specs:
		key += "%s|%s|%s|%s;" % [sp[0], sp[2] if sp.size() > 2 else false, sp[3] if sp.size() > 3 else true, sp[4] if sp.size() > 4 else ""]
	if key == _extra_key:
		return
	_extra_key = key
	for c in extra_row.get_children():
		c.queue_free()
	for sp in specs:
		var b := UI.button(str(sp[0]), sp[1])
		b.add_theme_font_size_override("font_size", 13)
		if sp.size() > 2 and sp[2]:
			b.toggle_mode = true
			b.set_pressed_no_signal(true)
		if sp.size() > 3:
			b.disabled = not sp[3]
		if sp.size() > 4:
			b.tooltip_text = str(sp[4])
		extra_row.add_child(b)
	extra_row.visible = not specs.is_empty()

## The orders as buttons, in the ruleset's order: each named with its size (quick, big,
## free), disabled with the reason as its tooltip when it can't be given now, pressed when
## it is the one picked. Rebuilt only when the list changes.
func set_orders(list: Array, current: String) -> void:
	var key := ""
	for o in list:
		key += "%s|%s|%s;" % [o.id, o.ok, o.get("why", "")]
	if key != _orders_key:
		_orders_key = key
		for id in order_ids:
			var old: Button = buttons.get("o_" + str(id))
			if old != null:
				old.queue_free()
			buttons.erase("o_" + str(id))
		order_ids = []
		var i := 0
		for o in list:
			var oid := str(o.id)
			var label := str(o.name)
			var size := str(o.get("size", ""))
			if size != "" and size != "quick":
				label += " (%s)" % size
			if not UI.touch and i < 9:
				label += " [%d]" % (i + 1)
			i += 1
			var b := UI.button(label, func(): order.emit(oid))
			b.name = "Btn_" + oid
			b.toggle_mode = true
			b.add_theme_font_size_override("font_size", 13)
			b.disabled = not bool(o.ok)
			b.tooltip_text = str(o.get("text", "")) if bool(o.ok) else str(o.get("why", ""))
			if pin_row != null and bool(o.get("pin", false)):
				pin_row.add_child(b)
			else:
				order_row.add_child(b)
				order_row.move_child(b, order_row.get_child_count() - 1 - _row_tail)
			buttons["o_" + oid] = b
			order_ids.append(oid)
	for id in order_ids:
		(buttons["o_" + str(id)] as Button).set_pressed_no_signal(str(id) == current)
	var sep: Control = order_row.get_node_or_null("Sep")
	if sep != null:
		sep.visible = not order_ids.is_empty()

## can_go: confirm enabled.
func show_orders(visible_: bool, can_go: bool = false, hint_bb: String = "") -> void:
	order_panel.visible = visible_
	if not visible_:
		return
	buttons["confirm"].disabled = not can_go
	var t := UI.words(hint_bb)
	if hint.text != t:
		hint.text = t

## rows: [{"weapon", "text" (bbcode), "can_cycle"}]
func show_targets(rows: Array) -> void:
	for c in target_rows.get_children():
		c.queue_free()
	for r in rows:
		var h := HBoxContainer.new()
		var lbl := UI.rich(13)
		lbl.text = r.text
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.custom_minimum_size.x = 120
		h.add_child(lbl)
		if r.get("can_cycle", false):
			var w: String = r.weapon
			var b := UI.button("switch", func(): cycle_weapon.emit(w))
			b.add_theme_font_size_override("font_size", 12)
			h.add_child(b)
		target_rows.add_child(h)

# ── Banner ───────────────────────────────────────────────────────────────────

func _build_banner() -> void:
	banner = UI.label("", 40, UI.ACCENT)
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.offset_left = -400
	banner.offset_right = 400
	banner.offset_top = 70
	banner.offset_bottom = 130
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.add_theme_constant_override("outline_size", 10)
	banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	banner.modulate.a = 0.0
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(banner)

func show_banner(text: String, color: Color = UI.ACCENT, hold: float = 1.2) -> void:
	banner.text = text
	banner.add_theme_color_override("font_color", color)
	if _banner_tween != null:
		_banner_tween.kill()
	_banner_tween = create_tween()
	banner.modulate.a = 0.0
	_banner_tween.tween_property(banner, "modulate:a", 1.0, 0.2)
	_banner_tween.tween_interval(hold)
	_banner_tween.tween_property(banner, "modulate:a", 0.0, 0.4)

# ── Questions for the side not acting ───────────────────────────────────────

func _build_question() -> void:
	question_panel = UI.panel(null, UI.BG_SOLID)
	question_panel.name = "Question"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	question_panel.add_child(v)
	question_text = UI.rich(16)
	question_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	question_text.custom_minimum_size.x = 450
	v.add_child(question_text)
	options_row = HFlowContainer.new()
	options_row.alignment = FlowContainer.ALIGNMENT_CENTER
	options_row.add_theme_constant_override("h_separation", 8)
	options_row.add_theme_constant_override("v_separation", 6)
	v.add_child(options_row)
	question_panel.visible = false
	add_child(question_panel)

## A question with its own buttons: options [[label, value], ...]; the answer comes back as
## the signal answered(value).
func ask(text_bb: String, options: Array) -> void:
	question_text.text = text_bb
	for c in options_row.get_children():
		options_row.remove_child(c)
		c.queue_free()
	var i := 0
	for o in options:
		var val: Variant = o[1]
		var b := UI.button(str(o[0]), func(): answered.emit(val), 120)
		b.name = "Btn_answer_%d" % i
		i += 1
		options_row.add_child(b)
	options_row.visible = true
	question_panel.visible = true

func close_question() -> void:
	question_panel.visible = false

# ── Dice during playback ─────────────────────────────────────────────────────

func _build_dice() -> void:
	dice_panel = UI.panel(null, Color(0.05, 0.06, 0.08, 0.9))
	dice_panel.name = "Dice"
	dice_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dice_text = UI.rich(15)
	dice_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	dice_text.fit_content = true
	dice_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dice_panel.add_child(dice_text)
	dice_panel.visible = false
	add_child(dice_panel)

## The dice an event rolled, under the top bar for a moment while it plays.
func show_dice(bb: String, hold: float = 1.6) -> void:
	if bb == "":
		return
	dice_text.text = bb
	dice_panel.visible = true
	dice_panel.reset_size()
	if _dice_tween != null:
		_dice_tween.kill()
	_dice_tween = create_tween()
	dice_panel.modulate.a = 1.0
	_dice_tween.tween_interval(hold)
	_dice_tween.tween_property(dice_panel, "modulate:a", 0.0, 0.3)
	_dice_tween.tween_callback(func(): dice_panel.visible = false)

# ── Tooltip ──────────────────────────────────────────────────────────────────

func _build_tooltip() -> void:
	tooltip = UI.panel(null, Color(0.05, 0.06, 0.08, 0.94))
	tooltip.name = "Tooltip"
	tooltip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tip_text = UI.rich(13)
	tip_text.autowrap_mode = TextServer.AUTOWRAP_OFF
	tooltip.add_child(tip_text)
	tooltip.visible = false
	add_child(tooltip)

func show_tooltip(bb: String, at: Vector2) -> void:
	if bb == "":
		tooltip.visible = false
		return
	tip_text.text = bb
	tooltip.visible = true
	tooltip.reset_size()
	var vp := get_viewport_rect().size
	var p := at + Vector2(18, 18)
	var s := tooltip.get_combined_minimum_size()
	if p.x + s.x > vp.x - 8:
		p.x = at.x - s.x - 18
	if p.y + s.y > vp.y - 8:
		p.y = at.y - s.y - 18
	tooltip.position = p

# ── Result ───────────────────────────────────────────────────────────────────

func _build_result() -> void:
	result_panel = UI.panel(null, UI.BG_SOLID)
	result_panel.name = "Result"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	result_panel.add_child(v)
	result_text = UI.rich(16)
	result_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_text.custom_minimum_size = Vector2(570, 0)
	v.add_child(result_text)
	var row := HFlowContainer.new()
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("h_separation", 8)
	row.add_theme_constant_override("v_separation", 6)
	row.add_child(UI.button("Play again", func(): result_choice.emit("again"), 150))
	row.add_child(UI.button("New setup", func(): result_choice.emit("setup"), 150))
	row.add_child(UI.button("Look at the table", func(): result_choice.emit("look"), 170))
	row.add_child(UI.button("Main menu", func(): result_choice.emit("menu"), 130))
	v.add_child(row)
	result_panel.visible = false
	add_child(result_panel)

func show_result(bb: String) -> void:
	result_text.text = bb
	result_panel.visible = true
	order_panel.visible = false
	question_panel.visible = false
