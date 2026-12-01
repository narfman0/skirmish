## A battle run in this process, through a ruleset pack's door (TTPack): it builds the
## battle on the 3D table's space, passes every command to the pack (so the battle's own
## command log replays it), paces the computer's sides to the screen (one step per ack()),
## asks a person the questions the rules leave to the side not acting, and turns each step
## into one plain-data packet with the pack's words for every event. It names no ruleset.
##
## config: {"pack": ruleset id (default: the default pack), the door's setup keys ("teams",
## "rosters", "budget", "seed", "layout", "scenario", "humans"), and the pack's own; plus
## "deploy": "hand" (default: people place their own units, the computer its own, one step
## at a time) or "auto" (the computer places everything at start, for tests)}.
class_name LocalSession
extends GameSession

var pack: TTPack
var battle: TTBattle
var space: TableSpace
var config: Dictionary
var layout: Dictionary
## Computer steps the rules refused (the pack fell back to what always works). The smoke
## run fails on any.
var refused := 0
var _moves_sent := 0
var _events_sent := 0
var _question := {}
var _dice_per_event: Array = []

func _init(cfg: Dictionary = {}) -> void:
	config = cfg

## The pack a config asks for (the default one when it names none).
static func pack_for(cfg: Dictionary) -> TTPack:
	var pid := str(cfg.get("pack", ""))
	return TTPacks.get_pack(pid) if pid != "" else TTPacks.default_pack()

## Builds the battle. Returns "" or what went wrong.
func open() -> String:
	pack = pack_for(config)
	if pack == null:
		return "this game has no ruleset called '%s'" % str(config.get("pack", ""))
	var why := pack.setup_problem(config)
	if why != "":
		return why
	space = TableSpace.new()
	var cfg := config.duplicate(true)
	cfg["space"] = space
	battle = pack.setup_match(cfg)
	if battle == null:
		return "the ruleset could not set up this battle"
	_adopt()
	info["budget"] = int(config.get("budget", 0))
	info["seed"] = int(config.get("seed", 1))
	return ""

## Takes the battle in hand: names, people, the table, the event log.
func _adopt() -> void:
	space = battle.space as TableSpace
	layout = space.layout
	var hs: Array = config.get("humans", [])
	var humans: Array = []
	for s in battle.sides:
		humans.append(bool(hs[s]) if s < hs.size() else false)
	var keep := info.duplicate()
	info = {"names": pack.side_names(battle), "humans": humans, "sides": battle.sides,
		"map": str(layout.get("name", config.get("layout", ""))), "pack": pack.id(), "title": pack.title()}
	for k in ["budget", "seed", "code"]:
		if keep.has(k):
			info[k] = keep[k]
	if not battle.event.is_connected(_on_event):
		battle.event.connect(_on_event)

## Where a saved battle goes: user:// is the browser's own storage in the web build.
const SAVE_PATH := "user://saves/battle.json"

## The battle as JSON-safe data to resume later: the pack, the setup it came from and the
## whole battle (the pack's save: dice, the command log). {} while a question waits.
func save_data() -> Dictionary:
	if not _question.is_empty():
		return {}
	return {"version": 2, "pack": pack.id(), "config": _plain_config(), "info": info.duplicate(true), "battle": pack.save(battle)}

func _plain_config() -> Dictionary:
	var c := config.duplicate(true)
	c.erase("space")
	return c

## Writes save_data() to path. Returns "" or why not.
func save_to(path: String = SAVE_PATH) -> String:
	var d := save_data()
	if d.is_empty():
		return "answer the question first"
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "can't write %s" % path
	f.store_string(JSON.stringify(d))
	f.close()
	return ""

## A session going on from save_data(): the battle restored onto the 3D table's space,
## nothing of its past played back again. Null if the data can't be read.
static func from_save(d: Dictionary) -> LocalSession:
	if not d.has("battle"):
		return null
	var cfg: Dictionary = d.get("config", {})
	var p := TTPacks.get_pack(str(d.get("pack", cfg.get("pack", ""))))
	if p == null:
		return null
	var s := LocalSession.new(cfg)
	s.pack = p
	s.info = d.get("info", {}).duplicate(true)
	var b := p.restore(d.battle, TableSpace.new())
	if b == null:
		return null
	s.battle = b
	s._adopt()
	s._events_sent = b.events.size()
	s._dice_per_event.resize(b.events.size())
	s._dice_per_event.fill([])
	s._moves_sent = s.space.move_log.size()
	var q := p.pending_question(b)
	if not q.is_empty() and s.is_human(int(q.get("side", -1))):
		s._question = q
	return s

static func load_from(path: String = SAVE_PATH) -> LocalSession:
	if not FileAccess.file_exists(path):
		return null
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return from_save(parsed) if parsed is Dictionary else null

## A copy of a battle for a client of a server: built from the server's public snapshot
## (no dice, no command log, nothing hidden), it answers the screen's previews and checks
## commands before they are sent. Its dice are not the battle's: nothing it rolls counts.
static func mirror(pack_id: String, snapshot: Dictionary, mirror_info: Dictionary) -> LocalSession:
	return from_save({"pack": pack_id, "config": {"deploy": "hand", "humans": mirror_info.get("humans", [])},
		"info": mirror_info.duplicate(true), "battle": snapshot})

## A session over a battle built elsewhere (a campaign's battle): it must be on a TableSpace.
static func wrap(p: TTPack, b: TTBattle, humans: Array, extra: Dictionary = {}) -> LocalSession:
	var s := LocalSession.new({"humans": humans, "pack": p.id()})
	s.pack = p
	s.battle = b
	s._adopt()
	for k in extra:
		s.info[k] = extra[k]
	return s

func can_save() -> bool:
	return true

## Why the command would be refused now, or "" (the pack checks it without doing it).
func check(cmd: Dictionary) -> String:
	if not _question.is_empty() or str(cmd.get("type", "")) == "answer":
		return ""
	return pack.check(battle, cmd)

## Sends the opening state. With "deploy": "auto" the computer first places every unit of
## every side; otherwise deployment is played step by step (people by command, the
## computer on ack()).
func start() -> void:
	if str(config.get("deploy", "hand")) == "auto":
		_place_all()
	_auto()
	_send([])

## The computer places everything still waiting, whoever's it is (tests, quick battles).
func _place_all() -> void:
	var guard := 0
	while pack.phase(battle) == "deploy" and guard < 500:
		guard += 1
		var cmd := pack.ai_command(battle)
		if cmd.is_empty() or cmd.has("error") or pack.submit(battle, cmd).has("error"):
			refused += 1
			break

## What nobody decides: the battle begins once deployment is done.
func _auto() -> void:
	var guard := 0
	while guard < 4 and pack.advance(battle):
		guard += 1
		if str(config.get("deploy", "hand")) == "auto":
			_place_all()

## The side whose decision is awaited: a placement, an activation, or a question.
func acting_side() -> int:
	if not _question.is_empty():
		return int(_question.side)
	return pack.acting_side(battle)

func map_data() -> Dictionary:
	return layout

func pending_question() -> Dictionary:
	return _question

func _on_event(_ev: Dictionary) -> void:
	var d := battle.dice as LoggedDice
	_dice_per_event.append(d.take() if d != null else [])

# ── Commands ─────────────────────────────────────────────────────────────────

func submit(cmd: Dictionary) -> Dictionary:
	var t := str(cmd.get("type", ""))
	if t == "answer":
		if _question.is_empty():
			return {"error": "nothing was asked"}
		if cmd.has("id") and str(cmd.id) != str(_question.get("id", "")):
			return {"error": "that question has been answered"}
		var q := _question
		_question = {}
		var res := pack.submit(battle, {"type": "answer", "id": q.get("id"), "value": cmd.get("value")})
		return _after(res, q.get("ai", false))
	if not _question.is_empty():
		return {"error": "waiting for an answer first"}
	if battle.over:
		return {"error": "the battle is over"}
	var side := pack.acting_side(battle)
	if not is_human(side):
		return {"error": "it is the computer's turn"}
	if cmd.has("unit"):
		var u := _unit(int(cmd.unit))
		if u == null:
			return {"error": "no such unit"}
		if u.side != side:
			return {"error": "that unit is not yours to order now"}
	return _after(pack.submit(battle, cmd), false)

## After a command: a question goes to the person asked; otherwise what nobody decides
## happens and the packet goes out.
func _after(res: Dictionary, ai: bool) -> Dictionary:
	if res.has("error"):
		_drop_dice()
		return {"error": res.error}
	if res.has("ask"):
		var q := pack.pending_question(battle)
		if q.is_empty():
			q = pack.question_view(res.ask)
		q["ai"] = ai
		_question = q
		question.emit(q)
		return {"ok": true, "asked": q}
	_auto()
	_send([])
	return {"ok": true, "result": res}

func _drop_dice() -> void:
	var d := battle.dice as LoggedDice
	if d != null:
		d.take()

# ── The computer's sides ─────────────────────────────────────────────────────

func ack() -> void:
	if battle.over or not _question.is_empty() or is_human(acting_side()):
		return
	ai_step()

## One step of the computer's: a placement or an action. False if there was nothing.
func ai_step() -> bool:
	if battle.over or not _question.is_empty() or is_human(acting_side()):
		return false
	var cmd := pack.ai_command(battle)
	if cmd.is_empty():
		if pack.advance(battle):
			_send([])
			return true
		return false
	if cmd.has("error"):
		refused += 1
		return false
	var r := pack.submit_ai(battle, cmd)
	if bool(r.get("refused", false)):
		refused += 1
	var res: Dictionary = r.get("result", {})
	if res.has("error"):
		_drop_dice()
		_send([])
		return true
	_after(res, true)
	return true

# ── What goes out ────────────────────────────────────────────────────────────

func _send(notes: Array) -> void:
	var evs: Array = []
	var dice: Array = []
	var shows: Array = []
	for i in range(_events_sent, battle.events.size()):
		var ev: Dictionary = TTPlain.plain(battle.events[i], false)
		var d: Array = _dice_per_event[i] if i < _dice_per_event.size() else []
		evs.append(ev)
		dice.append(d)
		shows.append(TTPlain.plain(pack.describe(battle, battle.events[i], d), false))
	_events_sent = battle.events.size()
	var moves: Array = space.move_log.slice(_moves_sent)
	_moves_sent = space.move_log.size()
	packet.emit({"events": evs, "shows": shows, "moves": moves.duplicate(true), "dice": dice, "notes": notes, "state": state()})

func state() -> Dictionary:
	var v := pack.view(battle)
	if not _question.is_empty():
		v["active_side"] = int(_question.side)
		v["asking"] = int(_question.side)
	if not v.has("names"):
		v["names"] = info.get("names", [])
	return v

func _unit(id: int) -> TTUnit:
	for u in battle.units:
		if u.id == id:
			return u
	return null

# ── Asking before committing ─────────────────────────────────────────────────

func orders(unit: int) -> Dictionary:
	return pack.orders(battle, unit)

func preview(cmd: Dictionary) -> Dictionary:
	return pack.preview(battle, cmd)

func targets(cmd: Dictionary) -> Array:
	return pack.targets(battle, cmd)

func move_range(unit: int, action: String) -> Dictionary:
	return pack.move_range(battle, unit, action)

func deploy_check(unit: int, at: Array) -> String:
	return pack.deploy_check(battle, unit, at)

func suggest() -> Dictionary:
	if battle.over or not _question.is_empty():
		return {}
	return pack.suggest(battle)
