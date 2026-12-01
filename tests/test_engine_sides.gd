## The engine additions on their own, with a made-up ruleset: any number of sides taking
## turns in seat order, questions for the side not acting (a policy answers; a person's
## question rewinds the activation), dice that save where they stand, plain data, layouts.
extends TTTest

## Each activation: roll a die, step 1" forward, ask the next side whether it minds.
class Asking extends TTRuleset:
	var first := 0
	var rewind := true
	func first_side(_b: TTBattle) -> int:
		return first
	func perform(b: TTBattle, u: TTUnit, _action: String, _params: Dictionary) -> Dictionary:
		var r := b.dice.d6()
		u.pos += Vector2(0, 1)
		b.record("step", {"unit": u.id, "roll": r})
		var other := (u.side + 1) % b.sides
		var minds: Variant = b.ask(other, "mind:%d" % u.id, {"kind": "mind"}, false)
		b.state["last"] = [u.id, r, minds]
		return {"roll": r, "minds": minds}
	func save_state(b: TTBattle) -> Variant:
		return b.state.duplicate(true) if rewind else null
	func load_state(b: TTBattle, d: Variant) -> void:
		b.state = (d as Dictionary).duplicate(true)

func _battle(sides: int, per_side: int = 1) -> TTBattle:
	var b := TTBattle.new(Asking.new(), TTSpace.new(), TTDice.new(5))
	b.sides = sides
	for s in sides:
		for k in per_side:
			var u := TTUnit.new()
			u.side = s
			u.name = "u%d_%d" % [s, k]
			b.add(u)
	for s in sides:
		b.policies[s] = func(_b, _q): return true
	return b

func test_three_sides_take_turns_in_seat_order_from_the_first() -> void:
	var b := _battle(3, 2)
	(b.rules as Asking).first = 1
	b.begin()
	var order: Array = []
	while b.round_no == 1:
		var s := b.active_side
		order.append(s)
		b.activate(b.ready_units(s)[0], "go")
	eq(order, [1, 2, 0, 1, 2, 0], "1, 2, 0 and round again")
	eq(b.round_no, 2, "then round 2")

func test_a_side_with_nothing_ready_is_passed_over() -> void:
	var b := _battle(3)
	b.units[1].removed = true
	b.begin()
	var order: Array = []
	while b.round_no == 1 and not b.over:
		order.append(b.active_side)
		b.activate(b.ready_units(b.active_side)[0], "go")
	eq(order, [0, 2], "side 1 has no one")

func test_a_policy_answers_and_the_answer_is_kept() -> void:
	var b := _battle(2)
	b.begin()
	var r := b.activate(b.units[0], "go")
	eq(r.minds, true, "the policy said yes")
	eq(b.answers, {"mind:1": true}, "kept for the log")

func test_a_persons_question_rewinds_the_activation() -> void:
	var b := _battle(2)
	b.policies.erase(1)
	b.begin()
	var u: TTUnit = b.units[0]
	var events := b.events.size()
	var rolled := b.dice.rolled
	var pos := u.pos
	var r := b.activate(u, "go")
	ok(r.has("ask"), "asked")
	eq(r.ask.side, 1, "of side 1")
	eq(r.ask.key, "mind:1", "with its key")
	eq(b.events.size(), events, "events put back")
	eq(b.dice.rolled, rolled, "dice put back")
	eq(u.pos, pos, "the unit put back")
	ok(not u.activated and b.active_side == 0, "the turn unchanged")
	ok(not b.state.has("last"), "the ruleset's state put back")
	var heard: Array = []
	b.event.connect(func(ev): heard.append(ev.type))
	r = b.activate(u, "go", {"answers": {"mind:1": false}})
	eq(r.minds, false, "the answer used")
	eq(heard, ["step"], "the events are emitted once, after it is done")
	ok(u.activated, "and the activation counts")

func test_a_ruleset_that_cannot_rewind_never_waits() -> void:
	var b := _battle(2)
	(b.rules as Asking).rewind = false
	b.policies.erase(1)
	b.begin()
	var r := b.activate(b.units[0], "go")
	ok(not r.has("ask"), "no question")
	eq(r.minds, false, "the fallback")

func test_dice_save_where_they_stand() -> void:
	var d := TTDice.new(9)
	d.roll(3)
	d.force([6])
	var s := d.save_state()
	var a := d.roll(5)
	d.load_state(s)
	eq(d.roll(5), a, "the same five again, the forced 6 first")
	var e := TTPlain.dice_from(TTPlain.dice_data(d))
	eq(e.roll(4), d.roll(4), "and through plain data")

func test_plain_data_round_trips() -> void:
	var v := {"a": Vector2(1.5, 2), "b": [1, 2.5, {"c": Vector2(0, 3)}], "d": "x"}
	var back: Variant = TTPlain.unplain(JSON.parse_string(JSON.stringify(TTPlain.plain(v))))
	eq(back, v, "Vector2s and numbers come back")

func test_layouts_from_a_directory() -> void:
	var names := TTLayouts.names("res://rulesets/turf/tables")
	ok(names.has("towers"), "found: %s" % str(names))
	var l := TTLayouts.load_layout("res://rulesets/turf/tables", "towers")
	eq(l.id, "towers", "loaded")
	eq(TTLayouts.load_layout("res://rulesets/turf/tables", "nowhere"), {}, "none: empty")
	ok(not TTLayouts.random_layout("res://rulesets/turf/tables", TTDice.new(1)).is_empty(), "a random one")
