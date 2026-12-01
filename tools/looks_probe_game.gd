## Probe: a battle's opening view of one layout, then the same with each kind of light off,
## to see which light does what. Writes <out>/game_<step>.png.
extends SceneTree

func _initialize() -> void:
	var opt := {"out": "user://probe", "map": "docks"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var main: Main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var p := main.play({"teams": ["swifts", "shades"], "budget": 800, "seed": 5, "layout": opt.map, "scenario": "scrap", "humans": [true, true], "deploy": "auto"})
	for i in 4000:
		if p._my_turn() and not p.playing:
			break
		await process_frame
	p.fake_mouse = Vector2(4, 4)
	p.cam.snap(TableView.world(Vector2(24, 24)), 14.0, PI)
	for i in 20:
		await process_frame
	await _shot(opt.out, "all")
	for l in p.table.lamps:
		l.visible = false
	await _shot(opt.out, "no_lamps")
	for t in p.table.find_children("Terrain_dome", "Node3D", true, false):
		for mi: MeshInstance3D in t.find_children("*", "MeshInstance3D", true, false):
			var m := mi.material_override
			if m is ShaderMaterial:
				var sm := m as ShaderMaterial
				print("dome mesh ", mi.name, " tint ", sm.get_shader_parameter("tint"), " emit ", sm.get_shader_parameter("emission"), " cut ", sm.get_shader_parameter("cut"), " tex ", sm.get_shader_parameter("albedo_tex"))
			else:
				print("dome mesh ", mi.name, " ", m)
	for n in p.table.find_children("*", "DirectionalLight3D", true, false):
		print("dir light ", n.name, " ", (n as DirectionalLight3D).light_color, " ", (n as DirectionalLight3D).light_energy)
	for n in root.find_children("*", "Light3D", true, false):
		if n.is_visible_in_tree():
			print("light ", n.get_path(), " ", (n as Light3D).light_color, " ", (n as Light3D).light_energy)
	quit(0)

func _shot(out: String, name: String) -> void:
	for i in 5:
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(out)
	root.get_viewport().get_texture().get_image().save_png(out.path_join("game_" + name + ".png"))
