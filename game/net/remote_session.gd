## A GameSession whose battle runs on a server (server/, docs/online.md). The screens use
## it exactly as a LocalSession: it hands them the server's packets and questions, sends
## their commands, and answers their previews from a mirror of the battle built from the
## server's public snapshot (no dice in it: the mirror measures, it never decides).
##
## A command goes off at once: submit() checks it on the mirror, sends it and returns
## {"ok": true, "sent": true}; the session is busy() until the server answers, and a
## refusal comes back as the notice {"kind": "refused"}. If the connection drops it tries
## to come back with its seat's token and is sent what it missed.
##
## Lobby notices before the game starts: {"kind": "seat", "code", "side", "role"},
## {"kind": "lobby", "code"} (waiting for the other player), {"kind": "started"},
## {"kind": "error", "error"}.
class_name RemoteSession
extends GameSession

## Where a player's seat is remembered, to come back after the game was closed.
const SEAT_PATH := "user://online.json"
const RETRY_MS := 1500
const RETRIES := 40

var link := NetLink.new()
var address := ""
## My side; -1 while watching or before a seat is given.
var side := -1
var role := ""
var code := ""
var token := ""
var ruleset := ""
## "idle", "connecting", "lobby", "playing", "lost" (trying to come back), "gone", "closed".
var phase := "idle"
var last_error := ""
## Is each side away from the game (dropped, not back yet)?
var away: Array = [false, false]
## Which sides people play (the server's word); is_human() is only my side.
var server_humans: Array = [true, true]
## The mirror of the battle: a LocalSession of the same ruleset pack, built from the
## server's public snapshot.
var mirror: GameSession
## Packets seen, counted as the server counts them.
var seen := 0
var _state: Dictionary = {}
var _map: Dictionary = {}
var _table: Dictionary = {}
var _question: Dictionary = {}
var _hello: Dictionary = {}
var _buffer: Array = []
var _screen_started := false
var _seq := 0
var _in_flight := -1
var _other_deciding := false
var _retry_at := 0
var _retries := 0
var save_seat := true
## Every event handed to the screen, in order (what this player was shown).
var shown_events: Array = []

func host(addr: String, setup: Dictionary, who: String = "") -> String:
	return _send_or_open(addr, {"op": "host", "v": NetProtocol.VERSION, "setup": NetProtocol.plain(setup), "name": who})

func join(addr: String, game_code: String, who: String = "") -> String:
	return _send_or_open(addr, {"op": "join", "v": NetProtocol.VERSION, "code": game_code.strip_edges().to_upper(), "name": who})

func watch(addr: String, game_code: String) -> String:
	return _send_or_open(addr, {"op": "watch", "v": NetProtocol.VERSION, "code": game_code.strip_edges().to_upper()})

func rejoin(addr: String, game_code: String, seat_token: String) -> String:
	return _send_or_open(addr, {"op": "rejoin", "v": NetProtocol.VERSION, "code": game_code.strip_edges().to_upper(), "token": seat_token})

## Asks the server for the games waiting for a player: the answer is the notice
## {"kind": "games", "games": [{"code", "names", "map", "points", "host", "open_side"}]}.
## The connection stays open for a host, join or watch after it.
func list_games(addr: String) -> String:
	if link.is_open() and address == addr:
		link.send({"op": "list"})
		return ""
	var why := _open(addr, {"op": "list"})
	phase = "browsing" if why == "" else phase
	return why

## After a list: join, host or watch on the same connection.
func _send_or_open(addr: String, hello: Dictionary) -> String:
	if link.is_open() and address == addr and phase == "browsing":
		phase = "connecting"
		link.send(hello)
		return ""
	return _open(addr, hello)

func _open(addr: String, hello: Dictionary) -> String:
	address = addr
	_hello = hello
	phase = "connecting"
	var why := link.open(addr)
	if why != "":
		phase = "gone"
		last_error = why
	return why

## The seat remembered from the last online game, or {}.
static func saved_seat() -> Dictionary:
	if not FileAccess.file_exists(SEAT_PATH):
		return {}
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(SEAT_PATH))
	return d if d is Dictionary else {}

static func forget_seat() -> void:
	if FileAccess.file_exists(SEAT_PATH):
		DirAccess.remove_absolute(SEAT_PATH)

func _remember_seat() -> void:
	if not save_seat or role != "player":
		return
	var f := FileAccess.open(SEAT_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"address": address, "code": code, "token": token, "side": side,
			"names": info.get("names", [])}))
		f.close()

# ── The socket ───────────────────────────────────────────────────────────────

func poll() -> void:
	if phase in ["idle", "gone", "closed"]:
		return
	if phase == "browsing":
		for m in link.poll():
			_on_message(m)
		if link.is_open() and not _hello.is_empty():
			link.send(_hello)
			_hello = {}
		if link.is_closed():
			phase = "gone"
			last_error = "could not reach the server at %s" % link.url
			notice.emit({"kind": "error", "error": last_error})
		return
	if phase == "lost" and link.is_closed():
		if Time.get_ticks_msec() >= _retry_at:
			_retry()
		return
	var was := link.is_open()
	for m in link.poll():
		_on_message(m)
	if link.is_open() and not _hello.is_empty():
		link.send(_hello)
		_hello = {}
	if link.is_closed() and phase in ["connecting", "lobby", "playing", "lost"]:
		_closed(was)

func _closed(was_open: bool) -> void:
	if phase == "playing" or (phase == "lost" and _retries < RETRIES) or (phase == "lobby" and token != ""):
		if phase != "lost":
			notice.emit({"kind": "connection", "state": "lost", "text": "Connection to the server lost: trying to get back"})
		phase = "lost"
		_in_flight = -1
		_retry_at = Time.get_ticks_msec() + RETRY_MS
		return
	if phase == "lost":
		phase = "gone"
		notice.emit({"kind": "connection", "state": "gone", "text": "Could not get back to the server"})
		return
	phase = "gone"
	if last_error == "":
		last_error = "the server closed the connection" if was_open or link.was_open() else "could not reach the server at %s" % link.url
	notice.emit({"kind": "error", "error": last_error})

func _retry() -> void:
	_retries += 1
	if _retries > RETRIES:
		phase = "gone"
		notice.emit({"kind": "connection", "state": "gone", "text": "Could not get back to the server"})
		return
	_retry_at = Time.get_ticks_msec() + RETRY_MS
	if link.open(address) == "":
		var hello := {"op": "rejoin", "v": NetProtocol.VERSION, "code": code, "token": token}
		if _screen_started or seen > 0:
			hello["seen"] = seen
		_hello = hello

func _on_message(m: Dictionary) -> void:
	match str(m.op):
		"seat":
			code = str(m.code)
			side = int(m.side)
			role = str(m.role)
			token = str(m.get("token", ""))
			if phase == "lost":
				phase = "playing" if _screen_started or not _state.is_empty() else "lobby"
				_retries = 0
				notice.emit({"kind": "connection", "state": "back", "text": "Back in the game"})
			notice.emit({"kind": "seat", "code": code, "side": side, "role": role})
		"lobby":
			phase = "lobby"
			notice.emit({"kind": "lobby", "code": str(m.code)})
		"start":
			_on_start(m)
		"packet":
			_on_packet_msg(m)
		"question":
			# Asked now: whatever this side was waiting for, the decision is its own (a snap
			# shot that hits a charger asks the charger's side in the middle of its charge).
			_other_deciding = false
			_question = m.q
			_deliver(["question", m.q])
		"waiting":
			_other_deciding = true
			notice.emit({"kind": "waiting", "text": str(m.get("text", "The other player is deciding"))})
		"result":
			if int(m.get("seq", -1)) == _in_flight:
				_in_flight = -1
			if m.has("error"):
				notice.emit({"kind": "refused", "error": str(m.error)})
			elif bool(m.get("waiting", false)):
				_other_deciding = true
				notice.emit({"kind": "waiting", "text": "The other player is deciding"})
		"presence":
			var was: Array = away
			away = m.away
			var names: Array = info.get("names", ["Side A", "Side B"])
			for s in away.size():
				if s < was.size() and bool(away[s]) != bool(was[s]) and s != side:
					var who := str(names[s]) if s < names.size() else "The other side"
					notice.emit({"kind": "presence", "away": away,
						"text": ("%s's player is away" % who) if bool(away[s]) else ("%s's player is back" % who)})
		"error":
			last_error = str(m.error)
			notice.emit({"kind": "error", "error": last_error})
		"games":
			notice.emit({"kind": "games", "games": m.get("games", [])})
		"pong":
			pass

func _on_start(m: Dictionary) -> void:
	ruleset = str(m.ruleset)
	side = int(m.side)
	server_humans = (m.info as Dictionary).get("humans", [true, true])
	var names: Array = (m.info as Dictionary).get("names", ["Side A", "Side B"])
	var mine: Array = []
	for s in names.size():
		mine.append(s == side)
	info = {"names": names, "humans": mine, "sides": names.size(), "map": str(m.info.get("map", "")),
		"budget": int(m.info.get("budget", m.info.get("points", 0))), "pack": ruleset, "online": true, "code": code}
	if (m.info as Dictionary).has("seed"):
		info["seed"] = int(m.info.seed)
	_map = m.map
	_table = (m.mirror as Dictionary).get("space", {})
	_rebuild_mirror(m.mirror)
	away = m.get("away", [false, false])
	seen = int(m.get("seen", 0))
	_other_deciding = false
	var was_playing := not _state.is_empty()
	_state = m.state
	_question = m.get("question", {})
	if was_playing:
		# Back without knowing what was missed: the state as it is now.
		_deliver(["packet", {"events": [], "moves": [], "dice": [], "notes": ["Brought up to date with the server"], "state": _state}])
		if not _question.is_empty():
			_deliver(["question", _question])
		return
	phase = "playing"
	_remember_seat()
	if not _question.is_empty():
		_buffer.append(["question", _question])
	notice.emit({"kind": "started"})

func _on_packet_msg(m: Dictionary) -> void:
	seen = int(m.get("n", seen)) + 1
	if m.has("mirror"):
		var snap: Dictionary = m.mirror
		snap["space"] = _table
		_rebuild_mirror(snap)
	var p: Dictionary = m.packet
	_state = p.state
	_other_deciding = false
	if m.has("seed"):
		info["seed"] = int(m.seed)
	if bool(_state.get("over", false)) and role == "player":
		forget_seat()
	_deliver(["packet", p])

func _rebuild_mirror(snap: Dictionary) -> void:
	var mi := {"names": info.get("names", ["Side A", "Side B"]), "humans": server_humans, "sides": info.get("sides", 2), "map": info.get("map", ""), "budget": info.get("budget", 0)}
	mirror = LocalSession.mirror(ruleset, snap, mi)

func _deliver(item: Array) -> void:
	if not _screen_started:
		_buffer.append(item)
		return
	if item[0] == "packet":
		shown_events.append_array(item[1].get("events", []))
		packet.emit(item[1])
	else:
		question.emit(item[1])

# ── GameSession ──────────────────────────────────────────────────────────────

func start() -> void:
	_screen_started = true
	var items := _buffer
	_buffer = []
	for it in items:
		_deliver(it)

func is_human(s: int) -> bool:
	return side >= 0 and s == side

func controller(s: int) -> String:
	if s == side and side >= 0:
		return "you"
	return "player" if s < server_humans.size() and bool(server_humans[s]) else "computer"

func busy() -> bool:
	return phase != "playing" or _in_flight >= 0 or _other_deciding

func busy_reason() -> String:
	if phase == "lost":
		return "connection lost, trying to get back"
	if phase != "playing":
		return "not connected"
	if _other_deciding:
		return "the other player is answering"
	return "waiting for the server" if _in_flight >= 0 else ""

func state() -> Dictionary:
	return _state

func map_data() -> Dictionary:
	return _map

func pending_question() -> Dictionary:
	return _question

func submit(cmd: Dictionary) -> Dictionary:
	if side < 0:
		return {"error": "you are watching this game"}
	if phase != "playing" or not link.is_open():
		return {"error": "not connected to the server"}
	if _in_flight >= 0:
		return {"error": "waiting for the server"}
	var t := str(cmd.get("type", ""))
	if t == "answer":
		if _question.is_empty():
			return {"error": "nothing was asked"}
		_question = {}
	else:
		if _other_deciding:
			return {"error": "the other player is answering"}
		if bool(_state.get("over", false)) or int(_state.get("active_side", -1)) != side:
			return {"error": "it is not your turn"}
		if mirror != null:
			var why := mirror.check(cmd)
			if why != "":
				return {"error": why}
	_seq += 1
	_in_flight = _seq
	link.send({"op": "cmd", "seq": _seq, "cmd": NetProtocol.plain(cmd)})
	return {"ok": true, "sent": true}

func close() -> void:
	if phase in ["playing", "lobby", "connecting", "lost"]:
		link.send({"op": "leave"})
		link.poll()
	link.close()
	phase = "closed"

# Asking before committing: the mirror answers, as a local game would.

func orders(unit: int) -> Dictionary:
	return mirror.orders(unit) if mirror != null else {}

func preview(cmd: Dictionary) -> Dictionary:
	return mirror.preview(cmd) if mirror != null else {}

func targets(cmd: Dictionary) -> Array:
	return mirror.targets(cmd) if mirror != null else []

func move_range(unit: int, action: String) -> Dictionary:
	return mirror.move_range(unit, action) if mirror != null else {}

func deploy_check(unit: int, at: Array) -> String:
	return mirror.deploy_check(unit, at) if mirror != null else "not connected"

func suggest() -> Dictionary:
	return mirror.suggest() if mirror != null else {}
