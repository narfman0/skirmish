## One player of an online match in a real window, played through the screens' own code:
## the menu's online screen, hosting from the setup screen or joining by the code, then
## the play screen ordered by OrderBot (which clicks the same buttons and table spots a
## person does). tools/reach_net_play.sh starts a server and two of these.
##   godot -s res://tools/reach_net_client.gd -- role=host|join server=127.0.0.1:47040
##       dir=<shared dir> [map=gantry_works] [speed=2] [shots=<dir>]
## The host writes <dir>/code; the joiner waits for it. Each writes <dir>/<role>.json:
## the events it was shown, its final state, refused commands, orders given. Prints
## CLIENT PASS or CLIENT FAIL.
extends SceneTree

var opt := {"role": "host", "server": "127.0.0.1:47040", "dir": "", "map": "towers", "speed": "2", "shots": ""}
var events: Array = []
var fails: Array = []

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	_run.call_deferred()

func _shot(name: String) -> void:
	if str(opt.shots) == "":
		return
	await process_frame
	await process_frame
	DirAccess.make_dir_recursive_absolute(opt.shots)
	root.get_viewport().get_texture().get_image().save_png(str(opt.shots).path_join("%s_%s.png" % [opt.role, name]))

func _run() -> void:
	var main: Main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var menu := main.screen as MenuScreen
	(menu.find_child("Btn_online", true, false) as Button).pressed.emit()
	await process_frame
	var on := main.screen as OnlineScreen
	on.address_edit.text = str(opt.server)
	on.name_edit.text = "Host" if opt.role == "host" else "Guest"
	var code_path := str(opt.dir).path_join("code")
	if opt.role == "host":
		(on.find_child("Btn_host", true, false) as Button).pressed.emit()
		await process_frame
		var ss: SetupScreen = on._setup
		for i in ss._layouts.size():
			if str(ss._layouts[i].id) == str(opt.map):
				ss.map_pick.select(i + 1)
		ss._refresh()
		await process_frame
		await _shot("setup")
		ss.start_btn.pressed.emit()
		var t0 := Time.get_ticks_msec()
		while (on.session == null or on.session.code == "") and Time.get_ticks_msec() - t0 < 20000:
			await process_frame
		if on.session == null or on.session.code == "":
			_fail("no code from the server: %s" % on.status.text)
			return
		await _shot("lobby")
		var f := FileAccess.open(code_path, FileAccess.WRITE)
		f.store_string(on.session.code)
		f.close()
	else:
		var t0 := Time.get_ticks_msec()
		while not FileAccess.file_exists(code_path) and Time.get_ticks_msec() - t0 < 60000:
			await process_frame
		on._list()
		var t1 := Time.get_ticks_msec()
		while on.games_box.get_child_count() == 0 and Time.get_ticks_msec() - t1 < 5000:
			await process_frame
		await process_frame
		await _shot("games")
		on.code_edit.text = FileAccess.get_file_as_string(code_path).strip_edges()
		(on.find_child("Btn_join", true, false) as Button).pressed.emit()
	var t2 := Time.get_ticks_msec()
	while not (main.screen is PlayScreen) and Time.get_ticks_msec() - t2 < 30000:
		await process_frame
	var p := main.screen as PlayScreen
	if p == null:
		_fail("never reached the table")
		return
	p.speed_i = clampi(int(opt.speed), 0, 2)
	var orders := 0
	var answers := 0
	var shot_at := {"deploy": false, "battle": false, "round3": false}
	var t3 := Time.get_ticks_msec()
	while not p.ended and Time.get_ticks_msec() - t3 < 900000:
		await process_frame
		if (p.session as RemoteSession).phase == "gone":
			fails.append("the connection to the server was lost for good")
			break
		if not shot_at.deploy and p._my_turn() and p._deploying():
			shot_at.deploy = true
			await _shot("deploy")
		if not shot_at.battle and int(p.st.get("round", 0)) == 1 and p._my_turn() and not p._deploying():
			shot_at.battle = true
			await _shot("round1")
		if not shot_at.round3 and int(p.st.get("round", 0)) == 3 and not p._my_turn():
			shot_at.round3 = true
			await _shot("round3_waiting")
		if not p.asked.is_empty() and not p.playing:
			await _shot("question_%d" % answers)
			p.answer_any(answers % 2 == 0, answers % 2)
			answers += 1
			continue
		if p._my_turn():
			OrderBot.order_one(p, fails)
			orders += 1
	await _shot("result")
	if not p.ended:
		_fail("the battle did not end in time (round %d)" % int(p.st.get("round", 0)))
	events = (p.session as RemoteSession).shown_events
	var out := {"role": opt.role, "side": (p.session as RemoteSession).side, "events": events, "state": p.st,
		"errors": p.errors, "orders": orders, "answers": answers, "seed": p.session.info.get("seed", -1),
		"code": (p.session as RemoteSession).code}
	var f2 := FileAccess.open(str(opt.dir).path_join("%s.json" % opt.role), FileAccess.WRITE)
	f2.store_string(JSON.stringify(out))
	f2.close()
	if not p.errors.is_empty():
		fails.append("commands refused: %s" % str(p.errors))
	print("%s: side %d, %d orders, %d answers, %d events shown, seed %s" % [opt.role, out.side, orders, answers, events.size(), str(out.seed)])
	p.session.close()
	print("CLIENT PASS" if fails.is_empty() else "CLIENT FAIL %s" % str(fails))
	quit(0 if fails.is_empty() else 1)

func _fail(why: String) -> void:
	print("CLIENT FAIL ", why)
	quit(1)
