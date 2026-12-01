## Whole matches through the real client, headless: the main scene, the play screen, the
## session door and the 3D table's space, with playback set to instant. Every ruleset pack
## in the tree is played; the default one (Turf) first and most.
##   tools/client_godot.sh --headless -s res://tools/client_smoke.gd [-- games=2 only=online|turf|<pack>]
## 1. The computer against itself on every table of each pack, several seeds.
## 2. A person's side against the computer, hot-seat, and (when the pack allows) three and
##    four sides with people on them, ordered through the play screen's own order code
##    (select, pick an order, a weapon, a target, the table, Go), which submits the same
##    commands the mouse and keys do; questions to the side not acting are answered on
##    the screen.
## 3. Online: a server in this process and two clients, each the real main scene through
##    the online screen (one hosts from the setup screen, the other joins by the code), both
##    playing through the play screen's own order code over WebSockets; the screens end
##    showing what the server's battle says.
## 4. Screen picks against the table space: every picked spot is a surface the rules know.
## Fails on any script error, refused action, rejected command, or battle that doesn't end.
## Prints ALL PASS on success.
extends SceneTree

class ErrorCounter extends Logger:
	var errors: Array[String] = []

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		errors.append("%s:%d %s %s %s" % [file, line, function, code, rationale])

	func _log_message(_message: String, _error: bool) -> void:
		pass

var counter := ErrorCounter.new()
var failures: Array[String] = []
var games := 0

func _initialize() -> void:
	OS.add_logger(counter)
	# Prove the counter sees errors before trusting it to see none.
	push_error("client_smoke: counter self-check")
	if counter.errors.size() != 1:
		print("FAIL the error counter does not see engine errors")
		quit(1)
		return
	counter.errors.clear()
	print("(the error above is the smoke's own self-check)")
	var opt := {"games": "2", "only": ""}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var only := str(opt.only)
	print("packs: %s" % str(TTPacks.ids()))
	for p in TTPacks.all():
		var pack := p as TTPack
		if only != "" and only != "online" and only != pack.id():
			continue
		if only == "picks":
			continue
		var o := pack.setup_options()
		var teams: Array = (o.get("teams", []) as Array).map(func(t): return str(t.id))
		if pack.setup_problem({"pack": pack.id(), "teams": [teams[0] if not teams.is_empty() else "", teams[0] if not teams.is_empty() else ""]}) != "":
			teams = ["sample"]
		if teams.is_empty():
			print("%s: no teams to play, skipped" % pack.id())
			continue
		var budget := int((o.get("budget", {}) as Dictionary).get("default", 400))
		var per := int(opt.games) if pack.is_default() else 1
		if only == "online":
			per = 0
		var n := 0
		for m in pack.layouts():
			for k in per:
				await _match({"pack": pack.id(), "teams": [teams[(n * 3) % teams.size()], teams[(n * 3 + 1 + n % 2) % teams.size()]],
					"budget": budget, "seed": 100 + n, "layout": m, "scenario": "random", "humans": [false, false]})
				n += 1
		if only != "online":
			var lays := pack.layouts()
			await _match({"pack": pack.id(), "teams": [teams[1 % teams.size()], teams[4 % teams.size()]], "budget": budget, "seed": 7,
				"layout": lays[0], "scenario": "random", "humans": [true, false]}, true)
			await _match({"pack": pack.id(), "teams": [teams[2 % teams.size()], teams[5 % teams.size()]], "budget": budget, "seed": 8,
				"layout": lays[-1], "scenario": "random", "humans": [false, true]}, true)
			await _match({"pack": pack.id(), "teams": [teams[0], teams[3 % teams.size()]], "budget": budget, "seed": 9,
				"layout": lays[1 % lays.size()], "scenario": "random", "humans": [true, true]}, true)
			var most := int((o.get("sides", [2, 2]) as Array)[1])
			if most >= 3:
				await _match({"pack": pack.id(), "teams": [teams[0], teams[2 % teams.size()], teams[4 % teams.size()]], "budget": budget, "seed": 10,
					"layout": lays[2 % lays.size()], "scenario": "scrap", "humans": [true, false, true]}, true)
			if most >= 4:
				await _match({"pack": pack.id(), "teams": [teams[1 % teams.size()], teams[3 % teams.size()], teams[5 % teams.size()], teams[0]], "budget": budget,
					"seed": 11, "layout": lays[3 % lays.size()], "scenario": "grab", "humans": [false, true, false, false]}, true)
		if only != "online" and not pack.generator().is_empty():
			# Tables the generator makes, through the same screens: each place, each height,
			# two to four gangs; a person's side on a tall one.
			var gk: Array = []
			for c in pack.generator().choices:
				if str(c.id) == "kind":
					for o2 in c.options:
						gk.append(str(o2.id))
			var heights := ["tall", "low", "flat"]
			for i in gk.size():
				await _match({"pack": pack.id(), "teams": [teams[i % teams.size()], teams[(i + 2) % teams.size()]], "budget": budget, "seed": 200 + i,
					"layout": "gen:%s-%s-normal-36-%d" % [gk[i], heights[i % 3], 31 + i], "scenario": "random", "humans": [false, false]})
			await _match({"pack": pack.id(), "teams": [teams[1 % teams.size()], teams[3 % teams.size()]], "budget": budget, "seed": 210,
				"layout": "gen:streets-tall-dense-36-5", "scenario": "random", "humans": [true, false]}, true)
			await _match({"pack": pack.id(), "teams": [teams[0], teams[2 % teams.size()], teams[4 % teams.size()]], "budget": budget, "seed": 211,
				"layout": "gen:yard-tall-normal-36-6", "scenario": "scrap", "humans": [false, true, false]}, true)
			await _match({"pack": pack.id(), "teams": [teams[0], teams[1 % teams.size()], teams[3 % teams.size()], teams[5 % teams.size()]], "budget": budget,
				"seed": 212, "layout": "gen:works-tall-sparse-48-7", "scenario": "grab", "humans": [false, false, false, false]})
		if pack.is_default() and only != "online":
			await _builder_match(pack)
			await _campaign(pack)
		if pack.is_default() or only == pack.id():
			var lays2 := pack.layouts()
			await _online_match(pack.id(), lays2[0], 47030)
			await _online_match(pack.id(), lays2[1 % lays2.size()], 47031)
			if not pack.generator().is_empty():
				await _online_match(pack.id(), "gen:ruins-tall-normal-36-3", 47032)
	print("orders the rules refused and the bot replaced: %d %s" % [OrderBot.refused.size(), str(OrderBot.refused.slice(0, 5))])
	if only == "" or only == "picks":
		await _pick_check()
	_finish()

func _finish() -> void:
	for e in counter.errors:
		failures.append("engine error: " + e)
	print("%d matches played" % games)
	for f in failures:
		print("FAIL ", f)
	print("ALL PASS" if failures.is_empty() else "FAILED (%d)" % failures.size())
	quit(0 if failures.is_empty() else 1)

func _start(cfg: Dictionary) -> Array:
	var main: Main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var p := main.play(cfg)
	if p == null:
		failures.append("couldn't start %s" % str(cfg))
		return [main, null]
	p.instant = true
	return [main, p]

## One battle on the screen: the computer's sides by itself, people's sides through the
## screen's own order code, questions answered on the screen.
func _match(cfg: Dictionary, people: bool = false) -> void:
	var s: Array = await _start(cfg)
	var main: Main = s[0]
	var p: PlayScreen = s[1]
	if p == null:
		main.queue_free()
		await process_frame
		return
	var frames := 0
	var orders := 0
	var answers := 0
	var kinds := {}
	while not p.ended and frames < 20000:
		frames += 1
		await process_frame
		if not p.asked.is_empty() and not p.playing:
			p.answer_any(answers % 2 == 0)
			answers += 1
			continue
		if not p._my_turn():
			continue
		var kind := OrderBot.order_one(p, failures)
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		orders += 1
	_check(p, cfg, frames)
	if people:
		print("  a person's orders given: %d %s, questions answered: %d" % [orders, str(kinds), answers])
		if orders == 0:
			failures.append("%s: no person's orders were given" % _tag(cfg))
	main.queue_free()
	await process_frame

func _tag(cfg: Dictionary) -> String:
	return "%s %s seed %d %s %s" % [cfg.pack, cfg.layout, int(cfg.seed), str(cfg.teams), str(cfg.get("scenario", ""))]

## What the screen shows at the end must be what the battle says.
func _compare(tag: String, p: PlayScreen, b: TTBattle, truth: Dictionary) -> void:
	for u in b.units:
		var d: Dictionary = {}
		for x in truth.units:
			if int(x.id) == u.id:
				d = x
		if d.is_empty():
			continue
		var v: UnitView = p.views.get(u.id)
		if v == null:
			failures.append("%s: no view for %s" % [tag, u.name])
			continue
		if bool(d.removed) != (not v.visible):
			failures.append("%s: %s removed=%s but shown=%s" % [tag, u.name, d.removed, v.visible])
		var picks := 0
		for c in v._picks.get_children():
			if not c.is_queued_for_deletion():
				picks += 1
		if picks != v.figures.size():
			failures.append("%s: %s has %d pick shapes for %d figures" % [tag, u.name, picks, v.figures.size()])
		elif not bool(d.removed):
			var alive := 0
			for m in d.models:
				if bool(m.get("alive", true)):
					alive += 1
			if v.figures.size() != alive:
				failures.append("%s: %s has %d models standing, %d figures" % [tag, u.name, alive, v.figures.size()])
			if v.table_pos().distance_to(u.pos) > 0.01:
				failures.append("%s: %s shown at %s, stands at %s" % [tag, u.name, v.table_pos(), u.pos])
			if absf(v.position.y / TableView.INCH - u.elev) > 0.01:
				failures.append("%s: %s shown at height %.2f, stands at %.2f" % [tag, u.name, v.position.y / TableView.INCH, u.elev])
			if v.pose != str(d.get("pose", "stand")):
				failures.append("%s: %s shows pose %s, is %s" % [tag, u.name, v.pose, d.get("pose", "")])
	if p.table.objectives.size() != (truth.get("objectives", []) as Array).size():
		failures.append("%s: objectives shown %d of %d" % [tag, p.table.objectives.size(), (truth.get("objectives", []) as Array).size()])

func _check(p: PlayScreen, cfg: Dictionary, frames: int) -> void:
	var ls := p.session as LocalSession
	var tag := _tag(cfg)
	games += 1
	if not ls.battle.over:
		failures.append("%s: battle didn't end (round %d after %d frames)" % [tag, ls.battle.round_no, frames])
	if not p.ended:
		failures.append("%s: the screen never showed the result" % tag)
	if ls.refused > 0:
		failures.append("%s: %d computer steps refused" % [tag, ls.refused])
	if not p.errors.is_empty():
		failures.append("%s: commands rejected: %s" % [tag, p.errors])
	_compare(tag, p, ls.battle, ls.state())
	var lines := p.hud.log_text.get_paragraph_count()
	if lines < ls.battle.events.size() / 4:
		failures.append("%s: only %d log lines for %d events" % [tag, lines, ls.battle.events.size()])
	print("%s: %s after %d frames, round %d, %s, %d events, log lines %d" % [tag,
		"over" if ls.battle.over else "NOT OVER", frames, ls.battle.round_no, str(ls.state().get("score_text", "")), ls.battle.events.size(), lines])

## A gang built in the pack's own builder from the setup screen (a random legal one, then
## a fighter more if the budget allows), saved and loaded, then played.
func _builder_match(pack: TTPack) -> void:
	var main: Main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.show_setup()
	await process_frame
	var ss: SetupScreen = main.screen
	ss._open_builder(0)
	await process_frame
	var gs: Control = null
	for ch in ss.get_children():
		if ch.has_signal("done"):
			gs = ch
	if gs == null:
		failures.append("%s: setup opened no builder" % pack.id())
		main.queue_free()
		return
	gs.call("_random")
	await process_frame
	var use: Button = gs.find_child("UseGang", true, false)
	if use == null or use.disabled:
		failures.append("%s: the builder's random gang is not usable: %s" % [pack.id(), (gs.get("_status") as RichTextLabel).text])
		main.queue_free()
		return
	gs.call("_save")
	var files: Array = gs.call("saved")
	if files.is_empty():
		failures.append("%s: the builder saved nothing" % pack.id())
	else:
		gs.call("_load", files[0])
	await process_frame
	var roster: Dictionary = gs.get("roster")
	use.pressed.emit()
	await process_frame
	var cfg := ss.config()
	if not (cfg.get("rosters", []) as Array).size() > 0 or cfg.rosters[0] == null:
		failures.append("%s: the built gang did not reach the setup" % pack.id())
	elif str(cfg.rosters[0].get("name", "")) != str(roster.get("name", "")):
		failures.append("%s: the setup has another gang than the one built" % pack.id())
	var why := pack.setup_problem(cfg)
	if why != "":
		failures.append("%s: the built gang is refused: %s" % [pack.id(), why])
	print("builder: %s, %d fighters, saved and loaded, %s" % [str(roster.get("name", "")), (roster.get("fighters", []) as Array).size(), "accepted" if why == "" else why])
	main.queue_free()
	await process_frame
	var c2 := cfg.duplicate(true)
	c2["humans"] = [false, false]
	c2["layout"] = pack.layouts()[0]
	await _match(c2)

## A campaign through the pack's campaign screen: start it, then a whole cycle by its own
## buttons, the person's battle played on the table through the screens.
func _campaign(pack: TTPack) -> void:
	var main: Main = load("res://game/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var cs: Control = main.show_campaign(pack.id())
	if cs == null:
		failures.append("%s: no campaign screen" % pack.id())
		main.queue_free()
		return
	await process_frame
	cs.call("start_new", ["bruisers", "mob", "shades"], [true, false, false], 31, 2)
	var steps := 0
	var battles := 0
	var guard := 0
	while guard < 60000:
		guard += 1
		await process_frame
		var c: Dictionary = cs.get("c")
		if bool(c.get("over", false)):
			break
		if main.screen is PlayScreen:
			var p: PlayScreen = main.screen
			p.instant = true
			if p.ended:
				battles += 1
				p._on_result("menu")
				continue
			if not p.asked.is_empty() and not p.playing:
				p.answer_any(true)
			elif p._my_turn():
				OrderBot.order_one(p, failures)
			continue
		if main.screen != cs:
			continue
		var b: Button = cs.find_child("Step", true, false)
		if b == null or b.is_queued_for_deletion():
			continue
		b.pressed.emit()
		steps += 1
	var c: Dictionary = cs.get("c")
	if not bool(c.get("over", false)):
		failures.append("%s campaign: not over after %d steps (cycle %d, %s)" % [pack.id(), steps, int(c.get("cycle", 0)), str(c.get("phase", ""))])
	if battles == 0:
		failures.append("%s campaign: no battle was played on the table" % pack.id())
	var again: Dictionary = cs.call("saved")
	if JSON.stringify(TTPlain.plain(again, false)) != JSON.stringify(TTPlain.plain(c, false)):
		failures.append("%s campaign: the save differs from the campaign on screen" % pack.id())
	print("campaign: %d steps, %d battles on the table, over: %s, winner %d" % [steps, battles, str(c.get("over", false)), int(c.get("winner", -1))])
	main.queue_free()
	await process_frame

## Two people online: host and join through the online screen, play through the screens.
func _online_match(pack_id: String, map: String, port: int) -> void:
	var srv := NetServer.new()
	srv.quiet = true
	var why := srv.listen(port, "127.0.0.1")
	if why != "":
		failures.append("online: " + why)
		return
	var mains: Array = []
	var screens: Array = []
	for i in 2:
		var m: Main = load("res://game/main.tscn").instantiate()
		root.add_child(m)
		mains.append(m)
	await process_frame
	# The host: Play online, Host a game..., the setup screen's own start button.
	var oa: OnlineScreen = mains[0].show_online()
	await process_frame
	oa.address_edit.text = "127.0.0.1:%d" % port
	oa._host_setup()
	await process_frame
	var ss: SetupScreen = oa._setup
	if ss.pack.id() != pack_id and ss.pack_pick != null:
		ss.pack_pick.select(TTPacks.all().find(TTPacks.get_pack(pack_id)))
		ss.pack_pick.item_selected.emit(ss.pack_pick.selected)
	for i in ss._layouts.size():
		if str(ss._layouts[i].id) == map:
			ss.map_pick.select(i + 1)
	if map.begins_with("gen:"):
		# The generator's entry, the code typed in.
		ss.map_pick.select(ss.map_pick.item_count - 1)
		ss.map_pick.item_selected.emit(ss.map_pick.selected)
		ss._use_code(map.trim_prefix("gen:"))
	ss._refresh()
	ss.start_btn.pressed.emit()
	var code := ""
	for f in 300:
		srv.poll()
		await process_frame
		if oa.session != null and oa.session.code != "":
			code = oa.session.code
			break
	if code == "":
		failures.append("online: the host got no code (%s)" % (oa.status.text if is_instance_valid(oa) else "?"))
		srv.stop()
		for m in mains:
			m.queue_free()
		return
	# The other player: Play online, the code, Join.
	var ob: OnlineScreen = mains[1].show_online()
	await process_frame
	ob.address_edit.text = "127.0.0.1:%d" % port
	ob.code_edit.text = code.to_lower()
	(ob.find_child("Btn_join", true, false) as Button).pressed.emit()
	for f in 600:
		srv.poll()
		await process_frame
		if mains[0].screen is PlayScreen and mains[1].screen is PlayScreen:
			break
	for m in mains:
		if not (m.screen is PlayScreen):
			failures.append("online: a client never reached the table")
	if not (mains[0].screen is PlayScreen and mains[1].screen is PlayScreen):
		srv.stop()
		for m in mains:
			m.queue_free()
		return
	for m in mains:
		var p: PlayScreen = m.screen
		p.instant = true
		screens.append(p)
	var frames := 0
	var orders := [0, 0]
	var answers := 0
	while frames < 40000:
		frames += 1
		srv.poll()
		await process_frame
		if screens[0].ended and screens[1].ended:
			break
		for i in 2:
			var p: PlayScreen = screens[i]
			if p.ended:
				continue
			if not p.asked.is_empty() and not p.playing:
				p.answer_any(answers % 2 == 0)
				answers += 1
				continue
			if p._my_turn():
				OrderBot.order_one(p, failures)
				orders[i] += 1
	var r: NetRoom = srv.rooms.get(code)
	var tag := "online %s %s %s" % [pack_id, map, code]
	games += 1
	if r == null:
		failures.append("%s: the game is gone from the server" % tag)
	else:
		var b: TTBattle = (r.adapter as PackAdapter).session.battle
		if not b.over:
			failures.append("%s: the battle did not end (round %d, %d frames)" % [tag, b.round_no, frames])
		var truth: Dictionary = r.adapter.state()
		for i in 2:
			var p: PlayScreen = screens[i]
			if not p.ended:
				failures.append("%s: screen %d never showed the result" % [tag, i])
			if not p.errors.is_empty():
				failures.append("%s: screen %d had commands refused: %s" % [tag, i, p.errors])
			if orders[i] == 0:
				failures.append("%s: screen %d gave no orders" % [tag, i])
			_compare("%s screen %d" % [tag, i], p, b, truth)
			if str(p.st.get("score_text", "")) != str(truth.get("score_text", "")):
				failures.append("%s: screen %d's score differs from the server's" % [tag, i])
		var rec := r.adapter.record()
		var again: TTBattle = (r.adapter as PackAdapter).pack.replay(rec.setup, rec.commands, {"table": rec.get("layout", ""), "layout": rec.get("layout", ""), "books": rec.get("books", [])})
		if again == null or JSON.stringify(TTPlain.plain(again.events, false)) != JSON.stringify(TTPlain.plain(b.events, false)):
			failures.append("%s: the server's record does not replay its battle" % tag)
		print("%s: %s after %d frames, %s, orders %s, answers %d, log lines %d / %d, record replays: %s" % [tag, "over" if b.over else "NOT OVER", frames,
			str(truth.get("score_text", "")), str(orders), answers, screens[0].hud.log_text.get_paragraph_count(), screens[1].hud.log_text.get_paragraph_count(),
			str(again != null and again.events.size() == b.events.size())])
	for p in screens:
		p.session.close()
	srv.poll()
	srv.stop()
	for m in mains:
		m.queue_free()
	await process_frame

## Picking from the screen lands on surfaces the rules know: rays from above the table
## to random points must pick a spot whose height is one the table space can stand at
## there (or the ground beside a wall), on every layout of every pack.
func _pick_check() -> void:
	await process_frame
	for m in TableMap.available():
		var map := TableMap.load_named(m)
		var view := TableView.new()
		root.add_child(view)
		view.build(map)
		var space := TableSpace.new(map.layout)
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		var agree := 0
		var differ := 0
		var raised := 0
		var tight := 0
		for i in 2000:
			var at := Vector3(rng.randf_range(1, map.size.x - 1), 0.0, rng.randf_range(1, map.size.y - 1))
			var eye := at + Vector3(rng.randf_range(-20, 20), rng.randf_range(15, 40), rng.randf_range(-20, 20))
			var pk: Variant = view.pick_surface(eye * TableView.INCH, (at - eye).normalized(), {})
			if pk == null:
				continue
			var lv := space.levels_at(pk.p)
			var ok := float(pk.z) < 0.01
			for h in lv:
				if absf(float(h) - float(pk.z)) < 0.05:
					ok = true
			raised += 1 if float(pk.z) > 0.5 else 0
			if not ok:
				# A real surface where a base has no room (the edge of a narrow stair, a crate
				# top beside pipes): the rules know it, they only can't stand a fighter on it.
				for sf in space.terrain.surfaces:
					if TTTerrain.distance_to_poly(pk.p, sf.poly) <= 1e-4 and absf(space.terrain.surface_height(sf, pk.p) - float(pk.z)) < 0.05:
						ok = true
						tight += 1
						break
			if ok:
				agree += 1
			else:
				differ += 1
				if differ <= 3:
					var under := ""
					for pc in map.pieces:
						if pc.contains(pk.p):
							under += "%s (%s, %.1f\" high, %s) " % [pc.id, pc.kind, pc.height, ",".join(pc.traits)]
					print("  %s: a pick at %s height %.2f, where the space has levels %s; under it: %s" % [m, str(pk.p), float(pk.z), str(lv), under])
		print("%s: screen picks vs the table's surfaces: %d agree, %d differ (%d on raised surfaces, %d on a surface too tight to stand on)" % [m, agree, differ, raised, tight])
		if differ > 0:
			failures.append("%s: %d of 2000 picks landed on no surface the space knows" % [m, differ])
		view.queue_free()
		await process_frame
