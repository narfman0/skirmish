## The game server: a WebSocket listener, games by code, and the messages of the protocol
## (docs/online.md). It is polled: call poll() every frame (server_main.gd) or from a test's
## loop. One process hosts many games; each is a NetRoom over a GameAdapter for its ruleset.
##
## What it trusts: nothing a client says about the battle. The battle is built here from
## the setup (books only from this server's own data), with a seed it rolls itself; every
## command is checked against the sender's seat, whose turn it is and the rules.
class_name NetServer
extends RefCounted

## The rulesets this server can host: every pack in its tree (TTPacks), by the id a setup
## gives ("ruleset", or "pack"; the default pack when it names none). A new GameAdapter
## for it, or null.
static func adapter_for(ruleset: String) -> GameAdapter:
	var p := TTPacks.get_pack(ruleset) if ruleset != "" else TTPacks.default_pack()
	return PackAdapter.new(p) if p != null else null

var tcp := TCPServer.new()
var crypto := Crypto.new()
var rooms := {}
## One entry per connection: {"link": NetLink, "room": code or "", "since": msec,
## "count": messages this second, "second": which second}.
var peers: Array = []
var port := 0
## Tests: a fixed seed for every game (-1: the server rolls one per game).
var fixed_seed := -1
var max_rooms := 200
var max_peers := 400
var max_per_second := 40
## A game nobody is connected to is closed after this long (ms).
var idle_ms := 30 * 60 * 1000
var handshake_ms := 10000
var quiet := false
## Where to write each finished game's record (seed, setup, commands, events); "" for none.
var record_dir := ""
## Games that have ended since the server started.
var finished := 0
var _recorded := {}

func listen(p: int = NetProtocol.DEFAULT_PORT, bind: String = "*") -> String:
	var err := tcp.listen(p, bind)
	if err != OK:
		return "can't listen on port %d (%s)" % [p, error_string(err)]
	port = p
	_log("listening on ws://%s:%d" % ["0.0.0.0" if bind == "*" else bind, p])
	return ""

func stop() -> void:
	for e in peers:
		(e.link as NetLink).close(1001, "the server is stopping")
		(e.link as NetLink).poll()
	peers.clear()
	rooms.clear()
	tcp.stop()

func _log(s: String) -> void:
	if not quiet:
		print("[%s] %s" % [Time.get_time_string_from_system(), s])

func poll() -> void:
	while tcp.is_connection_available():
		var conn := tcp.take_connection()
		if peers.size() >= max_peers:
			conn.disconnect_from_host()
			continue
		var ws := WebSocketPeer.new()
		var link := NetLink.new(ws)
		ws.inbound_buffer_size = NetProtocol.MAX_CLIENT_MESSAGE
		if ws.accept_stream(conn) != OK:
			continue
		peers.append({"link": link, "room": "", "since": Time.get_ticks_msec(), "count": 0, "second": 0})
	var now := Time.get_ticks_msec()
	for e in peers.duplicate():
		var link: NetLink = e.link
		var msgs := link.poll()
		if link.is_connecting() and now - int(e.since) > handshake_ms:
			link.close()
		for m in msgs:
			var sec := now / 1000
			if int(e.second) != sec:
				e.second = sec
				e.count = 0
			e.count += 1
			if int(e.count) > max_per_second:
				link.send({"op": "error", "error": "too many messages"})
				link.close(1008, "too many messages")
				break
			_handle(e, m)
		if link.bad > 0:
			link.send({"op": "error", "error": "unreadable message"})
			link.bad = 0
		if link.is_closed():
			_drop(e)
	for c in rooms.keys():
		var r: NetRoom = rooms[c]
		if r.started and r.adapter.is_over() and not _recorded.has(c):
			_recorded[c] = true
			finished += 1
			_log("game %s over (seed %d)" % [c, r.adapter.seed_value()])
			if record_dir != "":
				DirAccess.make_dir_recursive_absolute(record_dir)
				var f := FileAccess.open(record_dir.path_join(c + ".json"), FileAccess.WRITE)
				if f != null:
					var rec := r.adapter.record()
					rec["code"] = c
					rec["ruleset"] = r.adapter.ruleset()
					rec["map"] = r.adapter.map_data()
					f.store_string(JSON.stringify(rec))
					f.close()
		if r.people() == 0 and now - r.last_active > idle_ms:
			_log("game %s closed: nobody there" % c)
			rooms.erase(c)

func _drop(e: Dictionary) -> void:
	peers.erase(e)
	var r: NetRoom = rooms.get(str(e.room))
	if r != null:
		var side := r.side_of(e.link)
		r.dropped(e.link)
		r.last_active = Time.get_ticks_msec()
		if side >= 0:
			_log("game %s: side %d away" % [r.code, side])

func _reply_error(e: Dictionary, why: String) -> void:
	(e.link as NetLink).send({"op": "error", "error": why})

func _handle(e: Dictionary, m: Dictionary) -> void:
	var link: NetLink = e.link
	var op := str(m.get("op", ""))
	if op in ["host", "join", "watch", "rejoin"]:
		if int(m.get("v", NetProtocol.VERSION)) != NetProtocol.VERSION:
			_reply_error(e, "this server speaks protocol %d; update the game" % NetProtocol.VERSION)
			return
		if str(e.room) != "":
			_reply_error(e, "already in game %s" % e.room)
			return
	match op:
		"ping":
			link.send({"op": "pong", "t": m.get("t", 0)})
		"list":
			link.send({"op": "games", "games": open_games()})
		"host":
			_host(e, m)
		"join":
			_join(e, m)
		"watch":
			var r: NetRoom = rooms.get(str(m.get("code", "")).to_upper())
			if r == null:
				_reply_error(e, "no game with that code")
				return
			e.room = r.code
			link.send({"op": "seat", "code": r.code, "side": -1, "role": "watcher", "token": ""})
			if not r.started:
				link.send({"op": "lobby", "code": r.code})
			r.add_watcher(link)
		"rejoin":
			_rejoin(e, m)
		"cmd":
			var r: NetRoom = rooms.get(str(e.room))
			if r == null:
				_reply_error(e, "not in a game")
				return
			var cmd: Variant = m.get("cmd")
			var res: Dictionary
			if not (cmd is Dictionary):
				res = {"error": "a command must be an object"}
			else:
				res = r.submit(r.side_of(link), cmd)
			res["op"] = "result"
			res["seq"] = m.get("seq", 0)
			res["ok"] = not res.has("error")
			link.send(res)
		"leave":
			var r: NetRoom = rooms.get(str(e.room))
			if r != null:
				r.dropped(link)
			e.room = ""
			link.close(1000, "left")
		_:
			_reply_error(e, "unknown message %s" % op)

## Games waiting for a second player, newest first, for a lobby list: code, the gangs, the
## table, the points, the host's name, and which side is open.
func open_games(limit: int = 30) -> Array:
	var out: Array = []
	for c in rooms:
		var r: NetRoom = rooms[c]
		var side := r.open_seat()
		if r.started or side < 0:
			continue
		out.append({"code": r.code, "names": r.adapter.info.get("names", []), "map": r.adapter.info.get("map", ""),
			"points": r.adapter.info.get("budget", r.adapter.info.get("points", 0)), "host": _host_name(r), "open_side": side, "since": r.last_active})
	out.sort_custom(func(a, b): return int(a.since) > int(b.since))
	return out.slice(0, limit)

static func _host_name(r: NetRoom) -> String:
	for s in r.sides:
		if r.tokens[s] != "" and r.tokens[s] != "computer":
			return str(r.names[s])
	return ""

func _new_seed() -> int:
	if fixed_seed >= 0:
		return fixed_seed
	var b := crypto.generate_random_bytes(4)
	return 1 + ((b[0] << 16) | (b[1] << 8) | b[2]) % 999999

func _host(e: Dictionary, m: Dictionary) -> void:
	if rooms.size() >= max_rooms:
		_reply_error(e, "the server is full; try later")
		return
	var setup: Variant = m.get("setup")
	if not (setup is Dictionary):
		_reply_error(e, "no setup")
		return
	var rs := str(setup.get("ruleset", setup.get("pack", "")))
	var adapter := adapter_for(rs)
	if adapter == null:
		_reply_error(e, "this server does not have the ruleset %s" % rs)
		return
	var why := adapter.open(setup, _new_seed())
	if why != "":
		_reply_error(e, why)
		return
	var humans: Array = adapter.info.get("humans", [true, true])
	var side := int(setup.get("side", humans.find(true)))
	if side < 0 or side >= humans.size() or not bool(humans[side]):
		_reply_error(e, "pick a side for yourself")
		return
	var code := NetProtocol.new_code(crypto)
	while rooms.has(code):
		code = NetProtocol.new_code(crypto)
	var r := NetRoom.new(code, adapter)
	rooms[code] = r
	var token := NetProtocol.new_token(crypto)
	r.seat(e.link, side, token, str(m.get("name", "")).left(40))
	e.room = code
	(e.link as NetLink).send({"op": "seat", "code": code, "side": side, "role": "player", "token": token})
	_log("game %s hosted: %s, %s" % [code, " vs ".join(adapter.info.get("names", [])), adapter.info.get("map", "")])
	if r.open_seat() >= 0:
		(e.link as NetLink).send({"op": "lobby", "code": code})
	else:
		r.start()

func _join(e: Dictionary, m: Dictionary) -> void:
	var r: NetRoom = rooms.get(str(m.get("code", "")).strip_edges().to_upper())
	if r == null:
		_reply_error(e, "no game with that code")
		return
	var side := r.open_seat()
	if side < 0:
		_reply_error(e, "that game is full: watch it instead")
		return
	var token := NetProtocol.new_token(crypto)
	r.seat(e.link, side, token, str(m.get("name", "")).left(40))
	e.room = r.code
	(e.link as NetLink).send({"op": "seat", "code": r.code, "side": side, "role": "player", "token": token})
	_log("game %s: side %d joined" % [r.code, side])
	r.start()

func _rejoin(e: Dictionary, m: Dictionary) -> void:
	var r: NetRoom = rooms.get(str(m.get("code", "")).strip_edges().to_upper())
	if r == null:
		_reply_error(e, "that game is gone")
		return
	var token := str(m.get("token", ""))
	var side := -1
	for s in r.sides:
		if token != "" and token != "computer" and r.tokens[s] == token:
			side = s
	if side < 0:
		_reply_error(e, "that token is not for a seat in this game")
		return
	# Whoever held the seat before (a connection not yet known to be dead) is replaced.
	for other in peers:
		if other != e and other.link == r.seats[side]:
			other.room = ""
	r.seat(e.link, side, token, str(r.names[side]))
	e.room = r.code
	(e.link as NetLink).send({"op": "seat", "code": r.code, "side": side, "role": "player", "token": token})
	_log("game %s: side %d is back" % [r.code, side])
	if not r.started:
		(e.link as NetLink).send({"op": "lobby", "code": r.code})
		return
	var seen := int(m.get("seen", -1))
	if seen >= 0 and seen <= r.history.size():
		r.catch_up(e.link, seen)
	else:
		r.send_start(e.link)
	r._presence()
