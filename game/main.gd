## The client's root: menu -> setup -> battle -> result, one screen at a time. It names no
## ruleset: battles are set up from a ruleset pack's door (TTPacks, TTPack), and a pack's
## own screens (a campaign) play their battles here through play_for.
## Command-line (after --): battle=1 pack=<id> a=<team> b=<team> budget=800 seed=1
## map=<layout> scenario=<id> humans=10 (side A a person, B the computer) jumps straight
## into a battle.
class_name Main
extends Node

var screen: Node
var last_config: Dictionary = {}
## A battle played for a pack's screen: {"owner": the screen (kept out of the tree while
## the battle is on), "session", "done": Callable(session)}; empty otherwise.
var hosted: Dictionary = {}

## Over everything when a phone is held upright: the table and its panels need the width.
var _portrait: Control

func _ready() -> void:
	UI.configure()
	var win := get_window()
	UI.fit(win)
	win.size_changed.connect(_on_resized)
	_build_portrait_notice()
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	if args.has("battle"):
		play(config_from_args(args))
	else:
		show_menu()
	if WebBridge.wanted():
		var wb := WebBridge.new()
		wb.main = self
		add_child(wb)
	if WebProbe.wanted():
		var probe := WebProbe.new()
		probe.main = self
		add_child(probe)

func _on_resized() -> void:
	UI.fit(get_window())
	_portrait.visible = UI.portrait(get_window()) and UI.touch

func _build_portrait_notice() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_portrait = PanelContainer.new()
	_portrait.add_theme_stylebox_override("panel", UI.panel_box(UI.BG_SOLID))
	_portrait.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var l := UI.label("Turn the device sideways to play.\nThe table and its panels need the width.", 22, UI.ACCENT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_portrait.add_child(l)
	layer.add_child(_portrait)
	_portrait.visible = UI.portrait(get_window()) and UI.touch

## A battle's config from command-line arguments (teams by id; random ones when not given).
static func config_from_args(args: Dictionary) -> Dictionary:
	var p := TTPacks.get_pack(str(args.get("pack", ""))) if args.has("pack") else TTPacks.default_pack()
	if p == null:
		return {}
	var o := p.setup_options()
	var teams: Array = (o.get("teams", []) as Array).map(func(t): return str(t.id))
	var n := int(args.get("sides", "2"))
	var picked: Array = []
	var keys := ["a", "b", "c", "d"]
	for i in n:
		var want := str(args.get(keys[i], ""))
		picked.append(want if teams.has(want) else (teams[(i * 3 + 1) % teams.size()] if not teams.is_empty() else ""))
	var humans_s: String = args.get("humans", "1" + "0".repeat(n - 1))
	var humans: Array = []
	for i in n:
		humans.append(humans_s.substr(i, 1) == "1")
	return {"pack": p.id(), "teams": picked, "budget": int(args.get("budget", args.get("points", str((o.get("budget", {}) as Dictionary).get("default", 400))))),
		"seed": int(args.get("seed", "1")), "layout": str(args.get("map", "random")), "scenario": str(args.get("scenario", "random")), "humans": humans}

## A quick battle of the default ruleset: two random teams, a random table and scenario.
static func quick_config(person: bool) -> Dictionary:
	var p := TTPacks.default_pack()
	if p == null:
		return {}
	var o := p.setup_options()
	var teams: Array = (o.get("teams", []) as Array).map(func(t): return str(t.id))
	if teams.is_empty():
		return {}
	var a := randi() % teams.size()
	var b := (a + 1 + randi() % maxi(1, teams.size() - 1)) % teams.size()
	var two: Array = (o.get("scenarios", []) as Array).filter(func(s): return int(s.sides[0]) <= 2)
	return {"pack": p.id(), "teams": [teams[a], teams[b]], "budget": int((o.get("budget", {}) as Dictionary).get("default", 400)),
		"seed": randi() % 100000, "layout": "random", "scenario": str(two[randi() % two.size()].id) if not two.is_empty() else "random",
		"humans": [person, false]}

func _swap(n: Node) -> void:
	if screen != null:
		if hosted.has("owner") and screen == hosted.owner:
			remove_child(screen)
		else:
			screen.queue_free()
	Engine.time_scale = 1.0
	screen = n
	add_child(n)

func show_menu() -> void:
	var m := MenuScreen.new()
	m.chosen.connect(_on_menu)
	_swap(m)

func _on_menu(choice: String) -> void:
	match choice:
		"setup":
			show_setup()
		"quick", "watch":
			var cfg := quick_config(choice == "quick")
			if cfg.is_empty():
				show_setup()
				return
			play(cfg)
		"resume":
			resume()
		"campaign":
			show_campaign()
		"online":
			show_online()
		"quit":
			get_tree().quit()

func show_setup() -> void:
	var s := SetupScreen.new()
	s.start.connect(play)
	s.back.connect(show_menu)
	_swap(s)

func play(config: Dictionary) -> PlayScreen:
	last_config = config
	var session := LocalSession.new(config)
	var err := session.open()
	if err != "":
		push_warning("can't start the battle: " + err)
		show_setup()
		return null
	return play_session(session)

## Any open session on the table: a local battle, or one on a server.
func play_session(session: GameSession) -> PlayScreen:
	var p := PlayScreen.new()
	p.finished.connect(_on_finished)
	_swap(p)
	p.begin(session)
	return p

## Plays a battle for a pack's screen (a campaign): that screen leaves the tree while the
## battle is on and comes back when it ends; done(session) is called then.
func play_for(owner_screen: Control, session: GameSession, done: Callable) -> PlayScreen:
	hosted = {"owner": owner_screen, "session": session, "done": done}
	return play_session(session)

## Playing over the network: server address, host, join, watch or come back to a game.
func show_online(message: String = "") -> OnlineScreen:
	var s := OnlineScreen.new()
	s.message = message
	s.play.connect(play_session)
	s.back.connect(show_menu)
	_swap(s)
	return s

## The campaign: the default ruleset's own campaign screen. It plays battles through
## play_for and goes back to the menu through its "back" signal.
func show_campaign(pack_id: String = "") -> Control:
	hosted = {}
	var p := TTPacks.get_pack(pack_id) if pack_id != "" else null
	if p == null:
		for q in TTPacks.all():
			if bool((q as TTPack).setup_options().get("campaign", false)):
				p = q
				break
	if p == null:
		show_menu()
		return null
	var s: Object = p.screen("campaign", {"host": self})
	if s == null or not (s is Control):
		show_menu()
		return null
	(s as Control).connect("back", show_menu)
	_swap(s as Control)
	return s as Control

## Goes on with the saved battle, if there is one.
func resume(path: String = LocalSession.SAVE_PATH) -> PlayScreen:
	var session := LocalSession.load_from(path)
	if session == null:
		show_menu()
		return null
	last_config = session.config
	return play_session(session)

func _on_finished(choice: String) -> void:
	var ps := screen as PlayScreen
	if ps != null and ps.session is RemoteSession:
		ps.session.close()
		show_online()
		return
	if not hosted.is_empty():
		var h := hosted
		hosted = {}
		var owner: Control = h.owner
		_swap(owner)
		(h.done as Callable).call(h.session)
		return
	match choice:
		"again":
			play(last_config)
		"setup":
			show_setup()
		_:
			show_menu()
