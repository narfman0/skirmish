## A contact sheet of the figures, for judging them side by side (both looks), under Xvfb:
##   xvfb-run -n 205 -s "-screen 0 1920x1080x24" tools/client_godot.sh --resolution 1920x1080 \
##       -s res://tools/looks_sheet.gd -- out=<dir> [look=owner|open]
## Writes figures.png (and with close=1 figures_close*.png, nearer): every kind of fighter with each kind of gear, both sides, and on the
## far row one activated, one Shaken and one selected, lit by the table's own environment.
extends SceneTree

var out := "user://sheet"

func _initialize() -> void:
	var close := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.substr(4)
		if arg == "close=1":
			close = true
	DirAccess.make_dir_recursive_absolute(out)
	await process_frame
	var tv := TableView.new()
	root.add_child(tv)
	var m := TableMap.new()
	m.size = Vector2(24, 12)
	m.deploy_depth = 3.0
	tv.map = m
	tv._build_environment()
	tv._build_mat()
	var I := TableView.INCH
	var cam := Camera3D.new()
	cam.fov = 40.0
	root.add_child(cam)
	var kinds := [["hero", 1, 0], ["big", 6, 0], ["tough", 3, 0], ["shooter", 1, 24], ["shooter", 1, 12], ["shooter", 1, 36],
		["shooter", 1, -1], ["brawler", 1, 0], ["brawler", 1, -2], ["brawler", 1, -3]]
	var row := 0
	for side in 2:
		for k in kinds.size():
			var spec: Array = kinds[k]
			var weapons: Array = []
			var r := int(spec[2])
			if r > 0:
				weapons.append({"name": "gun", "range": r, "attacks": 1 if r != 36 else 1, "rules": []})
			elif r == -1:
				weapons.append({"name": "gun", "range": 24, "attacks": 1, "rules": ["Blast(3)"]})
			elif r == -2:
				weapons.append({"name": "blade", "range": 0, "attacks": 2, "rules": []})
			elif r == -3:
				weapons.append({"name": "blade", "range": 0, "attacks": 3, "rules": []})
			if spec[0] in ["hero", "big", "tough"]:
				weapons.append({"name": "gun", "range": 18 if spec[0] != "big" else 24, "attacks": 3 if spec[0] == "big" else 1, "rules": []})
			var unit := {"id": k + side * 20, "name": "Sample %d" % k, "weapons": weapons}
			var model := {"tough": spec[1], "hero": spec[0] == "hero", "weapons": []}
			var f := Looks.figure(unit, model, side, k)
			f.position = Vector3((k - 4.5) * 1.6 * I + 12 * I, 0, (3.5 + side * 3.2) * I)
			f.rotation.y = 0.35
			root.add_child(f)
			if side == 1 and k == 1:
				Looks.dim_figure(f, true)
			if side == 1 and k == 3:
				Looks.figure_set(f, "pose", Vector4(1, 0, 0, 0))
			if side == 1 and k == 7:
				Looks.figure_set(f, "outline", Looks.outline_for("selected")[0])
				Looks.figure_set(f, "outline_px", Looks.outline_for("selected")[1])
	for i in 5:
		await process_frame
	cam.look_at_from_position(Vector3(12 * I, 7.5 * I, 15.5 * I), Vector3(12 * I, 0.6 * I, 5.0 * I))
	for i in 30:
		await process_frame
	await _shot("figures")
	if close:
		# Close in on side B's front row, from the front and a little above.
		cam.look_at_from_position(Vector3(7 * I, 2.2 * I, 10.5 * I), Vector3(7 * I, 0.7 * I, 6.7 * I))
		await _shot("figures_close")
		cam.look_at_from_position(Vector3(15.5 * I, 2.2 * I, 10.5 * I), Vector3(15.5 * I, 0.7 * I, 6.7 * I))
		await _shot("figures_close2")
	quit(0)

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("saved ", out.path_join(name + ".png"))
