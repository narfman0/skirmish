## A Turf battle as a screen shows it, through the neutral door (TTPack.view,
## deploy_state, question_view): the round and the scenario, every fighter with its state
## and conditions in words and in the pose and outline of its figure, the deployment step,
## the questions for the side not acting, and the result. Colours in the bbcode are names
## the client paints: side0..side3, good, bad, warn, dim, accent.
class_name TurfView
extends RefCounted

const ROLE_WORDS := {"boss": "Boss", "second": "Second", "specialist": "Specialist", "crew": "Crew",
	"greenhorn": "Greenhorn", "outsider": "Outsider"}

static func _r(b: TTBattle) -> TurfRules:
	return b.rules as TurfRules

static func side_names(b: TTBattle) -> Array:
	var out: Array = []
	var rosters: Array = b.state.get("setup", {}).get("rosters", [])
	for s in b.sides:
		var n := ""
		if s < rosters.size():
			var ro: Dictionary = rosters[s]
			n = str(ro.get("name", ""))
			if n == "":
				n = str(_r(b).data.gang(str(ro.get("gang", ""))).get("name", ""))
		out.append(n if n != "" else "Gang %d" % (s + 1))
	return out

static func view(b: TTBattle) -> Dictionary:
	var r := _r(b)
	var sc := r.scenario(b)
	var names := side_names(b)
	var units: Array = []
	for u in b.units:
		if (u as TurfFighter).benched:
			continue
		units.append(unit_view(b, u))
	var objs: Array = []
	for o in TurfScenario.objectives(b):
		var at: Vector2 = TTPlain.point(o.at)
		var owner := -1
		var label := str(o.get("kind", ""))
		if int(o.get("carrier", 0)) != 0:
			var c := TurfRules.fighter_by_id(b, int(o.carrier))
			if c != null:
				owner = c.side
				at = c.pos
				label = "carried"
		if int(o.get("banked", -1)) >= 0:
			continue
		if bool(o.get("wrecked", false)):
			label = "wrecked"
		var z := float(o.get("z", 0.0))
		if int(o.get("carrier", 0)) != 0:
			var cf := TurfRules.fighter_by_id(b, int(o.carrier))
			if cf != null:
				z = cf.elev
		objs.append({"pos": [at.x, at.y], "z": z, "owner": owner, "label": label, "kind": str(o.get("kind", "")),
			"ring": float(sc.get("radius", 3.0)) if str(o.get("kind", "")) == "marker" else 0.0})
	var ph := TurfMatch.phase(b)
	var st := {"round": b.round_no, "rounds": int(sc.get("rounds", 8)), "active_side": acting_side(b), "sides": b.sides,
		"phase": "deploy" if ph == "deploy" else ("over" if ph == "over" else "battle"), "over": b.over,
		"winner": r.winner(b) if b.over else -2, "names": names, "objectives": objs, "units": units,
		"score_text": score_text(b, names), "panel": scenario_panel(b), "deploy": deploy_state(b),
		"doors": (b.state.get("doors", {}) as Dictionary).duplicate()}
	if b.over:
		st["result"] = result_text(b, names)
	return st

static func acting_side(b: TTBattle) -> int:
	var t := TurfDeploy.turn(b)
	if t >= 0:
		return t
	if b.has_meta("pending"):
		return int(b.get_meta("pending").question.side)
	return b.active_side

## The top bar's score: the scenario's count per gang.
static func score_text(b: TTBattle, names: Array) -> String:
	var r := _r(b)
	var s := TurfScenario.score(b, r)
	var word: String = {"scrap": "Out", "grab": "Crates", "hold": "Points", "raid": "Wrecked", "night_run": "Escaped", "ambush": ""}.get(str(r.scenario(b).get("kind", "")), "")
	var bits: Array = []
	for i in s.size():
		bits.append("[color=side%d][b]%d[/b][/color]" % [i, int(s[i])])
	return ("%s  " % word if word != "" else "") + " : ".join(bits)

static func scenario_panel(b: TTBattle) -> String:
	var sc := _r(b).scenario(b)
	if sc.is_empty():
		return ""
	var t := "[b]%s[/b]  [color=dim]%d rounds%s[/color]" % [str(sc.get("name", "")), int(sc.get("rounds", 8)), ", dark" if bool(sc.get("dark", false)) else ""]
	var att := int(sc.get("attacker", -1))
	if att >= 0:
		t += "\n[color=side%d]%s[/color] attack" % [att, side_names(b)[att]]
	var text := str(sc.get("text", ""))
	if text != "":
		t += "\n[color=dim]%s[/color]" % text
	return t

# ── Fighters ─────────────────────────────────────────────────────────────────

static func unit_view(b: TTBattle, f: TurfFighter) -> Dictionary:
	var r := _r(b)
	var on := f.on_table()
	var why := TurfOrders.can_order(b, f) if on or f.arriving else "off the table"
	var pose := "stand"
	if f.is_down():
		pose = "down"
	elif f.pinned:
		pose = "cower"
	var outline := ""
	if f.burning:
		outline = "burning"
	elif f.rattled:
		outline = "shaken"
	elif f.battered:
		outline = "battered"
	var forms: Array = []
	if on:
		forms.append([f.pos.x, f.pos.y, f.elev])
	return {"id": f.id, "name": f.name, "side": f.side, "pos": [f.pos.x, f.pos.y], "z": f.elev,
		"removed": not on, "ready": why == "", "acting": f.acting, "activated": f.activated, "pose": pose,
		"outline": outline, "fire": f.burning and on, "formation": forms, "cost": f.cost, "role": f.role,
		"models": [{"look": look(r, f), "hp": f.health, "hp_max": f.health_max}],
		"tag": tag(b, f), "panel": panel(b, f), "tip": tip(b, f),
		"state": f.state, "pinned": f.pinned, "battered": f.battered, "rattled": f.rattled, "burning": f.burning,
		"locked": on and f.is_up() and r.is_locked(b, f), "carrying": f.carrying != "", "late": f.late or f.arriving,
		"actions": f.actions if f.acting else 0}

## How the figure is drawn: a kind and what it holds, from the fighter's role, armour and
## weapons (FigureKit reads these names).
static func look(r: TurfRules, f: TurfFighter) -> Dictionary:
	var kind := "plain"
	if f.role == "boss":
		kind = "hero"
	elif f.armour > 0 and f.armour <= 4:
		kind = "big"
	elif f.body >= 4 or (f.armour > 0 and f.armour <= 5):
		kind = "tough"
	var main := ""
	var main_v := -1
	var hand := ""
	for we in f.weapons:
		var w := r.data.weapon(we.id)
		var g := ""
		var v := 0
		match str(w.cat):
			"heavy":
				g = "launcher" if float(w.traits.get("spread", 0)) > 0 else "heavy_gun"
				v = 5
			"special":
				g = "long_rifle" if float(w.get("long", 0)) >= 30 else "rifle"
				v = 4
			"basic":
				g = "rifle"
				v = 3
			"pistol":
				g = "pistol"
				v = 1
			"melee":
				var h := "heavy_blade" if bool(w.traits.get("two_handed", false)) else "blade"
				if hand == "" or h == "heavy_blade":
					hand = h
		if g != "" and v > main_v:
			main = g
			main_v = v
	var gear: Array = []
	if main == "" or (main == "pistol" and hand != ""):
		gear = [hand if hand != "" else "fists"]
		if main == "pistol":
			gear.append("pistol")
	elif main_v >= 3:
		gear = [main]
	else:
		gear = [main]
	return {"kind": kind, "gear": gear, "shield": f.has_gear("shield")}

## The words after the name on its tag: health, then state and conditions.
static func tag(b: TTBattle, f: TurfFighter) -> String:
	var bits: Array = []
	if f.health_max > 1 or f.health < f.health_max:
		bits.append("[color=%s]%d/%d[/color]" % ["bad" if f.health < f.health_max else "dim", f.health, f.health_max])
	bits.append_array(state_words(b, f, true))
	return " ".join(bits)

## State and conditions in words (upper case on tags).
static func state_words(b: TTBattle, f: TurfFighter, upper: bool) -> Array:
	var out: Array = []
	var add := func(w: String, c: String) -> void:
		out.append("[color=%s][b]%s[/b][/color]" % [c, w.to_upper() if upper else w])
	if f.state == "out":
		add.call("Out", "bad")
	elif f.state == "fled":
		add.call("Left the table", "dim")
	elif f.is_down():
		add.call("Down", "bad")
	if f.pinned:
		add.call("Pinned", "warn")
	if f.battered:
		add.call("Battered", "bad")
	if f.rattled:
		add.call("Rattled", "warn")
	if f.burning:
		add.call("Burning", "bad")
	if f.on_table() and f.is_up() and _r(b).is_locked(b, f):
		add.call("Locked", "warn")
	if f.carrying != "":
		add.call("Carrying", "accent")
	if f.late:
		add.call("Arrives late", "dim")
	elif f.arriving:
		add.call("Arriving", "accent")
	if f.lurking:
		add.call("Lurking", "dim")
	return out

static func tip(b: TTBattle, f: TurfFighter) -> String:
	var t := "[color=side%d][b]%s[/b][/color]  %s · Health %d/%d" % [f.side, f.name, ROLE_WORDS.get(f.role, f.role), f.health, f.health_max]
	var w := state_words(b, f, false)
	if not w.is_empty():
		t += "\n" + " · ".join(w)
	return t

static func panel(b: TTBattle, f: TurfFighter) -> String:
	var r := _r(b)
	var type_name := str(r.data.fighter_type(f.gang_id, f.type_id).get("name", f.type_id)) if f.role != "outsider" else str(r.data.get_entry("outsiders", f.type_id).get("name", f.type_id))
	var t := "[color=side%d][b]%s[/b][/color]  [color=dim]%s, %s · %d[/color]\n" % [f.side, f.name, type_name, ROLE_WORDS.get(f.role, f.role), f.cost]
	t += "Move [b]%d[/b]  Aim [b]%d+[/b]  Fight [b]%d+[/b]  Body [b]%d[/b]  Nerve [b]%d+[/b]\n" % [f.move, f.aim, f.fight, f.body, f.nerve]
	t += "Health [b][color=%s]%d[/color] / %d[/b]" % ["bad" if f.health < f.health_max else "good", f.health, f.health_max]
	if f.armour > 0:
		t += "   Armour [b]%d+[/b]" % f.armour
	t += "\n"
	var w := state_words(b, f, false)
	if f.activated:
		w.append("[color=dim]activated this round[/color]")
	elif f.acting:
		w.append("[color=accent]acting: %d %s left[/color]" % [f.actions, "action" if f.actions == 1 else "actions"])
	if not w.is_empty():
		t += " · ".join(w) + "\n"
	t += "[color=accent]Weapons[/color]\n"
	for we in f.weapons:
		t += " " + weapon_line(r, f, we) + "\n"
	t += " [color=dim]Fists, always[/color]\n"
	var gear: Array = []
	for g in f.gear:
		gear.append(str(r.data.gear_item(g).get("name", g)))
	if not gear.is_empty():
		t += "[color=accent]Gear[/color] %s\n" % ", ".join(gear)
	var sk: Array = []
	for s in f.skills:
		sk.append(str(r.data.skill(s).get("name", s)))
	if not sk.is_empty():
		t += "[color=accent]Skills[/color] %s\n" % ", ".join(sk)
	if f.carrying != "":
		t += "[color=accent]Carrying[/color] a crate (can't Run)\n"
	return t

static func weapon_line(r: TurfRules, f: TurfFighter, we: Dictionary) -> String:
	var w := r.data.weapon(we.id)
	var bits: Array = []
	if float(w.get("long", 0)) > 0:
		bits.append("%s\"/%s\"" % [TurfOrders._n(float(w.short)), TurfOrders._n(float(w.long))])
	var punch := r.punch_of(f, w, str(w.cat) == "melee")
	bits.append("Punch %d" % punch)
	if int(w.pierce) > 0:
		bits.append("Pierce %d" % int(w.pierce))
	bits.append("Dmg %d" % int(w.damage))
	var tr: Array = []
	for k in (w.traits as Dictionary):
		var v: Variant = w.traits[k]
		var tn := str(r.data.get_entry("traits", k).get("name", k))
		tr.append(tn if v is bool else "%s %s" % [tn, TurfOrders._n(float(v))])
	if not tr.is_empty():
		bits.append(", ".join(tr))
	var t := "%s  [color=dim]%s[/color]" % [str(w.name), " · ".join(bits)]
	if bool(we.jammed):
		t += " [color=bad][b]jammed[/b][/color]"
	var few := int(w.traits.get("few", 0))
	if few > 0:
		t += " [color=%s](%d of %d left)[/color]" % ["bad" if int(we.used) >= few else "dim", few - int(we.used), few]
	return t

# ── Deployment ───────────────────────────────────────────────────────────────

static func deploy_state(b: TTBattle) -> Dictionary:
	var side := TurfDeploy.turn(b)
	if side < 0:
		return {}
	var step := TurfDeploy.step(b)
	var zs: Array = []
	for s in b.sides:
		var z := TurfDeploy.zone(b, s)
		zs.append({"side": s, "rects": z.get("rects", []), "circle": z.get("circle", [])})
	var waiting: Array = TurfDeploy.waiting(b, side).map(func(u): return u.id)
	var names := side_names(b)
	var out := {"side": side, "step": step, "units": waiting, "zones": zs, "anywhere": step == "lurk",
		"area": TurfDeploy.zone(b, side).get("rects", [[0, 0, 0, 0]])[0], "circle": TurfDeploy.zone(b, side).get("circle", []), "buttons": []}
	if step == "lurk":
		out["text"] = "[b]Lurkers[/b]: place anywhere at least %d\" from every enemy, where a fighter could walk to from the ground (no jump)." % int(TurfDeploy.LURK)
		var away: Array = []
		for o in b.units:
			if o.side != side and o.on_table():
				away.append(o.id)
		out["away_from"] = away
		out["away_in"] = TurfDeploy.LURK
	else:
		out["text"] = "[b]Deployment[/b] ([color=side%d]%s[/color]): pick a fighter, then click inside the gang's zone (the bright outline). Gangs take turns, one fighter at a time." % [side, names[side]]
		for id in waiting:
			var u := TurfRules.fighter_by_id(b, id)
			if u.has_skill("lurker"):
				out.buttons.append({"label": "Hold back %s (Lurker)" % u.name, "cmd": {"type": "set_aside", "unit": id}})
	return out

static func deploy_check(b: TTBattle, unit: int, at: Array) -> String:
	var u := TurfRules.fighter_by_id(b, unit)
	if u == null or at.size() < 2:
		return "no such fighter"
	return TurfDeploy.check(b, u, Vector2(float(at[0]), float(at[1])), float(at[2]) if at.size() > 2 else -1.0)

# ── Questions and the result ─────────────────────────────────────────────────

static func question_view(b: TTBattle, q: Dictionary) -> Dictionary:
	if q.is_empty():
		return {}
	var r := _r(b)
	var out := q.duplicate(true)
	out["id"] = str(q.get("key", ""))
	var side := int(q.get("side", 0))
	var who := "[color=side%d][b]%s[/b][/color]" % [side, side_names(b)[side]]
	match str(q.get("kind", "")):
		"duck":
			var w := r.data.weapon(str(q.get("weapon", "")))
			out["text"] = "%s: your [b]%s[/b] is hit %d %s by [b]%s[/b]'s %s.\n[b]Hit the dirt?[/b] Thrown flat at once (Pinned), each hit is shrugged off on a %d+ before the hurt rolls. One reaction a round." % [
				who, q.unit_name, int(q.hits), "time" if int(q.hits) == 1 else "times", q.attacker_name, str(w.get("name", "weapon")), TurfRules.DUCK_ON]
			out["options"] = [{"label": "Hit the dirt", "value": true, "key": "y"}, {"label": "Stand", "value": false, "key": "n"}]
		"snap_shot":
			out["text"] = "%s: your [b]%s[/b] is charged by [b]%s[/b].\n[b]Snap shot?[/b] Fire at the charger first with -1 to hit; if it leaves the charger Pinned, Down or Out, the charge fails. One reaction a round." % [who, q.unit_name, q.attacker_name]
			var opts: Array = []
			for wid in q.get("weapons", []):
				opts.append({"label": "Fire %s" % str(r.data.weapon(str(wid)).get("name", wid)), "value": str(wid), "key": "y" if opts.is_empty() else ""})
			opts.append({"label": "Hold fire", "value": "", "key": "n"})
			out["options"] = opts
		_:
			out["text"] = "%s: %s" % [who, str(q.get("kind", "?"))]
			out["options"] = [{"label": "Yes", "value": true, "key": "y"}, {"label": "No", "value": false, "key": "n"}]
	return out

static func result_text(b: TTBattle, names: Array) -> String:
	var r := _r(b)
	var w := r.winner(b)
	var t := "[font_size=30][b]%s[/b][/font_size]\n" % ("Draw" if w < 0 else "[color=side%d]%s win[/color]" % [w, names[w]])
	var why := str(b.state.get("why", ""))
	if why != "":
		t += "[color=dim]%s[/color]\n" % why
	t += "%s after %d rounds: %s\n\n" % [str(r.scenario(b).get("name", "")), b.round_no, score_text(b, names)]
	for s in b.sides:
		var up := 0
		var down := 0
		var out := 0
		var total := 0
		for u in b.units:
			if u.side != s or u.benched:
				continue
			total += 1
			if u.state == "out":
				out += 1
			elif u.state == "down":
				down += 1
			elif u.on_table():
				up += 1
		var quit := (b.state.get("quit", []) as Array).has(s)
		t += "[color=side%d][b]%s[/b][/color]: %d of %d standing, %d Down, %d Out%s\n" % [s, names[s], up, total, down, out, "  [color=dim](left the battle)[/color]" if quit else ""]
	return t
