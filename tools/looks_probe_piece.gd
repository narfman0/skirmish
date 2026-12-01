## Probe: one layout piece alone under the table's light, for chasing a look problem.
##   ... -s res://tools/looks_probe_piece.gd -- out=<png> map=outskirts piece=dome2 [lamps=0]
extends SceneTree

func _initialize() -> void:
	var opt := {"out": "user://piece.png", "map": "outskirts", "piece": "", "lamps": "1"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	await process_frame
	var map := TableMap.load_named(opt.map)
	var tv := TableView.new()
	root.add_child(tv)
	if opt.get("all", "0") == "1":
		tv.build(map)
		if opt.lamps == "0":
			for l in tv.lamps:
				l.visible = false
		await process_frame
	tv.map = map
	if opt.get("all", "0") != "1":
		tv._build_environment()
		tv._build_mat()
	var target: TableMap.Piece = map.pieces[0]
	for p in map.pieces:
		if p.id == opt.piece:
			target = p
	var holder := Node3D.new()
	holder.position = TableView.world(target.at)
	tv.add_child(holder)
	var look := Looks.terrain(target)
	holder.add_child(look)
	Looks.make_cuttable(look)
	if opt.lamps == "1":
		tv._place_lamps()
	for mi: MeshInstance3D in look.find_children("*", "MeshInstance3D", true, false):
		var m := mi.material_override
		print(mi.name, " ", m.get_class() if m != null else "none", " ", (m as ShaderMaterial).get_shader_parameter("tint") if m is ShaderMaterial else "", " emit ", (m as ShaderMaterial).get_shader_parameter("emission") if m is ShaderMaterial else "")
	var cam := Camera3D.new()
	root.add_child(cam)
	await process_frame
	var c := holder.position
	cam.look_at_from_position(c + Vector3(6, 6, 6), c + Vector3(0, 1, 0))
	for i in 20:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(opt.out)
	quit(0)
