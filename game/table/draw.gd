## Flat marks on the table for the screen: ribbons along paths, rings, discs and filled
## footprints. Built as plain triangle meshes (they draw the same under the Compatibility
## renderer). Points are world positions; width is in world units.
class_name Draw
extends RefCounted

## A flat strip along the points, `width` wide, `lift` above them.
static func ribbon(points: PackedVector3Array, width: float, color: Color, closed: bool = false, lift: float = 0.02, on_top: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ribbon_mesh(points, width, closed, lift)
	mi.material_override = Looks.unshaded(color, on_top)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

static func ribbon_mesh(points: PackedVector3Array, width: float, closed: bool = false, lift: float = 0.02) -> ArrayMesh:
	var am := ArrayMesh.new()
	var n := points.size()
	if n < 2:
		return am
	var verts := PackedVector3Array()
	var count := n + (1 if closed else 0)
	for i in count:
		var p := points[i % n]
		var prev := points[(i - 1 + n) % n] if (i > 0 or closed) else p
		var next := points[(i + 1) % n] if (i < n - 1 or closed) else p
		var dir := Vector3(next.x - prev.x, 0, next.z - prev.z)
		if dir.length() < 1e-6:
			dir = Vector3(1, 0, 0)
		dir = dir.normalized()
		var side := Vector3(-dir.z, 0, dir.x) * width * 0.5
		verts.append(p + side + Vector3.UP * lift)
		verts.append(p - side + Vector3.UP * lift)
	var tris := PackedVector3Array()
	for i in count - 1:
		var a := verts[i * 2]
		var b := verts[i * 2 + 1]
		var c := verts[i * 2 + 2]
		var d := verts[i * 2 + 3]
		tris.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tris
	var normals := PackedVector3Array()
	normals.resize(tris.size())
	normals.fill(Vector3.UP)
	arrays[Mesh.ARRAY_NORMAL] = normals
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return am

static func circle_points(center: Vector3, r: float, segs: int = 64) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in segs:
		var a := TAU * i / segs
		out.append(center + Vector3(cos(a) * r, 0, sin(a) * r))
	return out

static func ring(center: Vector3, r: float, width: float, color: Color, lift: float = 0.02, on_top: bool = false) -> MeshInstance3D:
	return ribbon(circle_points(center, r, maxi(24, int(r * 12.0))), width, color, true, lift, on_top)

## A dashed ring: every other piece of a ring.
static func dashed_ring(center: Vector3, r: float, width: float, color: Color, dashes: int = 32, lift: float = 0.02) -> Node3D:
	var root := Node3D.new()
	for i in dashes:
		var pts := PackedVector3Array()
		for k in 4:
			var a := TAU * (i + k / 3.0 * 0.55) / dashes
			pts.append(center + Vector3(cos(a) * r, 0, sin(a) * r))
		root.add_child(ribbon(pts, width, color, false, lift))
	return root

## A filled flat polygon (convex), `lift` above y.
static func fill(points: PackedVector3Array, color: Color, lift: float = 0.01) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var am := ArrayMesh.new()
	var tris := PackedVector3Array()
	for i in range(1, points.size() - 1):
		tris.append_array([points[0], points[i], points[i + 1]])
	for i in tris.size():
		tris[i] += Vector3.UP * lift
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = tris
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = am
	mi.material_override = Looks.unshaded(color)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## A table path ([[x, y], ...] in inches) as world points.
## Table points [x, y] or [x, y, height] as world points, lifted h inches.
static func path_points(path: Array, h: float = 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for p in path:
		var z := float(p[2]) if (p as Array).size() > 2 else 0.0
		out.append(TableView.world(Vector2(float(p[0]), float(p[1])), z + h))
	return out

## A word floating at a world point, drawn over everything, always facing the camera.
static func label(text: String, at: Vector3, color: Color = Color.WHITE, size: int = 22) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.fixed_size = true
	l.pixel_size = 0.00085
	l.font_size = size
	l.outline_size = 9
	l.outline_modulate = Color(0, 0, 0, 0.9)
	l.modulate = color
	l.no_depth_test = true
	l.render_priority = 6
	l.outline_render_priority = 5
	l.position = at
	return l

## A thin upright line from a to b (world points), drawn over everything.
static func pole(a: Vector3, b: Vector3, width: float, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = width * 0.5
	cm.bottom_radius = width * 0.5
	cm.height = maxf(0.001, a.distance_to(b))
	cm.radial_segments = 6
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = Looks.unshaded(color, true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = (a + b) * 0.5
	return mi
