## Turf through the ruleset-neutral door (TTPack), for a client, a server or a tool that
## picks a ruleset by id. The battle is TurfMatch's; what a screen needs comes from
## TurfOrders (orders, previews, odds), TurfView (the HUD's view, deployment, questions,
## the result) and TurfText (words for every event). The pack's own screens (the gang
## builder, the campaign) are under client/ and loaded only when asked for.
##
## setup_match config: the door's keys ({"teams", "rosters", "budget", "seed", "layout",
## "scenario", "humans", "space"}), plus Turf's own: "attacker", "crews", "packs", "perks".
class_name TurfPack
extends TTPack

func id() -> String:
	return "turf"

func title() -> String:
	return "No Man's Turf"

func blurb() -> String:
	return "Gang skirmish with single fighters: two actions each, levels, injuries and a campaign."

func is_default() -> bool:
	return true

func layouts() -> Array:
	return TurfMatch.table_names()

func layout(layout_name: String) -> Dictionary:
	return TurfMatch.load_table(layout_name)

func setup_options() -> Dictionary:
	var data := TurfData.base()
	var teams: Array = []
	for g in data.list("gangs"):
		teams.append({"id": str(g.id), "name": str(g.name), "text": "%s. %s" % [str(g.get("style", "")).capitalize(), str(g.get("text", ""))]})
	var scen: Array = []
	for s in data.list("scenarios"):
		var two := str(s.get("sides", "any")) != "any"
		scen.append({"id": str(s.id), "name": str(s.name), "text": str(s.get("text", "")), "sides": [2, 2] if two else [2, 4]})
	var lays: Array = []
	for n in layouts():
		lays.append({"id": n, "name": str(layout(n).get("name", n))})
	var money := str(data.info.get("money", "funds"))
	return {"sides": [2, 4], "team_word": "Gang", "teams": teams,
		"budget": {"word": money.capitalize(), "default": TurfGang.ONE_OFF_BUDGET, "min": 300, "max": 2000, "step": 50},
		"scenarios": scen, "layouts": lays, "builder": true, "campaign": true, "generator": generator()}

func generator() -> Dictionary:
	return TurfTableGen.options()

func generator_code(choices: Dictionary) -> String:
	return TurfTableGen.code_of(choices)

func generator_choices(code: String) -> Dictionary:
	return TurfTableGen.parse(code)

## The table a config would be played on. A generated one needs the scenario (its zones):
## with "random", the scenario the seed draws (as setup_match draws it).
func preview_table(config: Dictionary) -> Dictionary:
	var lay := str(config.get("layout", "random"))
	var teams: Array = config.get("teams", ["", ""])
	var sides := maxi(2, teams.size())
	var data := TurfData.load_packs(config.get("packs", []))
	var sid := str(config.get("scenario", "scrap"))
	if sid == "random" or lay == "random":
		# The same draws setup_match makes, from the battle's seed.
		var pre := TTDice.new(int(config.get("seed", 1)))
		var rosters: Array = config.get("rosters", [])
		for i in teams.size():
			var r: Variant = rosters[i] if i < rosters.size() else null
			if not (r is Dictionary) or (r as Dictionary).is_empty():
				TurfGang.random(str(teams[i]), int(config.get("budget", TurfGang.ONE_OFF_BUDGET)), pre, data)
		if lay == "random":
			lay = pre.pick(TurfMatch.table_names())
		if sid == "random":
			sid = pre.pick(TurfScenario.for_sides(sides, data))
	var sc := data.scenario(sid)
	var out := {"layout": {}, "name": "", "code": "", "tries": 0, "problems": [], "zones": [], "scenario": sid}
	if lay.begins_with("gen:"):
		var made := TurfMatch.generate(lay, sc, sides)
		out.layout = made.layout
		out.code = made.code
		out.tries = made.tries
		out.problems = made.problems
	else:
		out.layout = TurfMatch.load_table(lay)
	if (out.layout as Dictionary).is_empty():
		return out
	out.name = str(out.layout.get("name", lay))
	var size := Vector2(float(out.layout.size[0]), float(out.layout.size[1]))
	var att := 0 if str(sc.get("sides", "any")) != "any" else -1
	var zs := TurfDeploy.zones(str(sc.get("deploy", "edges")), sides, size, att)
	for i in zs.size():
		out.zones.append({"side": i, "rects": zs[i].rects})
	return out

## The battle from the door's config: random legal gangs (fixed by the seed) for sides
## without a roster.
func setup_match(config: Dictionary) -> TTBattle:
	var gangs: Array = []
	var teams: Array = config.get("teams", config.get("gangs", ["bruisers", "swifts"]))
	var rosters: Array = config.get("rosters", [])
	for i in teams.size():
		var r: Variant = rosters[i] if i < rosters.size() else null
		gangs.append(r if r is Dictionary and not (r as Dictionary).is_empty() else teams[i])
	var opts := config.duplicate()
	opts["table"] = config.get("layout", config.get("table", "random"))
	return TurfMatch.setup_match(gangs, int(config.get("budget", TurfGang.ONE_OFF_BUDGET)), int(config.get("seed", 1)), opts)

func setup_problem(config: Dictionary) -> String:
	var teams: Array = config.get("teams", [])
	if teams.size() < 2:
		return "pick at least two gangs"
	for pid in config.get("packs", []):
		if not TurfData.available().has(str(pid)):
			return "no data pack called %s" % str(pid)
	var data := TurfData.load_packs(config.get("packs", []))
	for i in teams.size():
		if data.gang(str(teams[i])).is_empty() and not (i < (config.get("rosters", []) as Array).size() and config.rosters[i] is Dictionary):
			return "no gang called %s" % str(teams[i])
	var lay := str(config.get("layout", "random"))
	if lay.begins_with("gen:") and TurfTableGen.parse(lay.trim_prefix("gen:")).is_empty():
		return "%s is not a table code (place-height-crowd-size-seed, like streets-tall-dense-36-4821)" % lay.trim_prefix("gen:")
	var sid := str(config.get("scenario", "scrap"))
	if sid != "random":
		var sc := data.scenario(sid)
		if sc.is_empty():
			return "no scenario called %s" % sid
		if str(sc.get("sides", "any")) != "any" and teams.size() != int(sc.sides):
			return "%s is for %d gangs" % [str(sc.name), int(sc.sides)]
	var rosters: Array = config.get("rosters", [])
	for i in rosters.size():
		if rosters[i] is Dictionary and not (rosters[i] as Dictionary).is_empty():
			var why := TurfGang.check(rosters[i], int(config.get("budget", TurfGang.ONE_OFF_BUDGET)), data)
			if not why.is_empty():
				return "gang %d is refused: %s" % [i + 1, "; ".join(why)]
	return ""

func side_names(b: TTBattle) -> Array:
	return TurfView.side_names(b)

## The door's commands (activate with dest/target/weapon/picks, deploy with at [x, y, z],
## answer) or Turf's own (activate with params) as TurfMatch takes them.
func submit(b: TTBattle, cmd: Dictionary) -> Dictionary:
	return TurfMatch.submit(b, native(b, cmd))

func native(b: TTBattle, cmd: Dictionary) -> Dictionary:
	match str(cmd.get("type", "")):
		"activate":
			if cmd.has("params"):
				return cmd
			return TurfOrders.command(b, cmd)
		"deploy":
			var at: Array = cmd.get("at", [0, 0])
			var c := {"type": "deploy", "unit": int(cmd.get("unit", 0)), "at": [float(at[0]), float(at[1])]}
			if cmd.has("z"):
				c["z"] = float(cmd.z)
			elif at.size() > 2:
				c["z"] = float(at[2])
			return c
		"answer":
			return {"type": "answer", "value": cmd.get("value")}
	return cmd

func check(b: TTBattle, cmd: Dictionary) -> String:
	var c := native(b, cmd)
	match str(c.get("type", "")):
		"activate":
			var u := TurfRules.fighter_by_id(b, int(c.get("unit", 0)))
			if u == null:
				return "no such fighter"
			var why := TurfOrders.can_order(b, u)
			if why != "":
				return why
			return (b.rules as TurfRules).check(b, u, str(c.action), TurfCommand.decode_params(b, c.get("params", {})))
		"deploy":
			return deploy_check(b, int(c.get("unit", 0)), [c.at[0], c.at[1], float(c.get("z", -1.0))])
	return ""

func pending_question(b: TTBattle) -> Dictionary:
	return TurfView.question_view(b, TurfMatch.pending_question(b))

func question_view(q: Dictionary) -> Dictionary:
	return q

func phase(b: TTBattle) -> String:
	var p := TurfMatch.phase(b)
	return "battle" if p == "setup" else p

func acting_side(b: TTBattle) -> int:
	return TurfView.acting_side(b)

func ai_command(b: TTBattle) -> Dictionary:
	return TurfMatch.ai_command(b)

## A peek at the computer's choice: its own dice are put back afterwards, so asking does
## not change what it does later.
func suggest(b: TTBattle) -> Dictionary:
	var ad := TurfAI.dice(b)
	var keep: Variant = ad.save_state()
	var c := TurfMatch.ai_command(b)
	ad.load_state(keep)
	match str(c.get("type", "")):
		"deploy":
			var at: Array = c.get("at", [0, 0])
			return {"type": "deploy", "unit": int(c.unit), "at": [float(at[0]), float(at[1]), float(c.get("z", -1.0))]}
		"activate":
			var p: Dictionary = c.get("params", {})
			var out := {"type": "activate", "unit": int(c.unit), "action": str(c.action)}
			for k in ["dest", "at"]:
				if p.get(k) is Array:
					out["dest"] = [float(p[k][0]), float(p[k][1]), float(p.get(k + "_z", -1.0))]
			if p.has("target"):
				out["target"] = int(p.target)
			if p.has("weapon"):
				out["weapon"] = str(p.weapon)
			if p.get("targets") is Dictionary:
				out["targets"] = (p.targets as Dictionary).duplicate()
			if p.get("fighters") is Array:
				out["picks"] = (p.fighters as Array).duplicate()
			return out
	return c

func ai_step(b: TTBattle) -> Dictionary:
	return TurfMatch.ai_step(b)

func submit_ai(b: TTBattle, cmd: Dictionary) -> Dictionary:
	return TurfMatch.submit_ai(b, native(b, cmd))

func advance(b: TTBattle) -> bool:
	if not b.over and b.round_no == 0 and TurfDeploy.done(b):
		return not TurfMatch.submit(b, {"type": "begin"}).has("error")
	return false

func replay(setup: Dictionary, commands: Array, opts: Dictionary = {}) -> TTBattle:
	return TurfMatch.replay(setup, commands, opts)

func save(b: TTBattle) -> Dictionary:
	return TurfSnapshot.save(b)

func restore(data: Dictionary, into: TTFlatSpace = null) -> TTBattle:
	return TurfSnapshot.restore(data, into)

func public_snapshot(b: TTBattle, with_table: bool) -> Dictionary:
	var d := super.public_snapshot(b, with_table)
	var st: Dictionary = d.get("state", {})
	if st.has("setup"):
		(st.setup as Dictionary).erase("seed")
	return d

func record(b: TTBattle) -> Dictionary:
	return {"setup": TTPlain.plain(b.state.get("setup", {}), false), "layout": str(b.state.get("setup", {}).get("table", "")), "commands": TTPlain.plain(b.get_meta("commands", []), false),
		"events": TTPlain.plain(b.events, false)}

func view(b: TTBattle) -> Dictionary:
	return TurfView.view(b)

func deploy_state(b: TTBattle) -> Dictionary:
	return TurfView.deploy_state(b)

func deploy_check(b: TTBattle, unit: int, at: Array) -> String:
	return TurfView.deploy_check(b, unit, at)

func orders(b: TTBattle, unit: int) -> Dictionary:
	return TurfOrders.orders(b, unit)

func preview(b: TTBattle, cmd: Dictionary) -> Dictionary:
	return TurfOrders.preview(b, cmd)

func targets(b: TTBattle, cmd: Dictionary) -> Array:
	return TurfOrders.targets(b, cmd)

func move_range(b: TTBattle, unit: int, action: String) -> Dictionary:
	return TurfOrders.move_range(b, unit, action)

func describe(b: TTBattle, ev: Dictionary, _dice: Array) -> Dictionary:
	return TurfText.describe(b, ev)

func screen(kind: String, ctx: Dictionary = {}) -> Object:
	var path: String = {"builder": "res://rulesets/turf/client/gang_screen.gd", "campaign": "res://rulesets/turf/client/campaign_screen.gd"}.get(kind, "")
	if path == "" or not ResourceLoader.exists(path):
		return null
	var s: Object = (load(path) as GDScript).new()
	if s.has_method("configure"):
		s.call("configure", ctx)
	return s

# ── What a tool reads (not part of the door) ─────────────────────────────────

## The old door's plain view, kept for tools and tests that read it.
func plain_units(b: TTBattle) -> Array:
	var us: Array = []
	for u in b.units:
		var f := u as TurfFighter
		us.append({"id": f.id, "name": f.name, "side": f.side, "pos": [f.pos.x, f.pos.y], "z": f.elev,
			"state": f.state, "on_table": f.on_table(), "health": f.health, "health_max": f.health_max,
			"pinned": f.pinned, "battered": f.battered, "rattled": f.rattled, "burning": f.burning,
			"activated": f.activated, "acting": f.acting, "actions": f.actions, "role": f.role,
			"weapons": f.weapons.duplicate(true), "gear": f.gear.duplicate(), "skills": f.skills.duplicate(),
			"carrying": f.carrying})
	return us
