## A table seen from above, for the setup screen: every piece of a layout (docs/layouts.md)
## drawn flat, shaded by how high it stands, with storeys counted on buildings, ladders,
## stairs, cover and hazards marked, and the deployment zones in the sides' colours. It
## reads the layout through TTTerrain's shapes and names no ruleset.
class_name TablePreview
extends Control

var layout: Dictionary = {}
## [{"side", "rects": [[x, y, w, h]]}]
var zones: Array = []
var _font: Font

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = get_theme_default_font()

func set_table(l: Dictionary, z: Array = []) -> void:
	layout = l
	zones = z
	queue_redraw()

## Where table inches land in the control: [scale, offset].
func _fit() -> Array:
	var s: Array = layout.get("size", [36, 36])
	var w := float(s[0])
	var h := float(s[1])
	var k := minf(size.x / w, size.y / h)
	return [k, (size - Vector2(w, h) * k) * 0.5]

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.06, 0.07, 0.08))
	if layout.is_empty():
		draw_string(_font, Vector2(8, size.y * 0.5), "No table", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, UI.DIM)
		return
	var f := _fit()
	var k: float = f[0]
	var o: Vector2 = f[1]
	var s: Array = layout.get("size", [36, 36])
	var mat := Rect2(o, Vector2(float(s[0]), float(s[1])) * k)
	draw_rect(mat, Color(0.33, 0.31, 0.27))
	# A line every 6".
	for x in range(6, int(float(s[0])), 6):
		draw_line(o + Vector2(x, 0) * k, o + Vector2(x, float(s[1])) * k, Color(1, 1, 1, 0.06))
	for y in range(6, int(float(s[1])), 6):
		draw_line(o + Vector2(0, y) * k, o + Vector2(float(s[0]), y) * k, Color(1, 1, 1, 0.06))
	for z in zones:
		var col: Color = Looks.SIDE_COLORS[int(z.side) % Looks.SIDE_COLORS.size()]
		for r in z.rects:
			var rr := Rect2(o + Vector2(float(r[0]), float(r[1])) * k, Vector2(float(r[2]), float(r[3])) * k)
			draw_rect(rr, Color(col.r, col.g, col.b, 0.16))
			draw_rect(rr, Color(col.r, col.g, col.b, 0.8), false, 1.5)
	var pieces: Array = (layout.get("pieces", []) as Array).duplicate()
	# Low things first, so what stands higher is drawn over them.
	pieces.sort_custom(func(a, b): return _order(a) < _order(b))
	for p in pieces:
		var poly := TTTerrain.shape_polygon(p)
		var pts := PackedVector2Array()
		for q in poly:
			pts.append(o + q * k)
		var col := _colour(p)
		draw_colored_polygon(pts, col)
		var edge := pts.duplicate()
		edge.append(pts[0])
		draw_polyline(edge, col.darkened(0.5), 1.0)
		var tr: Array = p.get("traits", [])
		if p.has("floors"):
			var n := (p.floors as Array).size() + 1
			var c := _centre(pts)
			var t := "%d" % n
			draw_string(_font, c + Vector2(-4, 5), t, HORIZONTAL_ALIGNMENT_LEFT, -1, clampi(int(k * 1.4), 10, 18), Color.WHITE)
		elif p.has("slope"):
			# Stairs: a line from the low end to the high end.
			var sl: Array = p.slope
			var rot := deg_to_rad(float(p.get("rotation", 0.0)))
			var ax := Vector2.RIGHT.rotated(rot)
			var c := _centre(pts)
			var half := float(p.size[0]) * 0.5 * k * 0.8
			var dir := ax if float(sl[1]) >= float(sl[0]) else -ax
			draw_line(c - dir * half, c + dir * half, Color(1, 1, 1, 0.8), 1.5)
			draw_circle(c + dir * half, 2.0, Color.WHITE)
		elif tr.has("ladder"):
			draw_rect(Rect2(_centre(pts) - Vector2(2, 2), Vector2(4, 4)), Color(1, 0.9, 0.2))
	draw_rect(mat, Color(0, 0, 0, 0.8), false, 2.0)

static func _order(p: Dictionary) -> float:
	var tr: Array = p.get("traits", [])
	if tr.has("ladder"):
		return 100.0
	return float(p.get("base", 0.0)) + float(p.get("height", 0.0)) * 0.01

static func _centre(pts: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for q in pts:
		c += q
	return c / maxi(1, pts.size())

## Ground cover green, hazards violet, walls grey, stairs pale blue, ladders yellow; things
## to stand on from sand (low) to red (five storeys); decks on legs blue.
static func _colour(p: Dictionary) -> Color:
	var tr: Array = p.get("traits", [])
	var h := float(p.get("height", 0.0))
	if tr.has("ladder"):
		return Color(1, 0.85, 0.2)
	if tr.has("hazard") or tr.has("dangerous"):
		return Color(0.7, 0.25, 0.7)
	if p.has("slope"):
		return Color(0.6, 0.8, 0.95)
	if p.has("floors"):
		return Color(0.85, 0.62, 0.38).lerp(Color(0.85, 0.22, 0.18), clampf((h - 6.0) / 9.0, 0.0, 1.0))
	if tr.has("elevated") and float(p.get("base", 0.0)) >= 1.5:
		return Color(0.35, 0.6, 0.85)
	if tr.has("elevated"):
		return Color(0.72, 0.68, 0.42).lerp(Color(0.9, 0.55, 0.3), clampf((h - 1.0) / 5.0, 0.0, 1.0))
	if tr.has("impassable"):
		return Color(0.5, 0.5, 0.52).lerp(Color(0.72, 0.72, 0.75), clampf(h / 3.5, 0.0, 1.0))
	if tr.has("blocks_sight"):
		return Color(0.55, 0.45, 0.38)
	if tr.has("cover"):
		return Color(0.36, 0.5, 0.3)
	return Color(0.45, 0.45, 0.4)
