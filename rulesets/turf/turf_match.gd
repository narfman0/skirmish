## One Turf battle from start to end, through commands: set up (rosters, table, scenario,
## crews), deployment, the battle, the computer's moves, questions for the side that is not
## acting, and replay. The method names and data follow the first ruleset pack's match door
## where they fit; docs/turf.md lists the differences.
##
## The setup (b.state.setup) is plain data: {"seed", "rosters": [roster per side],
## "scenario": id, "attacker": side or -1, "crews": [{"crew": [uids], "late": [uids]}],
## "table": layout name or "", "packs": [pack ids], "humans": [bool per side],
## "perks": {side: [holding perks]}, "layout": the table itself when it was generated}.
## With the command log (meta "commands") it replays the battle exactly; a generated table
## is replayed from the layout kept in the setup, never made again.
class_name TurfMatch
extends RefCounted

const TABLES := "res://rulesets/turf/tables"

static func table_names() -> Array:
	return TTLayouts.names(TABLES)

## A generated table for a "gen:<code>" name, a scenario and a number of gangs:
## TurfTableGen.make's result ({"layout": {} if the code is not one}).
static func generate(table_name: String, sc: Dictionary, sides: int) -> Dictionary:
	var ch := TurfTableGen.parse(table_name.trim_prefix("gen:"))
	if ch.is_empty():
		return {"layout": {}, "tries": 0, "problems": ["not a table code: %s" % table_name], "code": ""}
	ch["zones"] = TurfTableGen.zones_for(str(sc.get("deploy", "edges")), sides)
	return TurfTableGen.make(ch)

static func load_table(table_name: String) -> Dictionary:
	return TTLayouts.load_layout(TABLES, table_name)

## A battle ready to deploy: random legal gangs (or given rosters) at the budget, a table and
## scenario, crews picked. gangs: [gang id or roster per side] (two or more). opts:
## "table" (a name, "random" (default), "none", a layout, or "gen:<code>": a table made by
## TurfTableGen from the code, for the scenario's zones), "scenario" (id, default "scrap",
## or "random"), "attacker" (side; default rolled), "crews" ({side: [uids]} chosen),
## "humans", "packs", "space", "perks".
static func setup_match(gangs: Array, budget: int, seed_value: int, opts: Dictionary = {}) -> TTBattle:
	var data := TurfData.load_packs(opts.get("packs", []))
	var pre := TTDice.new(seed_value)
	var rosters: Array = []
	for g in gangs:
		rosters.append(g if g is Dictionary else TurfGang.random(str(g), budget, pre, data))
	var o := opts.duplicate()
	o["seed"] = seed_value
	var t: Variant = opts.get("table", "random")
	if t is String:
		if t == "random":
			o["table"] = pre.pick(table_names())
	var sid := str(opts.get("scenario", "scrap"))
	if sid == "random":
		sid = pre.pick(TurfScenario.for_sides(rosters.size(), data))
	o["scenario"] = sid
	if t is String and (t as String).begins_with("gen:"):
		var made := generate(t, data.scenario(sid), rosters.size())
		o["table"] = made.layout if not (made.layout as Dictionary).is_empty() else "none"
	if not o.has("attacker"):
		o["attacker"] = pre.pick(range(rosters.size())) if str(data.scenario(sid).get("sides", "any")) != "any" else -1
	o["crews"] = TurfScenario.crews(data.scenario(sid), rosters, int(o.attacker), opts.get("crews", {}), pre, data)
	return prepare(rosters, o)

## A battle with every gang's crew added and deployment started, nothing placed. opts:
## "seed", "dice", "space" (default a TTFlatSpace), "table" (name, layout Dictionary, or
## "none"), "scenario", "attacker", "crews" (as setup_match gives them, or {side: [uids]}
## chosen), "humans" ([bool]; a side without one gets the computer's answers), "packs",
## "perks" ({side: ["priority", "tunnels", ...]}).
static func prepare(rosters: Array, opts: Dictionary = {}) -> TTBattle:
	var data := TurfData.load_packs(opts.get("packs", []))
	var seed_value := int(opts.get("seed", -1))
	var dice: TTDice = opts.get("dice", TTDice.new(seed_value))
	var space: TTSpace = opts.get("space", TTFlatSpace.new())
	var rules := TurfRules.new(data)
	var b := TTBattle.new(rules, space, dice)
	b.sides = rosters.size()
	if seed_value >= 0:
		b.set_meta("ai_dice", TTDice.new((seed_value * 7919 + 104729) & 0x7fffffff))
	var table_name := ""
	var layout: Dictionary = {}
	var t: Variant = opts.get("table", "none")
	if t is Dictionary:
		layout = t
		table_name = str(layout.get("id", ""))
	elif str(t) != "none" and str(t) != "":
		table_name = str(t)
		layout = load_table(table_name)
	if not layout.is_empty() and space.has_method("load_terrain"):
		space.call("load_terrain", layout)
		b.state["terrain"] = layout
	elif space is TTFlatSpace:
		(space as TTFlatSpace).size = Vector2(36, 36)
	var sid := str(opts.get("scenario", "scrap"))
	var sc: Dictionary = data.scenario(sid).duplicate(true)
	if sc.is_empty():
		sc = data.scenario("scrap").duplicate(true)
	var att := int(opts.get("attacker", -1))
	if str(sc.get("sides", "any")) != "any" and att < 0:
		att = 0
	sc["attacker"] = att
	b.state["scenario"] = sc
	var crews: Array = []
	var given: Variant = opts.get("crews", [])
	if given is Array and (given as Array).size() == rosters.size():
		crews = given
	else:
		var cd := TTDice.new((maxi(seed_value, 0) * 31 + 17) & 0x7fffffff)
		crews = TurfScenario.crews(sc, rosters, att, given if given is Dictionary else {}, cd, data)
	var humans: Array = opts.get("humans", [])
	b.state["setup"] = {"seed": seed_value, "rosters": rosters.duplicate(true), "scenario": sid, "attacker": att,
		"crews": crews.duplicate(true), "table": table_name, "packs": opts.get("packs", []), "humans": humans.duplicate(),
		"perks": (opts.get("perks", {}) as Dictionary).duplicate(true)}
	if layout.has("generated") or (t is Dictionary and table_name != "" and load_table(table_name).is_empty()):
		b.state.setup["layout"] = layout.duplicate(true)
	for side in rosters.size():
		var roster: Dictionary = rosters[side]
		var crew: Array = crews[side].get("crew", [])
		var late: Array = crews[side].get("late", [])
		for e in roster.get("fighters", []):
			var uid := str(e.get("uid", ""))
			if not crew.has(uid) and not late.has(uid):
				continue
			var f := TurfGang.build_fighter(roster, e, side, data)
			f.deployed = false
			f.late = late.has(uid)
			b.add(f)
	var perks: Dictionary = opts.get("perks", {})
	var once := {}
	var late_bonus := {}
	for s in perks:
		if (perks[s] as Array).has("priority"):
			once[str(s)] = 1
		if (perks[s] as Array).has("tunnels"):
			late_bonus[str(s)] = 1
	b.state["priority_once"] = once
	b.state["late_bonus"] = late_bonus
	b.state["quit"] = []
	TurfRules.init_doors(b)
	TurfRules.sync_doors(b)
	set_policies(b)
	space.units = b.units
	TurfDeploy.setup(b)
	TurfScenario.setup(b, rules)
	return b

## The computer answers for every side not played by a person.
static func set_policies(b: TTBattle) -> void:
	var humans: Array = b.state.get("setup", {}).get("humans", [])
	b.policies = {}
	for s in b.sides:
		if s >= humans.size() or not bool(humans[s]):
			b.policies[s] = TurfAI.answer

## Lets the computer place every fighter still waiting, for every side.
static func deploy_all(b: TTBattle) -> int:
	var guard := 0
	while TurfDeploy.turn(b) >= 0 and guard < 200:
		guard += 1
		if _deploy_step(b):
			return 1
	return 0

static func _deploy_step(b: TTBattle) -> bool:
	var cmd := TurfAI.deploy_command(b)
	var why: String = cmd.get("error", "")
	if why == "" and not cmd.is_empty():
		why = submit(b, cmd).get("error", "")
	if why != "":
		submit(b, {"type": "note", "event": "refused", "data": {"unit": 0, "name": "deployment", "action": "deploy", "why": why}})
		return true
	return false

## Carries out a command and logs it (meta "commands") when it works. A command that needs
## an answer first comes back {"ask": question} and waits (pending_question); an
## {"type": "answer", "value": ...} command answers it and carries the command out.
static func submit(b: TTBattle, cmd: Dictionary) -> Dictionary:
	if str(cmd.get("type", "")) == "answer":
		if not b.has_meta("pending"):
			return {"error": "no question is waiting"}
		var p: Dictionary = b.get_meta("pending")
		var again: Dictionary = (p.cmd as Dictionary).duplicate(true)
		var params: Dictionary = again.get("params", {})
		var ans: Dictionary = params.get("answers", {})
		ans[str(p.question.key)] = cmd.get("value")
		params["answers"] = ans
		again["params"] = params
		b.remove_meta("pending")
		return submit(b, again)
	if b.has_meta("pending") and str(cmd.get("type", "")) != "note":
		return {"error": "waiting for an answer from side %d" % int(b.get_meta("pending").question.side)}
	var res := TurfCommand.apply(b, cmd)
	if res.has("ask"):
		b.set_meta("pending", {"cmd": cmd, "question": res.ask})
		return res
	if not res.has("error"):
		var logged := cmd.duplicate(true)
		if str(cmd.get("type", "")) == "activate" and not b.answers.is_empty():
			var params: Dictionary = logged.get("params", {})
			params["answers"] = TTPlain.plain(b.answers, false)
			logged["params"] = params
		if not b.has_meta("commands"):
			b.set_meta("commands", [])
		b.get_meta("commands").append(logged)
	return res

static func pending_question(b: TTBattle) -> Dictionary:
	return b.get_meta("pending").question if b.has_meta("pending") else {}

static func phase(b: TTBattle) -> String:
	if b.over:
		return "over"
	if not TurfDeploy.done(b):
		return "deploy"
	if b.round_no == 0:
		return "setup"
	return "battle"

## The command the computer would give next for whoever is to act: a deployment step,
## "begin", or an action; {} when there is nothing to do (or a person must answer).
static func ai_command(b: TTBattle) -> Dictionary:
	if b.over or b.has_meta("pending"):
		return {}
	if TurfDeploy.turn(b) >= 0:
		return TurfAI.deploy_command(b)
	if b.round_no == 0:
		return {"type": "begin"}
	var u := TurfAI.pick_fighter(b, b.active_side)
	if u == null:
		return {}
	var plan := TurfAI.choose(b, u)
	return TurfCommand.activate(u, plan.action, plan.params)

## Submits a computer action; when the rules refuse it, notes why and ends the fighter's
## activation instead. {"refused": bool, "result"}.
static func submit_ai(b: TTBattle, cmd: Dictionary) -> Dictionary:
	var res := submit(b, cmd)
	if not res.has("error") or str(cmd.get("type", "")) != "activate":
		return {"refused": res.has("error"), "result": res}
	var u := TurfRules.fighter_by_id(b, int(cmd.unit))
	submit(b, {"type": "note", "event": "refused", "data": {"unit": u.id, "name": u.name, "action": str(cmd.get("action", "")), "why": res.error}})
	return {"refused": true, "result": submit(b, TurfCommand.activate(u, "end"))}

static func ai_step(b: TTBattle) -> Dictionary:
	if b.over:
		return {"refused": 0, "done": true}
	if TurfDeploy.turn(b) >= 0:
		var bad := _deploy_step(b)
		return {"refused": 1 if bad else 0, "done": bad}
	var cmd := ai_command(b)
	if cmd.is_empty():
		return {"refused": 0, "done": true}
	if cmd.type == "begin":
		submit(b, cmd)
		return {"refused": 0, "done": b.over}
	var r := submit_ai(b, cmd)
	if r.refused and (r.result as Dictionary).has("error"):
		return {"refused": 1, "done": true}
	return {"refused": 1 if r.refused else 0, "done": b.over}

## Plays to the end with the computer on every side. Returns how many actions the rules
## refused it.
static func play(b: TTBattle, guard_max: int = 8000) -> int:
	var refused := 0
	var guard := 0
	while guard < guard_max:
		guard += 1
		var r := ai_step(b)
		refused += int(r.refused)
		if r.done:
			break
	return refused

## The battle again from its setup (b.state.setup) and command log.
static func replay(setup: Dictionary, commands: Array, opts: Dictionary = {}) -> TTBattle:
	var o := opts.duplicate()
	o["seed"] = int(setup.get("seed", -1))
	for k in ["scenario", "attacker", "crews", "packs", "humans", "perks"]:
		if setup.has(k):
			o[k] = setup[k]
	# A table kept in the setup (a generated one) is played as kept, even when the table is
	# asked for by its name.
	var kept: Variant = setup.get("layout")
	if kept is Dictionary and not (kept as Dictionary).is_empty() and (not o.has("table") or str(o.table) == str(setup.get("table", ""))):
		o["table"] = (kept as Dictionary).duplicate(true)
	elif not o.has("table"):
		o["table"] = setup.get("table", "none") if str(setup.get("table", "")) != "" else "none"
	var b := prepare(setup.get("rosters", []), o)
	for cmd in commands:
		TurfCommand.apply(b, cmd)
	if not commands.is_empty():
		b.set_meta("commands", commands.duplicate(true))
	return b
