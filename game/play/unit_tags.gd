## Name tags over the units, drawn in 2D so they stay crisp and the same size at any zoom:
## the unit's short name, then what the ruleset puts on its tag (health, models left,
## states in capitals). Units that have activated this round fade. Tags that would overlap
## are stacked upward, nearest the camera first, so every one stays readable.
class_name UnitTags
extends Control

var tags := {}  # unit id -> PanelContainer
## The colour of the height on a tag.
const HEIGHT_COLOR := Color(0.62, 0.8, 1.0)
## Words rising off units during playback: [{"id", "label", "age", "delay", "life"}].
var floaters: Array = []
## Unit names without the gang's shared first word ("Gang Leader" -> "Leader").
var short_names := {}

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

## Drops the first word most of a side's unit names share (a gang's name for itself), so
## tags stay short: "Gang Veteran Fighters" -> "Veteran Fighters".
static func shorten(units: Array, sides: int = 2) -> Dictionary:
	var out := {}
	for side in sides:
		var counts := {}
		var n := 0
		for u in units:
			if int(u.side) == side:
				n += 1
				var w: String = str(u.name).split(" ")[0]
				counts[w] = int(counts.get(w, 0)) + 1
		var common := ""
		for w in counts:
			if counts[w] * 2 >= n and n > 1 and (common == "" or counts[w] > counts[common]):
				common = w
		for u in units:
			if int(u.side) != side:
				continue
			var name := str(u.name)
			if common != "" and name.begins_with(common + " "):
				var rest := name.substr(common.length() + 1)
				# "Swift 2" stays itself: a bare number says nothing.
				if not rest.is_valid_int():
					name = rest
			out[int(u.id)] = name
	return out

func _tag(id: int) -> PanelContainer:
	if tags.has(id):
		return tags[id]
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.07, 0.72)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 1
	sb.content_margin_bottom = 2
	sb.border_width_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.autowrap_mode = TextServer.AUTOWRAP_OFF
	r.scroll_active = false
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_theme_font_size_override("normal_font_size", 13)
	r.add_theme_font_size_override("bold_font_size", 13)
	r.name = "Text"
	p.add_child(r)
	add_child(p)
	tags[id] = p
	return p

## A word or two that rises off a unit and fades (playback), drawn over the tags.
func add_floater(id: int, text: String, color: Color, delay: float = 0.0, size: int = 20) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.z_index = 5
	l.visible = false
	add_child(l)
	floaters.append({"id": id, "label": l, "age": 0.0, "delay": delay, "life": 1.7})

func clear_floaters() -> void:
	for f in floaters:
		f.label.queue_free()
	floaters.clear()

func _move_floaters(views: Dictionary, cam: Camera3D, delta: float) -> void:
	var keep: Array = []
	var placed: Array[Rect2] = []
	for f in floaters:
		f.age += delta
		var l: Label = f.label
		var t: float = f.age - f.delay
		if t >= f.life:
			l.queue_free()
			continue
		keep.append(f)
		var v: UnitView = views.get(f.id)
		if t < 0.0 or v == null:
			l.visible = false
			continue
		var head := v.global_position + Vector3.UP * 1.9 * TableView.INCH
		if cam.is_position_behind(head):
			l.visible = false
			continue
		l.visible = true
		var sz := l.get_combined_minimum_size()
		var r := Rect2(cam.unproject_position(head) - Vector2(sz.x * 0.5, 44.0 + sz.y + 30.0 * t), sz)
		# Words from units standing together stack instead of printing over each other.
		for guard in 8:
			var hit := false
			for q in placed:
				if q.intersects(r):
					r.position.y = q.position.y - sz.y - 2.0
					hit = true
			if not hit:
				break
		placed.append(r)
		l.position = r.position
		for b in blockers:
			if (b as Rect2).intersects(r):
				l.visible = false
				break
		l.modulate.a = clampf(1.0 - (t - f.life * 0.55) / (f.life * 0.45), 0.0, 1.0)
	floaters = keep

## Units that matter right now (the shooter and its targets while aiming); when set, the
## other tags fade so they don't hide the rings and lines on the table.
var focus: Array = []

## Panels' rects (canvas units): a tag that would touch one is not drawn, neither over it
## nor showing through it.
var blockers: Array = []

## Place every tag for this frame.
func sync(views: Dictionary, cam: Camera3D, sel: int, hover: int, delta: float = 0.0) -> void:
	_move_floaters(views, cam, delta)
	var items: Array = []
	for id in views:
		var v: UnitView = views[id]
		var p := _tag(id)
		if not v.visible or v.data.is_empty() or v.data.removed:
			p.visible = false
			continue
		var head := v.global_position + Vector3.UP * 1.9 * TableView.INCH * _height(v)
		if cam.is_position_behind(head):
			p.visible = false
			continue
		p.visible = true
		_fill(p, v, id == sel, id == hover)
		var sp := cam.unproject_position(head)
		var size := p.get_combined_minimum_size()
		items.append({"p": p, "rect": Rect2(sp - Vector2(size.x * 0.5, size.y), size), "y": sp.y, "front": id == sel or id == hover})
	# Nearest the camera (lowest on screen) first; the rest move up out of the way.
	items.sort_custom(func(a, b): return a.front if a.front != b.front else a.y > b.y)
	var placed: Array[Rect2] = []
	for it in items:
		var r: Rect2 = it.rect
		for guard in 12:
			var hit := false
			for q in placed:
				if q.grow(1.0).intersects(r):
					r.position.y = q.position.y - r.size.y - 2.0
					hit = true
			if not hit:
				break
		placed.append(r)
		var p: PanelContainer = it.p
		p.position = r.position
		p.size = r.size
		for b in blockers:
			if (b as Rect2).intersects(r):
				p.visible = false
				break

func _height(v: UnitView) -> float:
	var h := 1.0
	for f in v.figures:
		var b := f.get_node_or_null("Body")
		if b != null:
			h = maxf(h, b.scale.y)
	return h

func _fill(p: PanelContainer, v: UnitView, selected: bool, hovered: bool) -> void:
	var d := v.data
	var c: Color = UI.side_color(v.side)
	var t := "[color=#%s][b]%s[/b][/color]" % [UI.hex(c), short_names.get(v.id, d.name)]
	var extra := str(d.get("tag", ""))
	if extra != "":
		t += " " + UI.paint(extra)
	# Up off the ground: how high, so which storey or deck it is on reads at any camera.
	var z := float(d.get("z", 0.0))
	if z >= 0.6:
		t += " [color=#%s]%d\" up[/color]" % [UI.hex(HEIGHT_COLOR), roundi(z)]
	var r: RichTextLabel = p.get_node("Text")
	if r.text != t:
		r.text = t
	p.modulate.a = 0.5 if d.activated and not selected and not hovered else 1.0
	if not focus.is_empty() and not focus.has(v.id) and not hovered:
		p.modulate.a = 0.18
	var sb: StyleBoxFlat = p.get_theme_stylebox("panel")
	var edge: Color = Looks.SIDE_COLORS[v.side % Looks.SIDE_COLORS.size()]
	if selected:
		edge = Color(1.0, 0.95, 0.5)
	sb.border_color = edge
	p.z_index = 2 if selected or hovered else 0
