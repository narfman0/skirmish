## The server's one door to a ruleset: any pack (TTPack), hosted in the client's own
## LocalSession (same checks, same questions, same packets as a local game), with what a
## server adds: the public snapshot a client mirrors (the pack's, with the dice, the seed,
## the computer's memory and the command log taken out) and a record that replays. It
## names no ruleset.
class_name PackAdapter
extends GameAdapter

var pack: TTPack
var session: LocalSession
var _seed := 0

func _init(p: TTPack) -> void:
	pack = p

func ruleset() -> String:
	return pack.id()

## Builds the game from a setup (the setup screen's config) with the server's own seed.
## Only plain setup keys pass: a roster from a client is checked by the pack like any other.
func open(setup: Dictionary, seed_in: int) -> String:
	var cfg := {}
	for k in setup:
		if str(k) in ["space", "dice", "ruleset", "side"]:
			continue
		cfg[k] = setup[k]
	cfg["pack"] = pack.id()
	cfg["seed"] = seed_in
	cfg["deploy"] = "hand"
	_seed = seed_in
	session = LocalSession.new(cfg)
	var err := session.open()
	if err != "":
		return err
	info = {"names": session.info.names, "humans": session.info.humans, "sides": session.info.sides,
		"map": session.info.map, "budget": session.info.get("budget", 0), "points": session.info.get("budget", 0),
		"pack": pack.id(), "title": pack.title()}
	session.packet.connect(_on_packet)
	session.question.connect(_on_question)
	return ""

# Bound methods, not lambdas: a lambda would hold this adapter and make a cycle with the
# session it listens to.
func _on_packet(p: Dictionary) -> void:
	packet.emit(NetProtocol.plain(p))

func _on_question(q: Dictionary) -> void:
	question.emit(NetProtocol.plain(q))

func start() -> void:
	session.start()

func submit(cmd: Dictionary) -> Dictionary:
	return NetProtocol.plain(session.submit(cmd))

func computer_step() -> bool:
	return session.ai_step()

func acting_side() -> int:
	return session.acting_side()

func pending_question() -> Dictionary:
	return NetProtocol.plain(session.pending_question())

func is_over() -> bool:
	return session.battle.over

func state() -> Dictionary:
	return NetProtocol.plain(session.state())

func map_data() -> Dictionary:
	return NetProtocol.plain(session.map_data())

func public_snapshot(with_table: bool) -> Dictionary:
	return NetProtocol.plain(pack.public_snapshot(session.battle, with_table))

func seed_value() -> int:
	return _seed

func record() -> Dictionary:
	var r := pack.record(session.battle)
	r["seed"] = _seed
	r["config"] = session._plain_config()
	return NetProtocol.plain(r)
