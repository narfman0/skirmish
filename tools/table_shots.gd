## Pictures of tables, hand-made or generated (under Xvfb, like tools/looks_shots.gd): each
## from the camera a battle starts with and from high over the middle; and the setup screen
## with the generator's choices and its look at the table.
##   ... -s res://tools/table_shots.gd -- out=<dir> [tables=gen:streets-tall-normal-36-3,highrise]
##       [sides=2] [scenario=scrap] [setup=1]
extends SceneTree

var out := "user://shots"
var main: Main

func _initialize() -> void:
	var opt := {"tables": "gen:streets-tall-normal-36-3", "sides": "2", "scenario": "scrap", "setup": "1", "seed": "5"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	out = opt.get("out", out)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await _frames(10)
	if opt.setup == "1":
		await _setup_shots(str(opt.tables).split(",")[0])
	var teams := ["bulwarks", "swifts", "mob", "gunhands"].slice(0, int(opt.sides))
	var humans: Array = []
	for i in int(opt.sides):
		humans.append(i == 0)
	for t in str(opt.tables).split(","):
		main.show_menu()
		await _frames(5)
		var p := main.play({"teams": teams, "budget": 800, "seed": int(opt.seed), "layout": t, "scenario": str(opt.scenario), "humans": humans, "deploy": "auto"})
		if p == null:
			print("could not start on ", t)
			continue
		p.speed_i = 2
		for i in 4000:
			if p._my_turn() and not p.playing:
				break
			await process_frame
		var name := t.replace("gen:", "gen_").replace(":", "_")
		await _frames(30)
		await _shot(name + "_default")
		var m := p.table.map
		p.cam.snap(TableView.world(m.size * 0.5), m.size.x * 1.25, p.cam.yaw)
		await _frames(40)
		await _shot(name + "_above")
	quit(0)

func _setup_shots(table: String) -> void:
	main.show_setup()
	await _frames(5)
	var ss := main.screen as SetupScreen
	if ss == null:
		print("no setup screen")
		return
	ss.map_pick.select(ss.map_pick.item_count - 1)
	ss.map_pick.item_selected.emit(ss.map_pick.selected)
	if table.begins_with("gen:"):
		ss._use_code(table.trim_prefix("gen:"))
	await _frames(20)
	await _shot("setup_generated")
	# Another, and three gangs (corners).
	(ss.find_child("GenAnother", true, false) as Button).pressed.emit()
	ss.sides_pick.select(1)
	ss._build_sides()
	await _frames(20)
	await _shot("setup_generated_3")

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := out.path_join(name + ".png")
	img.save_png(path)
	print("saved ", path, " ", img.get_size())
