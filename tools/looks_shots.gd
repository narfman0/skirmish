## Pictures for judging the look of the table (tools/looks_shots.sh runs it after
## shot_client.gd), under Xvfb, with the default ruleset (Turf):
##   <map>_default   every table from the camera a battle starts with
##   <map>_close     every table close in on a fighter
##   states_close    fighters of one gang side by side: picked, already activated, Pinned,
##                   Down, Battered, Rattled and burning (set by hand on the battle: a
##                   picture tool's shortcut; a battle gets there by its dice)
##   states_default  the same from the default height
## `look=owner` or `look=open` picks the look (see docs/looks.md).
##   ... -s res://tools/looks_shots.gd -- out=<dir> [maps=towers,docks] [look=open]
extends SceneTree

var out := "user://shots"
var main: Main
var p: PlayScreen

func _initialize() -> void:
	var opt := {"seed": "5", "maps": ""}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	out = opt.get("out", out)
	DirAccess.make_dir_recursive_absolute(out)
	main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await _frames(10)
	var maps: Array = TableMap.available(TTPacks.default_pack().id()) if str(opt.maps) == "" else Array(str(opt.maps).split(","))
	for m in maps:
		await _start(m, int(opt.seed))
		await _frames(40)
		await _shot(m + "_default")
		var ids := p._ready_ids()
		if not ids.is_empty():
			var v: UnitView = p.views[ids[0]]
			p.cam.snap(v.global_position + Vector3(0, 0.6, 0), 8.0, p.cam.yaw + 0.5)
			await _frames(30)
			await _shot(m + "_close")
	await _states(int(opt.seed))
	quit(0)

func _start(m: String, seed_value: int) -> void:
	if p != null:
		main.show_menu()
		await _frames(5)
	p = main.play({"teams": ["bulwarks", "swifts"], "budget": 800, "seed": seed_value, "layout": m, "scenario": "scrap", "humans": [true, true], "deploy": "auto"})
	p.speed_i = 2
	for i in 4000:
		if p._my_turn() and not p.playing:
			break
		await process_frame

## Seven fighters of one gang in a row in the open, each in another state, two enemies
## facing them.
func _states(seed_value: int) -> void:
	await _start("scrapyard", seed_value)
	var s := p.session as LocalSession
	var b := s.battle
	var side := b.active_side
	var mine: Array = []
	var theirs: Array = []
	for u in b.units:
		if u.on_table():
			(mine if u.side == side else theirs).append(u)
	var row := Vector2(8, 18)
	for k in mini(7, mine.size()):
		var at := s.space.free_spot(row + Vector2(2.6 * k, 0.0), 0.0)
		s.space.place(mine[k], Vector2(at.x, at.y), at.z)
	for k in mini(2, theirs.size()):
		var at := s.space.free_spot(row + Vector2(4.0 + 6.0 * k, -5.0), 0.0)
		s.space.place(theirs[k], Vector2(at.x, at.y), at.z)
	var set_state := [
		func(_f): pass,
		func(f): f.activated = true,
		func(f): f.pinned = true,
		func(f): f.state = "down"; f.health = 0,
		func(f): f.battered = true; f.health = 0,
		func(f): f.rattled = true,
		func(f): f.burning = true,
	]
	for k in mini(7, mine.size()):
		set_state[k].call(mine[k])
	p._step_state(s.state())
	p.select_unit(mine[0].id)
	var mid := TableView.world(row + Vector2(7.8, -1.0))
	p.cam.snap(mid, 11.0, PI if side == 0 else 0.0)
	await _frames(40)
	await _shot("states_close")
	p.cam.snap(mid, b.space.table_size().x * 0.5, PI if side == 0 else 0.0)
	await _frames(40)
	await _shot("states_default")

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := out.path_join(name + ".png")
	img.save_png(path)
	print("saved ", path, " ", img.get_size())
