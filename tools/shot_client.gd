## Pictures of the client playing the default ruleset (Turf), for judging how it looks.
## Under Xvfb (any size; touch=1 for touch mode):
##   xvfb-run -n <display> -s "-screen 0 1920x1080x24" tools/client_godot.sh --resolution 1920x1080 \
##       -s res://tools/shot_client.gd -- out=<dir> [seed=3] [map=towers] [touch=1]
## Add --rendering-method gl_compatibility --rendering-driver opengl3 for the web renderer.
## Writes: menu, setup, builder, deployment, activation (a fighter picked, its two actions
## in the order bar), move_climb (a move that climbs, with its cost), shot (a target with
## the chance at each step), second_action (what is left after one), question (Hit the dirt
## or Snap shot, asked of the other player), fight (a Fight playing back), states (fighters
## Pinned, Down and Battered close in), call (a leader calling friends), three_gangs, result,
## campaign_start, campaign_challenges, campaign_market.
extends SceneTree

var out := "user://shots"
var main: Main
var p: PlayScreen
var opt := {"seed": "3", "map": "towers"}
var taken := {}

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
	await _frames(40)
	await _shot("menu")
	main.show_setup()
	await _frames(20)
	await _shot("setup")
	var ss := main.screen as SetupScreen
	ss._open_builder(0)
	await _frames(5)
	for ch in ss.get_children():
		if ch.has_method("_random"):
			ch.call("_random")
			ch.set("picked", str((ch.get("roster").fighters as Array)[1].uid))
			ch.call("_refresh")
	await _frames(10)
	await _shot("builder")
	# A hot-seat battle: both sides played here, so the other player is asked questions.
	var cfg := {"pack": "turf", "teams": ["gunhands", "bruisers"], "budget": 800, "seed": int(opt.seed), "layout": str(opt.map),
		"scenario": "scrap", "humans": [true, true]}
	p = main.play(cfg)
	p.speed_i = 2
	await _deploy()
	await _until_my_turn(3000)
	await _frames(40)
	await _activation()
	await _play_on()
	await _states()
	await _three_gangs()
	await _campaign()
	quit(0)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _shot(name: String) -> void:
	if taken.has(name):
		return
	taken[name] = true
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := out.path_join(name + ".png")
	img.save_png(path)
	print("saved ", path, " ", img.get_size())

## Our gangs place their fighters through the screen; once a few are down, the picture with
## the mouse on the next spot.
func _deploy() -> void:
	var placed := 0
	for i in 20000:
		await process_frame
		if p.ended or str(p.st.get("phase", "")) == "battle":
			return
		if not p._my_turn() or not p._deploying():
			continue
		var c := p.session.suggest()
		if placed == 5 and str(c.get("type", "")) == "deploy":
			p._pick_deploy(int(c.unit))
			var at := TableView.world(Vector2(float(c.at[0]), float(c.at[1])), maxf(0.0, float(c.at[2])))
			p.cam.snap(at, 22.0, p.cam.yaw)
			await _frames(3)
			p.fake_mouse = p.cam.camera.unproject_position(at)
			await _frames(30)
			await _shot("deployment")
			p.fake_mouse = null
		OrderBot.order_one(p)
		placed += 1

func _until_my_turn(limit: int) -> void:
	for i in limit:
		if p.ended or p._my_turn():
			return
		if not p.asked.is_empty() and not p.playing:
			if not taken.has("question"):
				await _frames(25)
				await _shot("question")
			p.answer_any(true)
		await process_frame

## A fighter picked: the order bar with its two actions, the move shading; then a move
## that climbs, hovered; then a shot with its chances.
func _activation() -> void:
	var ids := p._ready_ids()
	if ids.is_empty():
		return
	var id: int = ids[0]
	for k in ids:
		var o := p.session.orders(int(k))
		for x in o.orders:
			if x.id == "shoot" and bool(x.ok):
				id = int(k)
	p.select_unit(id)
	p.cam.look_at_point(p.views[id].global_position)
	await _frames(30)
	await _shot("activation")
	# A raised spot within the longer move.
	var far := ""
	var reach := 0.0
	for o in p.ords.orders:
		if bool(o.ok) and o.has("dest") and float(o.dest.reach) > reach:
			reach = float(o.dest.reach)
			far = str(o.id)
	if far != "":
		var mr := p.session.move_range(id, far)
		var best: Array = []
		for s in mr.get("spots", []):
			if float(s[2]) >= 2.5 and float(s[3]) <= reach and (best.is_empty() or float(s[2]) > float(best[2])):
				best = s
		if not best.is_empty():
			var at := TableView.world(Vector2(float(best[0]), float(best[1])), float(best[2]))
			p.cam.look_at_point((p.views[id].global_position + at) * 0.5)
			await _frames(3)
			p.fake_mouse = p.cam.camera.unproject_position(at)
			await _frames(30)
			await _shot("move_climb")
			p.fake_mouse = null
	# A shot: the shoot order, a target hovered.
	var shoot := p._find_order("shoot")
	if not shoot.is_empty() and bool(shoot.ok):
		p.pick_order("shoot")
		for c in p.cands:
			if bool(c.ok):
				var v: UnitView = p.views[int(c.unit)]
				p.cam.look_at_point((p.views[id].global_position + v.global_position) * 0.5)
				await _frames(3)
				p.click_enemy(int(c.unit))
				p.fake_mouse = p.cam.camera.unproject_position(v.global_position + Vector3.UP * 0.4 * TableView.INCH)
				await _frames(30)
				await _shot("shot")
				p.fake_mouse = null
				p._confirm()
				break
	await _until_my_turn(3000)
	if p._my_turn() and p.sel != 0:
		await _frames(20)
		await _shot("second_action")

## Plays on (both sides through the screen) until a Fight plays back, a leader Calls, and
## the end.
func _play_on() -> void:
	for turn in 4000:
		if p.ended:
			break
		await _until_my_turn(4000)
		if p.ended:
			break
		var c := p.session.suggest()
		if not taken.has("shot") and str(c.get("action", "")) in ["shoot", "aim"] and c.has("target"):
			p.select_unit(int(c.unit))
			p.pick_order(str(c.action))
			if c.has("weapon"):
				p.pick_weapon(str(c.weapon))
			var tv: UnitView = p.views.get(int(c.target))
			if tv != null:
				p.click_enemy(int(c.target))
				p.cam.look_at_point((p.views[int(c.unit)].global_position + tv.global_position) * 0.5, 14.0)
				await _frames(4)
				p.fake_mouse = p.cam.camera.unproject_position(tv.global_position + Vector3.UP * 0.4 * TableView.INCH)
				await _frames(30)
				await _shot("shot")
				p.fake_mouse = null
			p._confirm()
			continue
		if not taken.has("call") and str(c.get("action", "")) == "call":
			p.select_unit(int(c.unit))
			p.pick_order("call")
			for f in c.get("picks", []):
				p.click_enemy(int(f))
			p.cam.look_at_point(p.views[int(c.unit)].global_position)
			await _frames(25)
			await _shot("call")
			p._confirm()
			continue
		if not taken.has("fight") and str(c.get("action", "")) in ["charge", "fight"]:
			p.instant = false
			p.speed_i = 0
			OrderBot.carry_out(p, c)
			if p.views.has(int(c.unit)):
				p.cam.look_at_point(p.views[int(c.unit)].global_position)
			for i in 900:
				await process_frame
				# The charged fighter's side is asked about a snap shot first: hold fire.
				if not p.asked.is_empty() and not p.playing:
					p.answer_any(false)
				if _clash_on_screen():
					break
			await _frames(12)
			await _shot("fight")
			p.speed_i = 2
			continue
		p.instant = taken.has("fight") and taken.has("call")
		OrderBot.order_one(p)
		await process_frame
	p.instant = false
	await _frames(60)
	await _shot("result")

func _clash_on_screen() -> bool:
	for c in p.overlay.get_children():
		if c is MeshInstance3D and not c.has_meta("mark") and c.scale.x > 1.05:
			return true
	return false

## Fighters Pinned, Down and Battered, close in: the states set on a battle here and
## shown as the screen shows any state.
func _states() -> void:
	var cfg := {"pack": "turf", "teams": ["shades", "mob"], "budget": 800, "seed": 5, "layout": "scrapyard", "scenario": "scrap", "humans": [false, false], "deploy": "auto"}
	p = main.play(cfg)
	p.instant = true
	await _frames(10)
	var ls := p.session as LocalSession
	var shown: Array = []
	for u in ls.battle.units:
		if u.side == 0 and u.on_table() and shown.size() < 4:
			shown.append(u)
	if shown.size() >= 4:
		var anchor: Vector2 = shown[0].pos
		var ring := [Vector2(0, 0), Vector2(1.8, 0), Vector2(0, 1.8), Vector2(1.8, 1.8)]
		for k in 4:
			ls.space.place(shown[k], anchor + ring[k], 0.0)
		shown[0].pinned = true
		shown[1].state = "down"
		shown[1].health = 0
		shown[2].battered = true
		shown[2].health = 0
		shown[3].rattled = true
		shown[3].burning = true
		p._step_state(ls.state())
		p.cam.snap(TableView.world(anchor + Vector2(0.9, 0.9)), 9.0, p.cam.yaw)
		p.hover_unit = shown[0].id
		p._update_hud()
		await _frames(30)
		await _shot("states")
	p.instant = false

func _three_gangs() -> void:
	var cfg := {"pack": "turf", "teams": ["swifts", "mob", "bulwarks"], "budget": 800, "seed": 12, "layout": "market", "scenario": "grab", "humans": [true, false, false]}
	p = main.play(cfg)
	p.instant = true
	for i in 20000:
		await process_frame
		if p.ended or int(p.st.get("round", 0)) >= 2:
			break
		if not p.asked.is_empty() and not p.playing:
			p.answer_any(true)
		elif p._my_turn():
			OrderBot.order_one(p)
	p.instant = false
	await _until_my_turn(3000)
	p.cam.snap(p.table.center(), 34.0, p.cam.yaw)
	await _frames(40)
	await _shot("three_gangs")

func _campaign() -> void:
	var cs: Control = main.show_campaign("turf")
	await _frames(10)
	await _shot("campaign_start")
	cs.call("start_new", ["bruisers", "mob", "shades", "swifts"], [true, false, false, false], 9, 4)
	await _frames(5)
	(cs.find_child("Step", true, false) as Button).pressed.emit()
	await _frames(10)
	await _shot("campaign_challenges")
	# Through the first cycle (the computer plays its own battles; ours played out here).
	var c: Dictionary = cs.get("c")
	for k in 12:
		c = cs.get("c")
		if str(c.phase) == "challenges" and int(c.cycle) >= 1:
			break
		if str(c.phase) == "battles":
			var b := TurfCampaign.begin_battle(c)
			TurfMatch.play(b)
			TurfCampaign.finish_battle(c, b, 0)
			cs.call("_show")
			continue
		var bt: Button = cs.find_child("Step", true, false)
		if bt == null:
			break
		bt.pressed.emit()
		await _frames(3)
	cs.call("_show")
	await _frames(10)
	await _shot("campaign_market")
