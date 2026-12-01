## One battle between two or more sides: the units, the round, and whose activation it is.
## Sides take turns activating one unit each, in seat order round from whoever goes first,
## until every unit has gone; a side with nothing left to activate is passed over. What an
## activation does is the ruleset's business.
##
## Questions for a side that is not acting (a reaction, a choice of save): the ruleset asks
## with ask(side, key, question, fallback) while it carries out an activation. A side with a
## policy (a computer player) answers at once. A side without one is a person: the battle
## rewinds the activation to where it began (the ruleset's save_state / load_state, the
## dice, the events) and activate returns {"ask": question}; the caller gets the answer and
## activates again with params "answers": {key: answer}, and the rules, rolling the same
## dice, reach the question again and take the answer. A ruleset that can't save its state
## never asks: the fallback is used.
class_name TTBattle
extends RefCounted

signal event(ev: Dictionary)

var rules: TTRuleset
var space: TTSpace
var dice: TTDice
var units: Array = []
var round_no := 0
var active_side := 0
var over := false
## How many sides play, numbered 0 to sides - 1.
var sides := 2
## Everything that happened, in order: {"type", "round", ...}.
var events: Array = []
## The ruleset's own battle state (objectives, who finished first...).
var state: Dictionary = {}
## side -> Callable(battle, question) -> answer, for sides a computer plays.
var policies: Dictionary = {}
## The answers known to the activation being carried out (given in params "answers", or
## given by a policy while it ran): key -> answer. After an activation, the full set, so
## a command log can keep them and replay without asking.
var answers: Dictionary = {}
## The first question the current activation raised that nobody could answer yet.
var question: Dictionary = {}
var _can_ask := false
var _holding := false
var _held: Array = []

func _init(r: TTRuleset, s: TTSpace, d: TTDice) -> void:
	rules = r
	space = s
	dice = d

func add(u: TTUnit) -> TTUnit:
	if u.id == 0:
		u.id = units.size() + 1
	units.append(u)
	return u

func record(type: String, data: Dictionary = {}) -> void:
	var ev := {"type": type, "round": round_no}
	ev.merge(data)
	events.append(ev)
	if _holding:
		_held.append(ev)
	else:
		event.emit(ev)

func living(side: int) -> Array:
	var out: Array = []
	for u in units:
		if u.side == side and not u.removed and u.deployed:
			out.append(u)
	return out

## Units of a side that can still activate this round.
func ready_units(side: int) -> Array:
	var out: Array = []
	for u in units:
		if u.side == side and rules.is_ready(self, u):
			out.append(u)
	return out

func begin() -> void:
	space.units = units
	rules.setup(self)
	_start_round()

## Asks a side a question while an activation is carried out. key names the question within
## the activation (the same each time the rules reach it); question is plain data for the
## one who answers. Returns the answer, or fallback while waiting for a person's answer.
func ask(side: int, key: String, q: Dictionary, fallback: Variant) -> Variant:
	if answers.has(key):
		return answers[key]
	var full := q.duplicate()
	full["key"] = key
	full["side"] = side
	if policies.has(side):
		var v: Variant = (policies[side] as Callable).call(self, full)
		answers[key] = v
		return v
	if _can_ask and question.is_empty():
		question = full
	return fallback

func activate(u: TTUnit, action: String, params: Dictionary = {}) -> Dictionary:
	if over:
		return {"error": "the battle is over"}
	if u.removed or (not u.deployed and not rules.is_ready(self, u)):
		return {"error": "%s is off the table" % u.name}
	if u.activated:
		return {"error": "%s has already activated this round" % u.name}
	if u.side != active_side:
		return {"error": "it is the other side's activation"}
	answers = (params.get("answers", {}) as Dictionary).duplicate() if params.get("answers") is Dictionary else {}
	question = {}
	var saved: Variant = null
	if _someone_to_ask(u.side):
		saved = _save()
	_can_ask = saved != null
	_holding = _can_ask
	var res := rules.perform(self, u, action, params)
	_holding = false
	_can_ask = false
	if not question.is_empty():
		var q := question
		_load(saved)
		_held.clear()
		return {"ask": q}
	var held := _held
	_held = []
	for ev in held:
		event.emit(ev)
	if res.has("error"):
		return res
	if rules.activation_counts(self, u, res):
		u.activated = true
	rules.activation_ended(self, u)
	if not over and rules.keeps_turn(self, u) and not ready_units(active_side).is_empty():
		return res
	_next()
	return res

## Does some side other than the acting one lack a policy (so a person may be asked)?
func _someone_to_ask(acting: int) -> bool:
	for s in sides:
		if s != acting and not policies.has(s):
			return true
	return false

func _save() -> Variant:
	var r: Variant = rules.save_state(self)
	if r == null:
		return null
	var us: Array = []
	for u in units:
		us.append([u.pos, u.elev, u.activated, u.removed, u.deployed])
	return {"rules": r, "dice": dice.save_state(), "events": events.size(), "round_no": round_no,
		"active_side": active_side, "over": over, "units": us}

func _load(s: Dictionary) -> void:
	dice.load_state(s.dice)
	events.resize(int(s.events))
	round_no = s.round_no
	active_side = s.active_side
	over = s.over
	for i in units.size():
		var d: Array = s.units[i]
		units[i].pos = d[0]
		units[i].elev = d[1]
		units[i].activated = d[2]
		units[i].removed = d[3]
		units[i].deployed = d[4]
	rules.load_state(self, s.rules)

## The next side after `from` in seat order that has a unit ready (from itself last), or -1.
func next_ready_side(from: int) -> int:
	for k in range(1, sides + 1):
		var s := (from + k) % sides
		if not ready_units(s).is_empty():
			return s
	return -1

func _start_round() -> void:
	round_no += 1
	for u in units:
		u.activated = false
	rules.round_started(self)
	active_side = rules.first_side(self)
	if ready_units(active_side).is_empty():
		var s := next_ready_side(active_side)
		if s >= 0:
			active_side = s
	record("round", {"first": active_side})
	if next_ready_side(active_side) < 0:
		_end_round()

## Passes the turn on, as after an activation (a side that withdrew mid-round).
func pass_turn() -> void:
	_next()

func _next() -> void:
	if over:
		return
	var s := next_ready_side(active_side)
	if s >= 0:
		active_side = s
	else:
		_end_round()

func _end_round() -> void:
	rules.round_ended(self)
	record("round_end")
	var anyone := false
	for s in sides:
		if not living(s).is_empty():
			anyone = true
	if rules.is_over(self) or not anyone:
		over = true
		record("battle_end", {"winner": rules.winner(self)})
	else:
		_start_round()
