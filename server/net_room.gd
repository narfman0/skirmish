## One game on the server: its code, the battle (through a GameAdapter), a seat per side
## with the token that claims it, the people watching, and every packet sent so far (so a
## player who drops can be sent what he missed). It checks each command against the side
## that sent it and whose turn it is, runs the computer's sides, and sends each person only
## what they may know: the packets to everyone, a question to the side it is for.
class_name NetRoom
extends RefCounted

var code := ""
var adapter: GameAdapter
var started := false
## Per side: the connection now in the seat (null when away), its token ("" while the seat
## is open, "computer" for the computer's side) and the name the player gave.
var seats: Array = []
var tokens: Array = []
var names: Array = []
## How many sides play.
var sides := 2
var watchers: Array = []
## Every packet message sent, as its text, in order.
var history: Array[String] = []
## Connections that have had the start message and so get the packets.
var _live := {}
var last_active := 0
var log_fn: Callable

func _init(c: String, a: GameAdapter) -> void:
	code = c
	adapter = a
	var humans: Array = a.info.get("humans", [true, true])
	sides = int(a.info.get("sides", humans.size()))
	seats.resize(sides)
	tokens.resize(sides)
	tokens.fill("")
	names.resize(sides)
	names.fill("")
	for s in sides:
		if s >= humans.size() or not bool(humans[s]):
			tokens[s] = "computer"
	adapter.packet.connect(_on_packet)
	adapter.question.connect(_on_question)
	last_active = Time.get_ticks_msec()

func open_seat() -> int:
	for s in sides:
		if tokens[s] == "":
			return s
	return -1

func side_of(link: NetLink) -> int:
	for s in sides:
		if seats[s] == link:
			return s
	return -1

func away() -> Array:
	var out: Array = []
	for s in sides:
		out.append(tokens[s] != "computer" and seats[s] == null)
	return out

func people() -> int:
	var n := watchers.size()
	for s in sides:
		if seats[s] != null:
			n += 1
	return n

## Takes a seat for a connection: returns its token.
func seat(link: NetLink, side: int, token: String, who: String) -> void:
	var old: NetLink = seats[side]
	if old != null and old != link:
		_live.erase(old)
		old.close(4000, "you joined this game from somewhere else")
	seats[side] = link
	tokens[side] = token
	names[side] = who
	last_active = Time.get_ticks_msec()

## The game begins: everyone in it gets the opening state, then the battle starts.
func start() -> void:
	if started:
		return
	started = true
	for link in _links():
		send_start(link)
	adapter.start()
	_run_computer()
	_presence()

func _links() -> Array:
	var out: Array = []
	for s in sides:
		if seats[s] != null:
			out.append(seats[s])
	out.append_array(watchers)
	return out

## The game as it stands, to someone arriving (or back without knowing what he missed).
func send_start(link: NetLink) -> void:
	var side := side_of(link)
	var info := adapter.info.duplicate(true)
	if adapter.is_over():
		info["seed"] = adapter.seed_value()
	var msg := {"op": "start", "code": code, "side": side, "ruleset": adapter.ruleset(), "info": info,
		"map": adapter.map_data(), "mirror": adapter.public_snapshot(true), "state": adapter.state(),
		"seen": history.size(), "away": away(), "names": names}
	var q := adapter.pending_question()
	if side >= 0 and not q.is_empty() and int(q.side) == side:
		msg["question"] = q
	link.send(msg)
	_live[link] = true

## Back after a drop, having seen `seen` packets: what was missed, then any question.
func catch_up(link: NetLink, seen: int) -> void:
	var side := side_of(link)
	for i in range(seen, history.size()):
		link.send_text(history[i])
	_live[link] = true
	var q := adapter.pending_question()
	if side >= 0 and not q.is_empty() and int(q.side) == side:
		link.send({"op": "question", "q": q})

func add_watcher(link: NetLink) -> void:
	if not watchers.has(link):
		watchers.append(link)
	if started:
		send_start(link)

## A connection closed: its seat is kept for its token.
func dropped(link: NetLink) -> void:
	_live.erase(link)
	watchers.erase(link)
	var s := side_of(link)
	if s >= 0:
		seats[s] = null
		_presence()

func _presence() -> void:
	var msg := {"op": "presence", "away": away(), "names": names}
	for link in _links():
		link.send(msg)

## A command from a side (-1 for someone watching). Returns the result for the sender:
## {"ok", ...} or {"error"}. Refused commands change nothing.
func submit(side: int, cmd: Dictionary) -> Dictionary:
	last_active = Time.get_ticks_msec()
	if side < 0:
		return {"error": "you are watching this game"}
	if not started:
		return {"error": "the game has not started"}
	if adapter.is_over():
		return {"error": "the battle is over"}
	var t := str(cmd.get("type", ""))
	var q := adapter.pending_question()
	if t == "answer":
		if q.is_empty():
			return {"error": "nothing was asked"}
		if int(q.side) != side:
			return {"error": "that question is for the other player"}
	else:
		if not q.is_empty():
			return {"error": "waiting for an answer first"}
		if adapter.acting_side() != side:
			return {"error": "it is not your turn"}
	var res := adapter.submit(cmd)
	if res.has("error"):
		return {"error": str(res.error)}
	var out := {"ok": true}
	var asked: Variant = res.get("asked")
	if asked is Dictionary and int(asked.get("side", side)) != side:
		out["waiting"] = true
	_run_computer()
	return out

func _run_computer() -> void:
	var guard := 0
	while guard < 5000 and adapter.computer_step():
		guard += 1

func _on_packet(p: Dictionary) -> void:
	var msg := {"op": "packet", "n": history.size(), "packet": p, "mirror": adapter.public_snapshot(false)}
	if adapter.is_over():
		msg["seed"] = adapter.seed_value()
	var text := NetProtocol.encode(msg)
	history.append(text)
	for link in _links():
		if _live.has(link):
			link.send_text(text)

func _on_question(q: Dictionary) -> void:
	var s := int(q.get("side", -1))
	if s >= 0 and seats[s] != null and _live.has(seats[s]):
		(seats[s] as NetLink).send({"op": "question", "q": q})
	# The other sides hear that it is deciding.
	for other in sides:
		if s >= 0 and other != s and seats[other] != null and _live.has(seats[other]):
			(seats[other] as NetLink).send({"op": "waiting", "text": "%s is deciding" % _name(s)})

func _name(s: int) -> String:
	if str(names[s]) != "":
		return str(names[s])
	return str((adapter.info.get("names", ["side A", "side B"]) as Array)[s])
