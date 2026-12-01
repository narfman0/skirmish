## The client's look for 2D: one theme and a few builders, so screens stay short.
##
## Size: the canvas is scaled by the screen's physical size, not by a fixed number (fit()):
## its short side holds about UNITS_PER_INCH units per inch, between 400 (a phone) and
## 720 (a monitor: the 1280 x 720 the screens were laid out for). So text is as big to the
## eye on a phone as on a desktop, and a phone gets a smaller canvas: "compact" screens
## lay themselves out for it. On a touch screen buttons are taller, for a thumb.
class_name UI
extends RefCounted

const UNITS_PER_INCH := 110.0
const MIN_UNITS := 400.0
const MAX_UNITS := 720.0
## A touch screen is used: bigger buttons, touch hints, no hover.
static var touch := false
## The canvas is small (a phone): screens drop what they can and stack their panels.
static var compact := false
## Pixels per canvas unit, as fit() last set it.
static var scale := 1.0
## Dots per inch to assume instead of the screen's (screenshot tools: ui_dpi=400 makes a
## 2340 x 1080 window look as it would on a phone); 0 for the screen's own.
static var dpi_override := 0.0

## Reads the command line once: touch=1 forces touch mode, ui_dpi=<n> the screen density.
static func configure() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2 and kv[0] == "touch":
			touch = kv[1] == "1"
		elif kv.size() == 2 and kv[0] == "ui_dpi":
			dpi_override = float(kv[1])
	if not touch:
		touch = DisplayServer.is_touchscreen_available()
	_theme = null

## The screen's density in dots per inch, as best it can be told.
static func screen_dpi() -> float:
	if dpi_override > 0.0:
		return dpi_override
	var dpi := float(DisplayServer.screen_get_dpi())
	if OS.has_feature("web"):
		# Browsers report 96 per CSS pixel; a phone's CSS pixel is nearer 1/160 inch.
		var ratio := maxf(1.0, DisplayServer.screen_get_scale())
		dpi = (160.0 if touch else 96.0) * ratio
	return dpi if dpi > 0.0 else 96.0

## Sets the window's canvas so its short side holds UNITS_PER_INCH units per inch.
static func fit(win: Window) -> void:
	var px := Vector2(win.size)
	if px.x < 1.0 or px.y < 1.0:
		return
	var size := canvas_for(px, screen_dpi())
	scale = minf(px.x, px.y) / minf(float(size.x), float(size.y))
	win.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	win.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	if win.content_scale_size != size:
		win.content_scale_size = size
	compact = size.y < 560 or size.x < 1000

## The canvas for a window of px pixels on a screen of dpi dots per inch: its short side
## UNITS_PER_INCH units an inch, kept between MIN_UNITS and MAX_UNITS.
static func canvas_for(px: Vector2, dpi: float) -> Vector2i:
	var short := minf(px.x, px.y)
	var units := clampf(short / maxf(1.0, dpi) * UNITS_PER_INCH, MIN_UNITS, MAX_UNITS)
	var s := short / units
	return Vector2i(maxi(1, roundi(px.x / s)), maxi(1, roundi(px.y / s)))

## The canvas is taller than wide (a phone held upright).
static func portrait(win: Window) -> bool:
	return win.size.y > win.size.x

const BG := Color(0.07, 0.08, 0.1, 0.9)
const BG_SOLID := Color(0.08, 0.09, 0.11)
const EDGE := Color(0.3, 0.33, 0.38)
const TEXT := Color(0.92, 0.92, 0.9)
const DIM := Color(0.62, 0.64, 0.66)
const ACCENT := Color(1.0, 0.82, 0.35)

static var _theme: Theme

static func theme() -> Theme:
	if _theme != null:
		return _theme
	var t := Theme.new()
	t.default_font_size = 15
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.5, 0.5))
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "Panel", panel_box())
	t.set_stylebox("normal", "Button", button_box(Color(0.16, 0.18, 0.22)))
	t.set_stylebox("hover", "Button", button_box(Color(0.24, 0.27, 0.33)))
	t.set_stylebox("pressed", "Button", button_box(Color(0.35, 0.3, 0.15), ACCENT))
	t.set_stylebox("disabled", "Button", button_box(Color(0.12, 0.13, 0.15)))
	t.set_stylebox("focus", "Button", button_box(Color(0, 0, 0, 0), ACCENT))
	t.set_stylebox("normal", "OptionButton", button_box(Color(0.16, 0.18, 0.22)))
	t.set_stylebox("hover", "OptionButton", button_box(Color(0.24, 0.27, 0.33)))
	t.set_stylebox("pressed", "OptionButton", button_box(Color(0.24, 0.27, 0.33)))
	t.set_stylebox("focus", "OptionButton", button_box(Color(0, 0, 0, 0), ACCENT))
	t.set_stylebox("normal", "LineEdit", button_box(Color(0.12, 0.13, 0.16)))
	t.set_stylebox("focus", "LineEdit", button_box(Color(0.12, 0.13, 0.16), ACCENT))
	t.set_stylebox("panel", "PopupMenu", panel_box(BG_SOLID))
	t.set_color("font_color", "RichTextLabel", TEXT)
	t.set_constant("separation", "VBoxContainer", 6)
	t.set_constant("separation", "HBoxContainer", 8)
	_theme = t
	return t

static func panel_box(c: Color = BG) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.border_color = EDGE
	s.set_border_width_all(1)
	s.set_corner_radius_all(6)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s

static func button_box(c: Color, edge: Color = EDGE) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.border_color = edge
	s.set_border_width_all(1)
	s.set_corner_radius_all(5)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 10 if touch else 5
	s.content_margin_bottom = 10 if touch else 5
	return s

static func label(text: String, size: int = 15, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l

static func button(text: String, on_press: Callable, min_w: float = 0.0) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if min_w > 0.0:
		b.custom_minimum_size.x = min_w
	b.pressed.connect(on_press)
	return b

static func panel(child: Control = null, c: Color = BG) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel_box(c))
	if child != null:
		p.add_child(child)
	return p

static func rich(size: int = 14) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.selection_enabled = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

## Words for the input in use: on a touch screen "click" becomes "tap", and keys are
## named by their buttons.
static func words(t: String) -> String:
	if not touch:
		return t
	for pair in [[", or press Tab", ", or tap Next unit"], [" (Shift-click a second target to split fire)", " (switch a weapon's target below to split fire)"],
			["Press Go", "Tap Go"], ["Click", "Tap"], ["click", "tap"], ["Clicking", "Tapping"]]:
		t = t.replace(pair[0], pair[1])
	return t

static func hex(c: Color) -> String:
	return c.to_html(false)

static func side_color(side: int) -> Color:
	return Looks.SIDE_LIGHT[side % Looks.SIDE_LIGHT.size()] if side >= 0 else Looks.NEUTRAL

## A colour a ruleset names in its words: side0..side3, good, bad, warn, dim, accent.
static func named_color(n: String) -> Color:
	if n.begins_with("side"):
		return side_color(int(n.substr(4)))
	match n:
		"good":
			return Looks.GOOD
		"bad":
			return Looks.BAD
		"warn":
			return Looks.WARN
		"dim":
			return DIM
		"accent":
			return ACCENT
	return Color(0.92, 0.92, 0.9)

## A ruleset's bbcode with its colour names turned into this screen's colours.
static func paint(t: String) -> String:
	if not t.contains("[color="):
		return t
	for n in ["side0", "side1", "side2", "side3", "good", "bad", "warn", "dim", "accent"]:
		t = t.replace("[color=%s]" % n, "[color=#%s]" % hex(named_color(n)))
	return t

static func pct(p: float) -> String:
	return "%d%%" % int(round(p * 100.0))
