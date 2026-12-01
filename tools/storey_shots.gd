## Pictures of a tall table (under Xvfb, like tools/looks_shots.gd): fighters on every storey
## of one building, from the default camera and close in; the table cut away at each level
## the level control offers; a move preview from the ground up through several floors.
##   ... -s res://tools/storey_shots.gd -- out=<dir> [table=highrise] [piece=tower] [seed=5]
## Fighters are put on the storeys by hand (a picture tool's shortcut, as in
## looks_shots.gd's states); everything else is the real play screen.
extends SceneTree

var out := "user://shots"
var main: Main
var p: PlayScreen

func _initialize() -> void:
	var opt := {"seed": "5", "table": "highrise", "piece": "tower", "prefix": ""}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	out = opt.get("out", out)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await _frames(10)
	var pre := str(opt.prefix)
	p = main.play({"teams": ["bulwarks", "swifts"], "budget": 800, "seed": int(opt.seed), "layout": str(opt.table),
		"scenario": "scrap", "humans": [true, true], "deploy": "auto"})
	p.speed_i = 2
	for i in 4000:
		if p._my_turn() and not p.playing:
			break
		await process_frame
	await _frames(30)
	await _shot(pre + "start_default")
	var s := p.session as LocalSession
	var b := s.battle
	var t := s.space.terrain
	var pc: Dictionary = {}
	for x in t.pieces:
		if str(x.id) == str(opt.piece):
			pc = x
	if pc.is_empty():
		print("no piece called ", opt.piece)
		quit(1)
		return
	# One fighter of the side to act on each level of the piece, the next one just outside.
	var side := b.active_side
	var mine: Array = []
	for u in b.units:
		if u.on_table() and u.side == side:
			mine.append(u)
	var levels: Array = [0.0] + pc.floors + ([pc.height] if pc.traits.has("elevated") else [])
	var c: Vector2 = pc.at
	var placed: Array = []
	for k in mini(levels.size(), mine.size()):
		var off := Vector2(-1.2 + 0.8 * k, 1.2 - 0.5 * (k % 2))
		var at := s.space.free_spot(c + off, float(levels[k]))
		s.space.place(mine[k], Vector2(at.x, at.y), at.z)
		placed.append(mine[k])
	var walker: TTUnit = null
	if mine.size() > levels.size():
		walker = mine[levels.size()]
		var gp := s.space.free_spot(c + Vector2(0, (pc.size as Vector2).y * 0.5 + 2.5), 0.0)
		s.space.place(walker, Vector2(gp.x, gp.y), 0.0)
	p._step_state(s.state())
	p._range_key = ""
	await _frames(20)
	await _shot(pre + "storeys_default")
	var mid := TableView.world(c, float(pc.height) * 0.5)
	var home_yaw := p.cam.yaw
	p.cam.snap(mid, 14.0, home_yaw)
	await _frames(30)
	await _shot(pre + "storeys_close")
	# A fighter picked on a middle storey: what hides it is cut away.
	if placed.size() > 2:
		p.select_unit(placed[2].id)
		await _frames(20)
		await _shot(pre + "picked_storey")
		p.select_unit(0)
	# The level control, from all the way down to the ground, by the Lower button.
	p.level_i = 0
	p._show_levels()
	for i in p.level_options.size():
		await _frames(15)
		await _shot(pre + "levels_%d" % i)
		p._step_level(-1)
	p.level_i = 0
	p._show_levels()
	# A move from the ground outside up through the floors: hover the highest level within
	# the longer move, then the roof (red past the move).
	if walker != null:
		p.select_unit(walker.id)
		p.cam.snap(mid, 16.0, p.cam.yaw)
		await _frames(20)
		await _shot(pre + "walker_range")
		var top := TableView.world(c + Vector2(0.6, 0.6), float(levels[-1]))
		p.fake_mouse = p.cam.camera.unproject_position(top)
		await _frames(30)
		await _shot(pre + "move_to_roof")
		p.fake_mouse = null
	quit(0)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := out.path_join(name + ".png")
	img.save_png(path)
	print("saved ", path, " ", img.get_size())
