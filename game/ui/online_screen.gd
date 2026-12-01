## Playing over the network: the server's address, then host a game (the setup screen,
## then a code to give the other player), join one from the list of games waiting or by its
## code, watch one, or come back to the last one. When the server starts the game the
## screen hands its RemoteSession on (signal play) and the battle is the usual one.
class_name OnlineScreen
extends Control

signal play(session: GameSession)
signal back

const SERVER_PATH := "user://online_server.txt"

## Shown under the title when the screen opens (why we came back here).
var message := ""
var session: RemoteSession
var address_edit: LineEdit
var name_edit: LineEdit
var code_edit: LineEdit
var status: Label
var games_box: VBoxContainer
var lobby: PanelContainer
var lobby_text: RichTextLabel
var main_box: Control
var _setup: SetupScreen
var _list_at := 0

func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.1, 0.12)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for k in ["margin_left", "margin_right"]:
		margin.add_theme_constant_override(k, 32)
	for k in ["margin_top", "margin_bottom"]:
		margin.add_theme_constant_override(k, 20)
	scroll.add_child(margin)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)
	margin.add_child(root)
	main_box = root
	root.add_child(UI.label("Play online", 30, UI.ACCENT))
	if message != "":
		root.add_child(UI.label(message, 15, Looks.WARN))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	row.add_theme_constant_override("v_separation", 8)
	root.add_child(row)
	row.add_child(UI.label("Server", 16))
	address_edit = LineEdit.new()
	address_edit.name = "Address"
	address_edit.text = _default_address()
	address_edit.custom_minimum_size.x = 300
	address_edit.placeholder_text = "host or host:port"
	row.add_child(address_edit)
	row.add_child(UI.label("Your name", 16))
	name_edit = LineEdit.new()
	name_edit.custom_minimum_size.x = 180
	name_edit.max_length = 40
	name_edit.placeholder_text = "(optional)"
	row.add_child(name_edit)
	var acts := HFlowContainer.new()
	acts.add_theme_constant_override("h_separation", 10)
	acts.add_theme_constant_override("v_separation", 8)
	root.add_child(acts)
	var host_btn := UI.button("Host a game…", _host_setup, 200)
	host_btn.name = "Btn_host"
	acts.add_child(host_btn)
	acts.add_child(UI.label("   or a game's code", 16))
	code_edit = LineEdit.new()
	code_edit.name = "Code"
	code_edit.custom_minimum_size.x = 120
	code_edit.max_length = 8
	code_edit.placeholder_text = "ABCDE"
	acts.add_child(code_edit)
	var join_btn := UI.button("Join", func(): _join(code_edit.text), 100)
	join_btn.name = "Btn_join"
	acts.add_child(join_btn)
	acts.add_child(UI.button("Watch", func(): _watch(code_edit.text), 100))
	var seat := RemoteSession.saved_seat()
	if not seat.is_empty():
		var names: Array = seat.get("names", [])
		var b := UI.button("Back to game %s (%s)" % [seat.get("code", "?"), " vs ".join(names)], func(): _rejoin(seat))
		b.name = "Btn_rejoin"
		root.add_child(b)
	var head := HBoxContainer.new()
	root.add_child(head)
	head.add_child(UI.label("Games waiting for a player", 18, UI.ACCENT))
	head.add_child(UI.button("Refresh", _list))
	games_box = VBoxContainer.new()
	root.add_child(games_box)
	status = UI.label("", 15, UI.DIM)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(status)
	var foot := HBoxContainer.new()
	root.add_child(foot)
	foot.add_child(UI.button("Back", _back, 120))
	_build_lobby()
	_list()

func _build_lobby() -> void:
	lobby = UI.panel(null, UI.BG_SOLID)
	lobby.name = "Lobby"
	lobby.set_anchors_preset(Control.PRESET_CENTER)
	lobby.grow_horizontal = Control.GROW_DIRECTION_BOTH
	lobby.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	lobby.add_child(v)
	lobby_text = UI.rich(18)
	lobby_text.custom_minimum_size.x = 420
	lobby_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(lobby_text)
	var c := UI.button("Cancel", _cancel, 160)
	c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(c)
	lobby.visible = false
	add_child(lobby)

func _default_address() -> String:
	if FileAccess.file_exists(SERVER_PATH):
		var t := FileAccess.get_file_as_string(SERVER_PATH).strip_edges()
		if t != "":
			return t
	if OS.has_feature("web"):
		var h: Variant = JavaScriptBridge.eval("window.location.hostname || ''")
		if h is String and h != "":
			return "%s:%d" % [h, NetProtocol.DEFAULT_PORT]
	return "localhost:%d" % NetProtocol.DEFAULT_PORT

func _address() -> String:
	var a := address_edit.text.strip_edges()
	var f := FileAccess.open(SERVER_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(a)
		f.close()
	return a

func _new_session() -> RemoteSession:
	if session != null and session.phase in ["browsing"]:
		return session
	if session != null:
		session.close()
	session = RemoteSession.new()
	session.notice.connect(_on_notice)
	return session

func _process(_delta: float) -> void:
	if session != null:
		session.poll()

func _list() -> void:
	var s := _new_session()
	var why := s.list_games(_address())
	status.text = why if why != "" else "Asking %s for games…" % NetProtocol.url_of(_address())

func _host_setup() -> void:
	_setup = SetupScreen.new()
	_setup.online = true
	_setup.start.connect(_host)
	_setup.back.connect(func(): _setup.queue_free(); _setup = null)
	add_child(_setup)

func _host(cfg: Dictionary) -> void:
	if _setup != null:
		_setup.queue_free()
		_setup = null
	var s := _new_session()
	var why := s.host(_address(), cfg, name_edit.text)
	_wait("Hosting on %s…" % NetProtocol.url_of(_address()) if why == "" else why)

func _join(code: String) -> void:
	if code.strip_edges() == "":
		status.text = "Type the code the host was given, or pick a game from the list."
		return
	var s := _new_session()
	var why := s.join(_address(), code, name_edit.text)
	_wait("Joining game %s…" % code.strip_edges().to_upper() if why == "" else why)

func _watch(code: String) -> void:
	if code.strip_edges() == "":
		status.text = "Type the code of the game to watch."
		return
	var s := _new_session()
	var why := s.watch(_address(), code)
	_wait("Opening game %s to watch…" % code.strip_edges().to_upper() if why == "" else why)

func _rejoin(seat: Dictionary) -> void:
	address_edit.text = str(seat.get("address", address_edit.text))
	var s := _new_session()
	var why := s.rejoin(_address(), str(seat.get("code", "")), str(seat.get("token", "")))
	_wait("Going back to game %s…" % str(seat.get("code", "")) if why == "" else why)

func _wait(text: String) -> void:
	lobby_text.text = text
	lobby.visible = true
	main_box.modulate.a = 0.35

func _cancel() -> void:
	if session != null:
		session.close()
		session = null
	lobby.visible = false
	main_box.modulate.a = 1.0
	_list()

func _back() -> void:
	if session != null:
		session.close()
	back.emit()

func _on_notice(n: Dictionary) -> void:
	match str(n.kind):
		"games":
			_show_games(n.games)
		"seat":
			if str(n.role) == "watcher":
				lobby_text.text = "Watching game [b]%s[/b]: waiting for it to start…" % str(n.code)
		"lobby":
			lobby_text.text = "Game code [font_size=34][b][color=#%s]%s[/color][/b][/font_size]\nTell the other player to join with it. Waiting for them…" % [UI.hex(UI.ACCENT), str(n.code)]
			lobby.visible = true
		"started":
			var s := session
			session = null
			play.emit(s)
		"error", "connection":
			var why := str(n.get("error", n.get("text", "")))
			lobby.visible = false
			main_box.modulate.a = 1.0
			status.text = why
			if session != null and session.phase in ["gone", "closed"]:
				session = null

func _show_games(list: Array) -> void:
	for c in games_box.get_children():
		c.queue_free()
	if list.is_empty():
		var l := UI.label("None right now. Host one, or refresh.", 15, UI.DIM)
		games_box.add_child(l)
	for g in list:
		var code := str(g.code)
		var names: Array = g.get("names", [])
		var host := str(g.get("host", ""))
		var text := "%s  ·  %s vs %s  ·  %s  ·  %d pts%s  — you would play %s" % [code, names[0] if names.size() > 0 else "?",
			names[1] if names.size() > 1 else "?", TableMap.title_of(str(g.get("map", ""))), int(g.get("points", 0)),
			("  ·  hosted by " + host) if host != "" else "", names[int(g.get("open_side", 1))] if names.size() > 1 else "?"]
		var b := UI.button(text, func(): _join(code))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = false
		games_box.add_child(b)
	status.text = "%d game%s waiting on %s." % [list.size(), "" if list.size() == 1 else "s", NetProtocol.url_of(address_edit.text)]
