## The look of the table, headless: the open look's terrain keeps to each piece's footprint
## and takes part in the cut-away, figures share one material and show their unit's state,
## gear comes from a weapon's numbers, the open look is what a headless run uses, and wound
## marks follow wounds.
extends TTTest

const I := TableView.INCH

## Bounds of the meshes under a node, in its space; lamps (bulbs and halos over a door, off
## the wall) and particles are left out, as they stand outside on purpose and are flat.
func _bounds(n: Node, xf: Transform3D, out: Array) -> void:
	if n.name.begins_with("Lamp"):
		return
	if n is Node3D:
		xf = xf * (n as Node3D).transform
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var b: AABB = xf * (n as MeshInstance3D).get_aabb()
		out[0] = b if out[0] == null else (out[0] as AABB).merge(b)
	for c in n.get_children():
		_bounds(c, xf, out)

func test_every_piece_is_drawn_inside_its_footprint() -> void:
	var pieces := 0
	for m in TableMap.available():
		var map := TableMap.load_named(m)
		for p in map.pieces:
			var look := TerrainKit.build(p)
			var out: Array = [null]
			_bounds(look, Transform3D.IDENTITY, out)
			look.free()
			if out[0] == null:
				continue  # mud: the footprint alone
			pieces += 1
			var b: AABB = out[0]
			var half := (Vector2(p.radius, p.radius) if p.shape == "circle" else p.size * 0.5) * I
			# A quarter inch of trim (sills, frames, flanges) may stand proud of a wall.
			var tol := 0.3 * I
			ok(b.position.x >= -half.x - tol and b.end.x <= half.x + tol and b.position.z >= -half.y - tol and b.end.z <= half.y + tol,
				"%s %s (%s): drawn %s..%s, footprint +-%s" % [m, p.id, p.look, Vector2(b.position.x, b.position.z) / I, Vector2(b.end.x, b.end.z) / I, half / I])
			if p.has_trait("blocks_sight") or p.has_trait("elevated"):
				ok(b.end.y >= p.height * I * 0.95, "%s %s (%s): reaches its height %.1f\" (drawn %.2f\")" % [m, p.id, p.look, p.height, b.end.y / I])
	ok(pieces > 100, "pieces checked (%d)" % pieces)

func test_every_terrain_mesh_takes_part_in_the_cut_away() -> void:
	var map := TableMap.load_named("towers")
	for p in map.pieces:
		var look := TerrainKit.build(p)
		var mats := Looks.make_cuttable(look)
		var stack: Array = [look]
		while not stack.is_empty():
			var n: Node = stack.pop_back()
			if n.name.begins_with("Lamp"):
				continue
			stack.append_array(n.get_children())
			if n is MeshInstance3D:
				var m := (n as MeshInstance3D).material_override as ShaderMaterial
				ok(m != null and m.shader == Looks.CUT_SHADER and mats.has(m), "%s: %s cuts away" % [p.id, n.name])
		# A cut takes effect on the piece's own copies, not on the shared materials.
		for m in mats:
			(m as ShaderMaterial).set_shader_parameter("cut", 1.0)
		var shared: Variant = Looks.surf("concrete").get_shader_parameter("cut")
		ok(shared == null or float(shared) > 9999.0, "shared material untouched")
		look.free()

func _unit(weapons: Array) -> Dictionary:
	return {"id": 7, "name": "Sample Fighters", "weapons": weapons}

func test_figures_share_one_material_and_show_their_state() -> void:
	var u := _unit([{"name": "Gun", "range": 24, "attacks": 1, "rules": []}])
	var a := Looks.figure(u, {"look": {"kind": "plain", "gear": ["rifle"]}}, 0, 0)
	var b := Looks.figure(u, {"look": {"kind": "tough", "gear": ["rifle"]}}, 1, 1)
	var ma := (a.get_node("Body/Mesh") as MeshInstance3D).material_override
	var mb := (b.get_node("Body/Mesh") as MeshInstance3D).material_override
	ok(ma == mb and ma == Looks.figure_material(), "one shared material for every figure")
	ok(ma.next_pass != null, "with its outline pass")
	eq(Looks.figure_get(a, "team"), Looks.SIDE_COLORS[0], "side A's colour")
	eq(Looks.figure_get(b, "team"), Looks.SIDE_COLORS[1], "side B's colour")
	Looks.dim_figure(a, true)
	eq(float(Looks.figure_get(a, "dim")), 1.0, "activated: dimmed")
	Looks.dim_figure(a, false)
	eq(float(Looks.figure_get(a, "dim")), 0.0, "and back")
	ok((b.get_node("Body") as Node3D).scale.y > (a.get_node("Body") as Node3D).scale.y, "a tough figure stands bigger")
	ok(FigureKit.mesh(FigureKit.recipe(u, {"tough": 1}, "shooter", 0)) == FigureKit.mesh(FigureKit.recipe(u, {"tough": 1}, "shooter", 0)), "meshes are cached by recipe")
	a.free()
	b.free()

func test_figures_hold_what_the_ruleset_says() -> void:
	var G := FigureKit.Gear
	for c in [["rifle", G.RIFLE], ["long_rifle", G.LONG_RIFLE], ["heavy_gun", G.HEAVY_GUN], ["launcher", G.LAUNCHER],
			["pistol", G.PISTOL], ["blade", G.BLADE], ["heavy_blade", G.HEAVY_BLADE], ["fists", G.FISTS]]:
		eq(int(FigureKit.gear_of({}, {"look": {"gear": [c[0]]}})[0]), int(c[1]), "%s in hand" % c[0])
	eq(FigureKit.gear_of({}, {"look": {"gear": ["blade", "pistol"]}}), [G.BLADE, G.PISTOL], "a blade in hand, a pistol in the other")
	eq(int(FigureKit.gear_of({}, {})[0]), G.FISTS, "nothing said: fists")
	eq(Looks.figure_key({}, {"look": {"kind": "hero", "gear": ["pistol"]}}), "hero", "a hero")
	eq(Looks.figure_key({}, {"look": {"kind": "plain", "gear": ["rifle"]}}), "shooter", "a plain fighter with a gun shoots")
	eq(Looks.figure_key({}, {"look": {"kind": "plain", "gear": ["blade"]}}), "brawler", "with a blade, a brawler")
	# Turf says it from the fighter's role, armour and weapons.
	var r := TurfRules.new()
	var cases := [
		["gunhands", "gun_boss", ["machine_gun", "pistol"], [], "hero", ["heavy_gun"]],
		["swifts", "swift", ["long_rifle"], [], "plain", ["long_rifle"]],
		["bruisers", "bruiser", ["axe", "pistol"], ["plate_vest"], "tough", ["heavy_blade", "pistol"]],
		["bulwarks", "bulwark", ["blade"], ["full_plate", "shield"], "big", ["blade"]],
		["mob", "mobber", [], [], "plain", ["fists"]],
	]
	for c in cases:
		var roster := {"gang": c[0], "name": "x", "fighters": []}
		var e := {"uid": "f1", "type": c[1], "name": "x", "gear": c[2] + c[3]}
		var f := TurfGang.build_fighter(roster, e, 0, r.data)
		var lk := TurfView.look(r, f)
		eq(lk.kind, c[4], "%s: a %s figure" % [c[1], c[4]])
		eq(lk.gear, c[5], "%s: holds %s" % [c[1], str(c[5])])

func test_a_headless_run_uses_the_open_look() -> void:
	Looks._ensure_look()
	eq(Looks.look_mode, "open", "headless: the open look, fetched files or not")
	for k in Looks.overrides:
		ok(false, "nothing registered over the open look (%s)" % k)

func _snapshot(wounds: int) -> Dictionary:
	return {"id": 3, "side": 0, "name": "Sample Brute", "pos": [10.0, 10.0], "z": 0.0, "removed": false, "activated": false,
		"shaken": false, "size": 1, "start_size": 1, "formation": [[10.0, 10.0, 0.0]], "weapons": [],
		"models": [{"hp": 6 - wounds, "hp_max": 6, "look": {"kind": "big", "gear": ["fists"]}}]}

func test_wounds_and_rings_show_on_the_figures() -> void:
	var v := UnitView.new()
	v.setup(_snapshot(0))
	eq(v.figures.size(), 1, "one figure")
	ok(v.figures[0].get_node_or_null("WoundArc") == null, "unhurt: no wound marks")
	v.apply_hp([2])
	var arc: Node = v.figures[0].get_node_or_null("WoundArc")
	ok(arc != null, "wounded: marks on the base")
	if arc != null:
		eq(arc.get_child_count(), 6, "a notch per wound it can take")
		var red := 0
		for c in arc.get_children():
			if ((c as MeshInstance3D).material_override as StandardMaterial3D).albedo_color == Looks.BAD:
				red += 1
		eq(red, 4, "the wounds taken lit red")
	v.set_ring("selected")
	eq(Looks.figure_get(v.figures[0], "outline"), Looks.outline_for("selected")[0], "selected: gold outline")
	v.set_ring("")
	eq(Looks.figure_get(v.figures[0], "outline"), Looks.outline_for("")[0], "and back to ink")
	var d := _snapshot(0)
	d["pose"] = "cower"
	d["outline"] = "shaken"
	v.show_state(d, true)
	eq((Looks.figure_get(v.figures[0], "pose") as Vector4).x, 1.0, "Shaken: cowering")
	eq(Looks.figure_get(v.figures[0], "outline"), Looks.outline_for("shaken")[0], "Shaken: an amber outline")
	v.set_ring("selected")
	eq(Looks.figure_get(v.figures[0], "outline"), Looks.outline_for("selected")[0], "selection outranks it")
	v.free()

## Each code-built piece is merged to a mesh per material, so a table is a few hundred
## draws rather than thousands, with the same bounds.
func test_pieces_are_merged_into_few_meshes() -> void:
	var map := TableMap.load_named("towers")
	var before := 0
	var after := 0
	for p in map.pieces:
		var raw := TerrainKit.build(p)
		var merged := Looks.terrain(p)
		var a: Array = [null]
		var b: Array = [null]
		_bounds(raw, Transform3D.IDENTITY, a)
		_bounds(merged, Transform3D.IDENTITY, b)
		if a[0] != null:
			# The merged mesh is measured from its vertices, so it may be tighter, never larger.
			ok((a[0] as AABB).grow(0.001).encloses(b[0]), "%s: merging keeps it within its bounds" % p.id)
		before += raw.find_children("*", "MeshInstance3D", true, false).size()
		after += merged.find_children("*", "MeshInstance3D", true, false).size()
		raw.free()
		merged.free()
	ok(after * 3 < before, "meshes on Gantry Works: %d merged from %d" % [after, before])

func test_bright_tints_get_their_own_materials() -> void:
	var a := Looks.surf("plain", Color(1.2, 1.22, 1.25))
	var b := Looks.surf("plain", Color(1.87, 3.4, 1.02))
	ok(a != b, "two tints over 1 are two materials")
	eq(a.get_shader_parameter("tint"), Color(1.2, 1.22, 1.25), "each keeps its own tint")
