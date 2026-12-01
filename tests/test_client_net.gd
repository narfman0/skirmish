## Online play, headless and in one process: a NetServer on a local port and RemoteSession
## clients over real WebSockets, polled in turn. Whole matches with deployment by two
## scripted players; the server's battle equals a local replay of its seed, lists and
## commands, and each client saw exactly the server's events. Commands out of turn, for the
## wrong side or from someone watching are refused and change nothing; a player who drops
## comes back with his token and is sent what he missed; two games run at once.
## The default ruleset (Turf) through the neutral door: questions to the side not acting
## (Hit the dirt, Snap shot) go across the wire to the person asked and are answered there.
## Ports 47060-47079, each released at the end of its test.
extends TTTest

const ADDR := "127.0.0.1:%d"

## A scripted player: on its turn it gives the command the computer would give, decided on
## the client's own mirror (its own dice), through the session's submit like a screen.
class Bot:
	var s: RemoteSession
	var events: Array = []
	var packets := 0
	var asked: Dictionary = {}
	var refusals: Array = []
	var sent := 0
	var answers := 0
	var notices: Array = []
	var paused := false

	func _init(rs: RemoteSession) -> void:
		s = rs
		# Bound methods: a lambda would hold the bot and make a cycle with its session.
		s.packet.connect(_on_packet)
		s.question.connect(_on_question)
		s.notice.connect(_on_notice)
		# The screen starts the session once it listens: what came before is handed over now.
		s.start()

	func _on_packet(p: Dictionary) -> void:
		events.append_array(p.events)
		packets += 1

	func _on_question(q: Dictionary) -> void:
		asked = q

	func _on_notice(n: Dictionary) -> void:
		notices.append(n)
		if n.kind == "refused":
			refusals.append(n.error)

	func act() -> void:
		if paused or s.busy():
			return
		if not asked.is_empty():
			var q := asked
			asked = {}
			answers += 1
			var opts: Array = q.get("options", [])
			s.submit({"type": "answer", "id": q.get("id"), "value": opts[answers % opts.size()].value if not opts.is_empty() else true})
			return
		var st := s.state()
		if st.is_empty() or st.over or int(st.active_side) != s.side:
			return
		# What the computer would do, decided on the client's own mirror, in the door's shape.
		var c := s.suggest()
		if c.is_empty() or c.has("error"):
			refusals.append("no command: %s" % str(c))
			paused = true
			return
		var r := s.submit(c)
		if r.has("error"):
			refusals.append("local: " + str(r.error))
			paused = true
			return
		sent += 1

func _server(port: int, seed_value: int = 11) -> NetServer:
	var srv := NetServer.new()
	srv.quiet = true
	srv.fixed_seed = seed_value
	eq(srv.listen(port, "127.0.0.1"), "", "server listens on %d" % port)
	return srv

func _client() -> RemoteSession:
	var rs := RemoteSession.new()
	rs.save_seat = false
	return rs

func _pump(srv: NetServer, clients: Array, until: Callable, ms: int = 8000, bots: Array = []) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < ms:
		srv.poll()
		for c in clients:
			(c as RemoteSession).poll()
		for b in bots:
			(b as Bot).act()
		if until.call():
			return true
		OS.delay_usec(300)
	return false

func _setup(map: String = "towers", humans: Array = [true, true], scenario: String = "scrap", teams: Array = ["gunhands", "bruisers"]) -> Dictionary:
	return {"pack": "turf", "teams": teams, "budget": 800, "layout": map, "humans": humans, "scenario": scenario}

## Host and join; returns [host session, joiner session, room].
func _host_and_join(srv: NetServer, port: int, setup: Dictionary) -> Array:
	var a := _client()
	var b := _client()
	eq(a.host(ADDR % port, setup, "Ann"), "", "host connects")
	ok(_pump(srv, [a], func(): return a.code != ""), "host is given a code")
	eq(a.side, 0, "host takes side A")
	eq(b.join(ADDR % port, a.code, "Ben"), "", "joiner connects")
	ok(_pump(srv, [a, b], func(): return a.phase == "playing" and b.phase == "playing"), "both are playing")
	eq(b.side, 1, "joiner takes side B")
	var r: NetRoom = srv.rooms.get(a.code)
	ok(r != null, "the game is on the server")
	return [a, b, r]

## Plays to the end with both bots. True when it ended.
func _play_out(srv: NetServer, clients: Array, bots: Array, ms: int = 240000) -> bool:
	var r: bool = _pump(srv, clients, func():
		for c in clients:
			var st: Dictionary = (c as RemoteSession).state()
			if not bool(st.get("over", false)):
				return false
		return true, ms, bots)
	return r

## The server's battle against a local replay of its seed, lists and commands, and each
## client's events against the server's.
func _check_replay(r: NetRoom, bots: Array, tag: String) -> void:
	var rec := r.adapter.record()
	var b := TTPacks.get_pack(r.adapter.ruleset()).replay(rec.setup, rec.commands, {"table": rec.layout, "space": TableSpace.new()})
	ok(b.over, "%s: the replay ends" % tag)
	eq(JSON.stringify(TTPlain.plain(b.events, false)), JSON.stringify(rec.events), "%s: replay of seed %d + gangs + %d commands = the server's battle" % [tag, int(rec.seed), (rec.commands as Array).size()])
	var want := JSON.stringify(NetProtocol.plain(rec.events))
	for bot in bots:
		eq(JSON.stringify((bot as Bot).events), want, "%s: side %d saw every event the server had, in order" % [tag, (bot as Bot).s.side])
		eq((bot as Bot).refusals, [], "%s: side %d had nothing refused" % [tag, (bot as Bot).s.side])

func test_two_players_play_whole_matches_with_deployment() -> void:
	var port := 47060
	var cases := [["towers", "scrap", 11], ["docks", "grab", 12], ["foundry", "raid", 13]]
	var answers := 0
	for cs in cases:
		var srv := _server(port, int(cs[2]))
		var g := _host_and_join(srv, port, _setup(cs[0], [true, true], cs[1]))
		var a: RemoteSession = g[0]
		var b: RemoteSession = g[1]
		var r: NetRoom = g[2]
		eq(str(a.state().phase), "deploy", "%s: the game opens with deployment" % cs[0])
		ok(not a.info.has("seed"), "%s: the seed is not told while the battle goes on" % cs[0])
		var snap: Dictionary = r.adapter.public_snapshot(true)
		ok(not snap.has("dice") and not snap.has("ai_dice") and not snap.has("commands"), "%s: the mirror has no dice and no command log" % cs[0])
		ok(not (snap.state.setup as Dictionary).has("seed"), "%s: nor the seed" % cs[0])
		var bots := [Bot.new(a), Bot.new(b)]
		ok(_play_out(srv, [a, b], bots), "%s: the match ends (round %d, %s)" % [cs[0], int(a.state().get("round", 0)), str((bots[0] as Bot).refusals + (bots[1] as Bot).refusals)])
		var deploys := 0
		for ev in (bots[0] as Bot).events:
			if str(ev.type) in ["deploy", "deployed", "placed"]:
				deploys += 1
		ok((bots[0] as Bot).sent > 3 and (bots[1] as Bot).sent > 3, "%s: both sides gave commands (%d, %d)" % [cs[0], (bots[0] as Bot).sent, (bots[1] as Bot).sent])
		ok(r.adapter.record().commands.size() > 10, "%s: commands logged" % cs[0])
		_check_replay(r, bots, cs[0])
		eq(int(a.info.get("seed", -1)), int(cs[2]), "%s: the seed is told once it is over" % cs[0])
		eq(a.state().score_text, r.adapter.state().score_text, "%s: the score the client shows is the server's" % cs[0])
		answers += (bots[0] as Bot).answers + (bots[1] as Bot).answers
		a.close()
		b.close()
		srv.stop()
	ok(answers > 0, "questions were asked across the wire and answered there (%d)" % answers)

func test_commands_out_of_turn_or_for_the_wrong_side_are_refused() -> void:
	var port := 47062
	var srv := _server(port)
	var g := _host_and_join(srv, port, _setup())
	var a: RemoteSession = g[0]
	var b: RemoteSession = g[1]
	var r: NetRoom = g[2]
	var bots := [Bot.new(a), Bot.new(b)]
	# Play deployment through, then stop at the first activation.
	ok(_pump(srv, [a, b], func(): return str(a.state().phase) == "battle", 20000, bots), "deployment done")
	for bot in bots:
		bot.paused = true
	_pump(srv, [a, b], func(): return not a.busy() and not b.busy(), 2000)
	var active := int(r.adapter.acting_side())
	var mover: RemoteSession = a if active == 0 else b
	var idle: RemoteSession = b if active == 0 else a
	var before := JSON.stringify(r.adapter.public_snapshot(false))
	var cmds_before: int = r.adapter.record().commands.size()
	var mine := -1
	var theirs := -1
	for u in r.adapter.state().units:
		if int(u.side) == active and not u.removed and mine < 0:
			mine = int(u.id)
		if int(u.side) != active and not u.removed and theirs < 0:
			theirs = int(u.id)
	# Out of turn: the idle client refuses it itself ...
	var res := idle.submit({"type": "activate", "unit": theirs, "action": "end"})
	ok(res.has("error"), "out of turn: refused by the client (%s)" % str(res.get("error", "")))
	# ... and the server refuses it when a client sends it anyway.
	var raw := {"op": "cmd", "seq": 99, "cmd": {"type": "activate", "unit": theirs, "action": "end"}}
	idle.link.send(raw)
	var got: Array = []
	idle.notice.connect(func(n): if n.kind == "refused": got.append(n.error))
	idle._in_flight = 99
	ok(_pump(srv, [a, b], func(): return not got.is_empty()), "the server answers the out-of-turn command")
	eq(got, ["it is not your turn"], "out of turn: refused by the server")
	# The side to act orders the other side's unit.
	got.clear()
	mover.notice.connect(func(n): if n.kind == "refused": got.append(n.error))
	mover.link.send({"op": "cmd", "seq": 100, "cmd": {"type": "activate", "unit": theirs, "action": "end"}})
	mover._in_flight = 100
	ok(_pump(srv, [a, b], func(): return not got.is_empty()), "the server answers the wrong-side command")
	eq(got, ["that unit is not yours to order now"], "the other side's unit: refused")
	# An answer when nothing was asked, and nonsense.
	got.clear()
	mover.link.send({"op": "cmd", "seq": 101, "cmd": {"type": "answer", "id": 1, "value": true}})
	mover._in_flight = 101
	ok(_pump(srv, [a, b], func(): return not got.is_empty()), "answer refused")
	eq(got, ["nothing was asked"], "an answer with no question: refused")
	got.clear()
	mover.link.send({"op": "cmd", "seq": 102, "cmd": {"type": "activate", "unit": 9999, "action": "end"}})
	mover._in_flight = 102
	ok(_pump(srv, [a, b], func(): return not got.is_empty()), "unknown unit answered")
	eq(got, ["no such unit"], "a unit that does not exist: refused")
	got.clear()
	mover.link.send({"op": "cmd", "seq": 103, "cmd": {"type": "activate", "unit": mine, "action": "fly"}})
	mover._in_flight = 103
	ok(_pump(srv, [a, b], func(): return not got.is_empty()), "unknown order answered")
	ok(got.size() == 1 and str(got[0]) != "", "an order the rules don't have: refused (%s)" % str(got))
	got.clear()
	mover.link.send({"op": "cmd", "seq": 104, "cmd": "hold"})
	mover._in_flight = 104
	ok(_pump(srv, [a, b], func(): return not got.is_empty()), "a malformed command answered")
	eq(got, ["a command must be an object"], "a command that is not an object: refused")
	# Someone watching can't give orders.
	var w := _client()
	eq(w.watch(ADDR % port, a.code), "", "a watcher connects")
	ok(_pump(srv, [a, b, w], func(): return w.phase == "playing"), "the watcher sees the game")
	eq(w.side, -1, "watchers have no side")
	ok(w.submit({"type": "activate", "unit": mine, "action": "end"}).has("error"), "watcher: refused by the client")
	got.clear()
	w.notice.connect(func(n): if n.kind == "refused": got.append(n.error))
	w.link.send({"op": "cmd", "seq": 1, "cmd": {"type": "activate", "unit": mine, "action": "end"}})
	ok(_pump(srv, [a, b, w], func(): return not got.is_empty()), "watcher command answered")
	eq(got, ["you are watching this game"], "watcher: refused by the server")
	eq(JSON.stringify(r.adapter.public_snapshot(false)), before, "the battle is unchanged after every refusal")
	eq(r.adapter.record().commands.size(), cmds_before, "and nothing was logged")
	# Then the right side's order goes through.
	var ok_cmd := mover.submit({"type": "activate", "unit": mine, "action": "end"})
	ok(not ok_cmd.has("error"), "the side to act may order its own unit: %s" % str(ok_cmd))
	ok(_pump(srv, [a, b, w], func(): return r.adapter.record().commands.size() > cmds_before), "the order is carried out")
	# Joining a full game, an unknown code, a bad token.
	var c := _client()
	var errs: Array = []
	c.notice.connect(func(n): if n.kind == "error": errs.append(n.error))
	c.join(ADDR % port, a.code)
	ok(_pump(srv, [a, b, c], func(): return not errs.is_empty()), "a third player is answered")
	eq(errs, ["that game is full: watch it instead"], "a full game can't be joined")
	var d := _client()
	errs.clear()
	d.notice.connect(func(n): if n.kind == "error": errs.append(n.error))
	d.rejoin(ADDR % port, a.code, "not-a-token")
	ok(_pump(srv, [a, b, d], func(): return not errs.is_empty()), "a bad token is answered")
	eq(errs, ["that token is not for a seat in this game"], "a bad token takes no seat")
	var e := _client()
	errs.clear()
	e.notice.connect(func(n): if n.kind == "error": errs.append(n.error))
	e.join(ADDR % port, "ZZZZZ")
	ok(_pump(srv, [e], func(): return not errs.is_empty()), "an unknown code is answered")
	eq(errs, ["no game with that code"], "an unknown code")
	for x in [a, b, w, c, d, e]:
		x.close()
	srv.stop()

func test_a_player_who_drops_comes_back_and_is_brought_up_to_date() -> void:
	var port := 47064
	var srv := _server(port, 21)
	var g := _host_and_join(srv, port, _setup("market"))
	var a: RemoteSession = g[0]
	var b: RemoteSession = g[1]
	var r: NetRoom = g[2]
	var ba := Bot.new(a)
	var bb := Bot.new(b)
	ok(_pump(srv, [a, b], func(): return int(a.state().get("round", 0)) >= 2, 30000, [ba, bb]), "round 2 reached")
	# B's connection dies (no goodbye): the server sees it gone, A is told B is away.
	var away_seen: Array = []
	a.notice.connect(func(n): if n.kind == "presence": away_seen.append(n.away.duplicate()))
	b.link.peer.close()
	b.phase = "closed"
	ok(_pump(srv, [a], func(): return not away_seen.is_empty(), 5000), "A hears that B is away")
	eq(away_seen[0] if not away_seen.is_empty() else [], [false, true], "B is away")
	var b_events := bb.events.size()
	# A plays on as long as it is A's turn; then the battle waits for B.
	_pump(srv, [a], func(): return false, 1500, [ba])
	ok(r.adapter.acting_side() == 1 or r.adapter.is_over(), "the battle waits for the side that is away")
	# B comes back, from a new client with the token (as after restarting the game).
	var b2 := _client()
	eq(b2.rejoin(ADDR % port, a.code, b.token), "", "B reconnects")
	ok(_pump(srv, [a, b2], func(): return b2.phase == "playing"), "B is back in the game")
	eq(b2.side, 1, "in its own seat")
	eq(JSON.stringify(b2.state()), JSON.stringify(r.adapter.state()), "B is brought up to date from the snapshot")
	ok(away_seen.size() >= 2 and away_seen[-1] == [false, false], "A hears that B is back")
	var bb2 := Bot.new(b2)
	# And B's first connection, had it lived, would have missed only what came after.
	ok(b_events > 0, "B had seen %d events before the drop" % b_events)
	ok(_play_out(srv, [a, b2], [ba, bb2]), "the match ends after the return")
	var rec := r.adapter.record()
	var replay := TTPacks.get_pack("turf").replay(rec.setup, rec.commands, {"table": rec.layout, "space": TableSpace.new()})
	eq(JSON.stringify(TTPlain.plain(replay.events, false)), JSON.stringify(rec.events), "the battle with a drop in it replays from seed, gangs and commands")
	eq(JSON.stringify(ba.events), JSON.stringify(NetProtocol.plain(rec.events)), "A saw every event")
	eq(ba.refusals + bb.refusals + bb2.refusals, [], "nothing refused")
	a.close()
	b2.close()
	srv.stop()

func test_a_dropped_connection_catches_up_on_what_it_missed() -> void:
	var port := 47066
	var srv := _server(port, 31)
	var g := _host_and_join(srv, port, _setup("rooftops"))
	var a: RemoteSession = g[0]
	var b: RemoteSession = g[1]
	var r: NetRoom = g[2]
	var ba := Bot.new(a)
	var bb := Bot.new(b)
	ok(_pump(srv, [a, b], func(): return str(a.state().phase) == "battle", 20000, [ba, bb]), "into the battle")
	# The socket under B goes; the same session notices and comes back on its own.
	var lost: Array = []
	b.notice.connect(func(n): if n.kind == "connection": lost.append(n.state))
	b.link.peer.close()
	ok(_pump(srv, [a, b], func(): return lost.has("back"), 10000, [ba, bb]), "B's session reconnects by itself: %s" % str(lost))
	eq(lost.slice(0, 1), ["lost"], "it said the connection was lost first")
	ok(_play_out(srv, [a, b], [ba, bb]), "the match ends")
	_check_replay(r, [ba, bb], "after a reconnect")
	a.close()
	b.close()
	srv.stop()

func test_two_games_at_once() -> void:
	var port := 47068
	var srv := _server(port, 41)
	var g1 := _host_and_join(srv, port, _setup("towers"))
	var g2 := _host_and_join(srv, port, _setup("scrapyard", [true, true], "hold", ["swifts", "mob"]))
	ok(g1[0].code != g2[0].code, "two codes: %s, %s" % [g1[0].code, g2[0].code])
	eq(srv.rooms.size(), 2, "two games on the server")
	var clients := [g1[0], g1[1], g2[0], g2[1]]
	var bots: Array = []
	for c in clients:
		bots.append(Bot.new(c))
	ok(_play_out(srv, clients, bots, 400000), "both games end")
	_check_replay(g1[2], [bots[0], bots[1]], "game 1")
	_check_replay(g2[2], [bots[2], bots[3]], "game 2")
	ok(JSON.stringify(bots[0].events) != JSON.stringify(bots[2].events), "the two games are different games")
	for c in clients:
		c.close()
	srv.stop()

func test_against_the_computer_online_and_questions_go_to_their_side() -> void:
	var port := 47070
	var srv := _server(port, 51)
	var a := _client()
	eq(a.host(ADDR % port, _setup("towers", [false, true], "scrap", ["gunhands", "swifts"]), ""), "", "host connects")
	ok(_pump(srv, [a], func(): return a.phase == "playing"), "a game against the computer starts at once")
	eq(a.side, 1, "the host takes the side marked for a person")
	eq(a.controller(0), "computer", "the other side is the computer's")
	var ba := Bot.new(a)
	var asked := []
	a.question.connect(func(q): asked.append(q.kind))
	ok(_play_out(srv, [a], [ba]), "the match ends")
	var r: NetRoom = srv.rooms[a.code]
	_check_replay(r, [ba], "against the computer")
	ok(ba.answers == asked.size(), "every question asked of the person was answered (%d)" % asked.size())
	ok(asked.size() > 0, "the computer's shots and charges asked the person questions (%s)" % str(asked))
	a.close()
	srv.stop()

func test_messages_survive_the_wire_unchanged() -> void:
	var m := {"op": "packet", "a": 3.0, "b": 2.5, "c": [1.0, [0.0, -4.0]], "d": {"7": 1.0}, "e": Vector2(1, 2.5), "f": true, "g": "x"}
	var back := NetProtocol.decode(NetProtocol.encode(m))
	eq(typeof(back.a), TYPE_INT, "whole numbers come back as ints")
	eq(back.b, 2.5, "fractions stay")
	eq(back.c, [1, [0, -4]], "inside arrays too")
	eq(back.d, {"7": 1}, "keys are strings")
	eq(back.e, [1, 2.5], "vectors are arrays")
	eq(NetProtocol.decode("not json"), {}, "junk is no message")
	eq(NetProtocol.decode("[1, 2]"), {}, "an array is no message")
	eq(NetProtocol.url_of("example.org"), "ws://example.org:47000", "a bare host gets the port")
	eq(NetProtocol.url_of("wss://x.org/game"), "wss://x.org/game", "a URL is kept")
	eq(NetProtocol.url_of("https://x.org"), "wss://x.org", "https means wss")
	var crypto := Crypto.new()
	var code := NetProtocol.new_code(crypto)
	eq(code.length(), 5, "codes are five characters")
	for ch in code:
		ok(NetProtocol.CODE_CHARS.contains(ch), "code character %s" % ch)
	eq(NetProtocol.new_token(crypto).length(), 32, "tokens are 32 hex digits")
