## Pictures of doors (under Xvfb, like tools/storey_shots.gd): each hand-made table with
## buildings, close in on a door shut and then with every door open; on the first table a
## move preview through a shut door (the 2" it costs), the order bar's Shut door choice, the
## same move with the door shut behind, and the door the move opened, after it.
##   ... -s res://tools/door_shots.gd -- out=<dir> [tables=towers,foundry,...] [seed=5]
## Doors are opened for the "open" pictures and fighters put by the door by hand (a picture
## tool's shortcut, as in storey_shots.gd); everything else is the real play screen.
extends SceneTree

var out := "user://shots"
var main: Main
var p: PlayScreen
var opt := {"seed": "5", "tables": "towers,foundry,market,highrise,stacks"}

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	out = opt.get("out", out)
	DirAccess.make_dir_recursive_absolute(out)
	_run.call_deferred()

func _run() -> void:
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await _frames(30)
	var first := true
	for tname in str(opt.tables).split(","):
		p = main.play({"pack": "turf", "teams": ["gunhands", "swifts"], "budget": 800, "seed": int(opt.seed), "layout": tname,
			"scenario": "scrap", "humans": [true, true], "deploy": "auto"})
		p.speed_i = 2
		for i in 4000:
			if p._my_turn() and not p.playing:
				break
			await process_frame
		await _frames(20)
		var s := p.session as LocalSession
		var doors: Array = s.space.door_list().filter(func(d): return not bool(d.opening))
		if doors.is_empty():
			print("no doors on ", tname)
			continue
		var d: Dictionary = doors[0]
		for x in doors:
			if float(x.z) < 0.5:
				d = x
				break
		var outward := _outward(d)
		var yaw := atan2(outward.x, outward.y)
		p.cam.snap(TableView.world(d.at, float(d.z) + 1.5), 11.0, yaw)
		await _frames(30)
		await _shot("%s_door_shut" % tname)
		_doors_all(s, true)
		await _frames(30)
		await _shot("%s_door_open" % tname)
		p.cam.snap(TableView.world(s.space.table_size() * 0.5), 34.0, yaw)
		await _frames(30)
		await _shot("%s_open_table" % tname)
		_doors_all(s, false)
		if tname == "highrise":
			# The cut-away down to the ground floor: the doors go with their walls.
			p.cam.snap(TableView.world(d.at, 1.0), 16.0, yaw)
			p.level_i = p.level_options.size() - 1
			p._show_levels()
			await _frames(30)
			await _shot("highrise_cut_ground")
			p.level_i = 0
			p._show_levels()
		if first:
			first = false
			await _move_through(s, d, outward, yaw, tname)
	quit(0)

## A fighter of the side to act just outside the door, ordered to Run in through it: the
## preview (opening costs 2"), the order bar with Shut door, shutting it, and the move.
func _move_through(s: LocalSession, d: Dictionary, outward: Vector2, yaw: float, tname: String) -> void:
	var b := s.battle
	var u: TTUnit = null
	for x in b.units:
		if x.on_table() and x.side == b.active_side and (b.rules as TurfRules).gate(b, x, "run") == "":
			u = x
			break
	if u == null:
		print("nobody to move")
		return
	var at := s.space.free_spot((d.at as Vector2) + outward * 1.6, float(d.z))
	s.space.place(u, Vector2(at.x, at.y), at.z)
	p._step_state(s.state())
	p.cam.snap(TableView.world(d.at, float(d.z) + 1.0), 12.0, yaw + 0.5)
	await _frames(10)
	p.select_unit(u.id)
	await _frames(10)
	var inside := (d.at as Vector2) - outward * 1.4
	p.pick_order("run")
	p.fake_mouse = p.cam.camera.unproject_position(TableView.world(inside, float(d.z)))
	await _frames(30)
	await _shot("%s_move_preview" % tname)
	p.fake_mouse = null
	p.click_ground(inside, float(d.z))
	await _frames(20)
	await _shot("%s_order_bar" % tname)
	p.toggle_shut(str(d.id))
	await _frames(20)
	await _shot("%s_order_shut" % tname)
	p.toggle_shut(str(d.id))
	await _frames(5)
	# Played at its own pace.
	var speed := p.speed_i
	p.speed_i = 0
	p._confirm()
	for i in 600:
		if not p.playing:
			break
		await process_frame
	p.speed_i = speed
	# The door it opened, from outside (held there: a hot seat swings the camera round).
	var look := TableView.world(d.at, float(d.z) + 1.0)
	for i in 30:
		p.cam._goal_yaw = INF
		p.cam.snap(look, 10.0, yaw)
		await process_frame
	await _shot("%s_door_after" % tname)

func _doors_all(s: LocalSession, open: bool) -> void:
	var b := s.battle
	for d in s.space.door_list():
		if bool(d.opening):
			continue
		b.state.doors[str(d.id)] = open
		s.space.set_door(str(d.id), open)
	p._step_state(s.state())

## Out of the building, across the doorway.
func _outward(d: Dictionary) -> Vector2:
	var along: Vector2 = (d.b as Vector2) - (d.a as Vector2)
	var n := Vector2(-along.y, along.x).normalized()
	var wall: Dictionary = {}
	for pc in (p.session as LocalSession).space.terrain.pieces:
		if str(pc.id) == str(d.wall):
			wall = pc
	var c: Vector2 = wall.get("at", d.at)
	return n if n.dot((d.at as Vector2) - c) > 0.0 else -n

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := out.path_join(name + ".png")
	img.save_png(path)
	print("saved ", path, " ", img.get_size())
