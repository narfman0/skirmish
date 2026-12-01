## Every Turf event in words, with its dice, and what the screen should show while it plays
## back (TTPack.describe): a log line, a dice strip, a cue (a walk, a shot, a clash, a fall,
## a fighter removed, a banner), words rising off fighters, and health as it changes.
## Colours are names the client paints (side0..side3, good, bad, warn, dim, accent).
class_name TurfText
extends RefCounted

const MOVE_WORDS := {"move": "moves", "run": "runs", "crawl": "crawls", "fade": "fades back", "charge": "charges in",
	"close_in": "closes in", "break_away": "breaks away", "flee": "flees"}

static func _r(b: TTBattle) -> TurfRules:
	return b.rules as TurfRules

static func _who(b: TTBattle, id: Variant, name: Variant = null) -> String:
	var f := TurfRules.fighter_by_id(b, int(id)) if id != null else null
	var n := str(name) if name != null else (f.name if f != null else "?")
	if f == null:
		return "[b]%s[/b]" % n
	return "[color=side%d][b]%s[/b][/color]" % [f.side, n]

static func _gang(b: TTBattle, s: int) -> String:
	var names := TurfView.side_names(b)
	return "[color=side%d][b]%s[/b][/color]" % [s, names[s] if s >= 0 and s < names.size() else "?"]

static func _w(b: TTBattle, id: Variant) -> String:
	return str(_r(b).data.weapon(str(id)).get("name", str(id).capitalize()))

## One die in the strip: 6s green, 1s red.
static func die(r: int, need: int = 0) -> String:
	var c := "good" if r == 6 or (need > 0 and r >= need) else ("bad" if r == 1 else "")
	if need > 0 and r < need and r != 1:
		c = "dim"
	return "[color=%s]%d[/color]" % [c, r] if c != "" else str(r)

static func dice_list(rolls: Array, need: int = 0) -> String:
	return " ".join(rolls.map(func(x): return die(int(x), need)))

static func _test(roll: Variant, need: Variant) -> String:
	return "%s (needs %d+)" % [die(int(roll), int(need)), int(need)]

## {"line", "dice", "cue", "floats", "hp", "wait"}.
static func describe(b: TTBattle, ev: Dictionary) -> Dictionary:
	var t := str(ev.get("type", ""))
	var out := {"line": "", "dice": "", "cue": {}, "floats": [], "wait": 0.0}
	var u: Variant = ev.get("unit")
	var me := _who(b, u, ev.get("name")) if u != null else ""
	match t:
		"roll_off":
			var rolls: Dictionary = ev.get("rolls", {})
			var bits: Array = []
			for s in rolls:
				bits.append("%s %s" % [_gang(b, int(s)), dice_list(rolls[s])])
			out.line = "Roll-off for %s: %s; %s first." % [str(ev.get("for", "")), ", ".join(bits), _gang(b, int(ev.winner))]
		"priority":
			var rolls: Dictionary = ev.get("rolls", {})
			var bonus: Dictionary = ev.get("bonus", {})
			var bits: Array = []
			for s in rolls:
				var bn := int(bonus.get(s, 0))
				bits.append("%s %s%s" % [_gang(b, int(s)), dice_list(rolls[s]), (" +%d" % bn) if bn > 0 else ""])
			out.line = "Priority: %s. %s goes first." % [", ".join(bits), _gang(b, int(ev.first))]
			out.cue = {"kind": "banner", "text": "%s goes first" % TurfView.side_names(b)[int(ev.first)], "side": int(ev.first)}
			out.wait = 0.9
		"round":
			out.line = "[b]Round %d[/b]" % int(ev.get("round", 0))
			out.cue = {"kind": "round", "round": int(ev.get("round", 0))}
			out.wait = 1.2
		"deploy", "enter":
			out.line = "%s %s." % [me, "is placed" if t == "deploy" else "comes on at the table edge"]
			out.cue = {"kind": "place", "unit": int(u)}
		"set_aside":
			out.line = "%s is held back to lurk." % me
		"move":
			var kind := str(ev.get("kind", "move"))
			var climb := ""
			var dz := float(ev.get("to_z", 0.0)) - float(ev.get("from_z", 0.0))
			if dz > 0.4:
				climb = ", up %s\"" % TurfOrders._n(snappedf(dz, 0.5))
			elif dz < -0.4:
				climb = ", down %s\"" % TurfOrders._n(snappedf(-dz, 0.5))
			out.line = "%s %s %.1f\"%s." % [me, MOVE_WORDS.get(kind, "moves"), float(ev.get("inches", 0.0)), climb]
			out.cue = {"kind": "walk", "unit": int(u), "path": _path(ev)}
		"jump":
			var what := "a %.1f\" gap" % float(ev.length) if str(ev.kind) == "gap" else "down %s\"" % TurfOrders._n(snappedf(float(ev.length), 0.5))
			out.line = "%s jumps %s: %s, %s." % [me, what, _test(ev.roll, ev.need), "made" if ev.made else "[color=bad]misses[/color]"]
			out.dice = "Jump %s" % _test(ev.roll, ev.need)
			out.floats.append([int(u), "jump %s" % ("made" if ev.made else "missed"), "good" if ev.made else "bad"])
		"fall":
			var fdmg := int(ev.get("damage", 1))
			out.line = "%s falls %s\" (a Punch %d hit%s, no armour)." % [me, TurfOrders._n(snappedf(float(ev.height), 0.5)), int(ev.punch),
				(", Damage %d" % fdmg) if fdmg > 1 else ""]
			out.cue = {"kind": "drop", "unit": int(u), "at": ev.get("at"), "z": float(ev.get("z", 0.0))}
			out.floats.append([int(u), "falls!", "bad"])
		"hazard":
			out.line = "%s ends in a hazard: a Punch 3 hit." % me
			out.floats.append([int(u), "hazard", "warn"])
		"shoot":
			out = _shot(b, ev, out)
		"duck":
			out.line = "%s hits the dirt: %s, %d %s still %s." % [me, dice_list(ev.get("rolls", []), TurfRules.DUCK_ON), int(ev.kept), "hit" if int(ev.kept) == 1 else "hits", "lands" if int(ev.kept) == 1 else "land"]
			out.dice = "Hit the dirt (5+ shrugs off) %s" % dice_list(ev.get("rolls", []), TurfRules.DUCK_ON)
			out.floats.append([int(u), "hits the dirt", "warn"])
			out.cue = {"kind": "pose", "unit": int(u), "pose": "cower"}
		"charge":
			out.line = "%s charges %s%s." % [me, _who(b, ev.target, ev.get("target_name")), " from where it can't be seen" if bool(ev.get("unseen", false)) else ""]
			out.floats.append([int(u), "Charge!", "warn"])
			out.wait = 0.3
		"snap_shot":
			out.line = "%s snap shoots at the charger with the %s." % [me, _w(b, ev.weapon)]
			out.floats.append([int(u), "snap shot", "warn"])
		"charge_failed":
			out.line = "%s's charge [color=bad]fails[/color]." % me
			out.floats.append([int(u), "charge fails", "bad"])
		"fight":
			out = _fight(b, ev, out)
		"door":
			var opened := bool(ev.get("open", false))
			if me != "":
				out.line = "%s %s a door (2\")." % [me, "opens" if opened else "shuts"]
			else:
				out.line = "A door %s." % ("opens" if opened else "shuts")
			out.cue = {"kind": "door", "door": str(ev.get("door", "")), "open": opened}
		"shove":
			out.line = "%s is shoved back%s." % [me, " [color=bad]over the edge[/color]" if bool(ev.get("over_edge", false)) else ""]
			out.cue = {"kind": "drop", "unit": int(u), "at": ev.get("to"), "z": -1.0}
		"break_away":
			out.line = "%s tries to break away." % me
		"break_roll":
			if bool(ev.get("free", false)):
				out.line = "%s slips free." % me
			else:
				out.line = "%s breaks away: %s, %s." % [me, _test(ev.roll, ev.need), "away" if ev.away else "[color=bad]held[/color]"]
				out.dice = "Break away %s" % _test(ev.roll, ev.need)
			out.floats.append([int(u), "away" if ev.away else "held", "good" if ev.away else "bad"])
		"damage":
			out.line = "%s loses %d Health (%d left)." % [me, int(ev.damage), int(ev.health)]
			out.floats.append([int(u), "-%d Health" % int(ev.damage), "bad"])
			out["hp"] = {str(int(u)): [int(ev.health)]}
		"trauma":
			var res := str(ev.result)
			var col: String = {"battered": "warn", "down": "bad", "out": "bad"}.get(res, "")
			out.line = "%s rolls trauma dice %s: [color=%s][b]%s[/b][/color]%s." % [me, dice_list(ev.get("rolls", [])), col, res.capitalize(),
				(" (Stubborn %s)" % die(int(ev.stubborn_roll), TurfRules.STUBBORN_ON)) if ev.has("stubborn_roll") else ""]
			out.dice = "Trauma %s → %s" % [dice_list(ev.get("rolls", [])), res.capitalize()]
			out.floats.append([int(u), res.capitalize(), col])
			out["hp"] = {str(int(u)): [0]}
		"down":
			out.line = "%s goes [color=bad]Down[/color]." % me
			out.cue = {"kind": "pose", "unit": int(u), "pose": "down"}
			out.wait = 0.4
		"out":
			out.line = "%s is [color=bad][b]Out[/b][/color]%s." % [me, (" (%s)" % _who(b, ev.by)) if int(ev.get("by", 0)) != 0 else ""]
			out.cue = {"kind": "remove", "unit": int(u)}
			out.wait = 0.8
		"crack":
			out.line = "%s sees a friend fall: Nerve %s, %s." % [me, _test(ev.roll, ev.need), "[color=warn]Rattled[/color]" if ev.rattled else "holds"]
			out.dice = "Nerve %s" % _test(ev.roll, ev.need)
			if ev.rattled:
				out.floats.append([int(u), "Rattled", "warn"])
		"steady":
			out.line = "%s steadies: Nerve %s, %s." % [me, _test(ev.roll, ev.need), "stands up for free" if ev.free else "stands up for one action"]
			out.dice = "Steady %s" % _test(ev.roll, ev.need)
			out.cue = {"kind": "pose", "unit": int(u), "pose": "stand"}
		"rally":
			out.line = "%s rallies: Nerve %s, %s." % [me, _test(ev.roll, ev.need), "steady again" if ev.rallied else "[color=bad]flees[/color]"]
			out.dice = "Rally %s" % _test(ev.roll, ev.need)
			out.floats.append([int(u), "rallies" if ev.rallied else "flees", "good" if ev.rallied else "bad"])
		"flee":
			out.line = "%s flees." % me
		"shout":
			out.line = "%s shouts at %s: Nerve %s, %s." % [me, _who(b, ev.target, ev.get("target_name")), _test(ev.roll, ev.need), "steady again" if ev.rallied else "no good"]
			out.dice = "Nerve %s" % _test(ev.roll, ev.need)
		"tonic":
			out.line = "%s takes a Tonic: no longer Pinned or Rattled." % me
			out.cue = {"kind": "pose", "unit": int(u), "pose": "stand"}
		"call":
			var who: Array = (ev.get("fighters", []) as Array).map(func(x): return _who(b, x))
			out.line = "%s calls %s into the turn." % [me, " and ".join(who)]
			out.floats.append([int(u), "Call!", "accent"])
		"reload":
			out.line = "%s reloads the %s." % [me, _w(b, ev.weapon)]
		"work":
			var did := str(ev.get("did", "worked"))
			var words := {"picked_up": "picks up a crate", "banked": "banks a crate", "wrecked": "wrecks a cache", "worked": "works on a cache (%d of 2)" % int(ev.get("work", 1))}
			out.line = "%s %s." % [me, words.get(did, did)]
			out.floats.append([int(u), did.replace("_", " "), "accent"])
			out.cue = {"kind": "objectives"}
		"drop":
			out.line = "%s drops a crate." % me
			out.cue = {"kind": "objectives"}
		"escape":
			out.line = "%s [color=good]escapes[/color] off the table." % me
			out.cue = {"kind": "remove", "unit": int(u)}
		"tend":
			out.line = "%s tends %s, who gets up%s." % [me, _who(b, ev.target, ev.get("target_name")), " (Medkit: 1 Health)" if bool(ev.get("medkit", false)) else " Battered"]
			out.cue = {"kind": "pose", "unit": int(ev.target), "pose": "stand"}
		"finish":
			out.line = "%s finishes %s." % [me, _who(b, ev.target, ev.get("target_name"))]
		"pull_together":
			out.line = "%s tries to pull together: %s, %s." % [me, _test(ev.roll, ev.need), "gets up Battered" if ev.up else "stays Down"]
			out.dice = "Pull together %s" % _test(ev.roll, ev.need)
			if ev.up:
				out.cue = {"kind": "pose", "unit": int(u), "pose": "stand"}
		"burn":
			var hit: Dictionary = ev.get("hit", {})
			out.line = "%s burns (%s); fire %s." % [me, _hurt_words(hit), "goes out" if ev.put_out else "keeps burning"]
			out.dice = "Burn %s · put out %s" % [_hurt_dice(hit), _test(ev.roll, TurfRules.PUT_OUT_ON)]
			out.floats.append([int(u), "burning", "bad"])
		"activation_end":
			out.line = ""
		"bleed":
			out.line = "%s bleeds: %s%s." % [me, die(int(ev.roll)), ", [color=bad]Out[/color]" if ev.out else ", holds on"]
			out.dice = "Bleed %s" % die(int(ev.roll))
		"hold_test":
			var s := int(ev.side)
			if bool(ev.get("auto", false)):
				out.line = "%s has nobody standing: it quits." % _gang(b, s)
			else:
				out.line = "%s hold test (%d of %d lost): %s tests Nerve %s, %s." % [_gang(b, s), int(ev.lost), int(ev.crew), _who(b, ev.unit, ev.get("name")), _test(ev.roll, ev.need), "[color=good]holds[/color]" if ev.held else "[color=bad]breaks[/color]"]
				out.dice = "Hold test %s" % _test(ev.roll, ev.need)
		"quit":
			out.line = "%s [color=bad]quits the battle[/color] (%s)." % [_gang(b, int(ev.side)), str(ev.get("why", ""))]
			out.cue = {"kind": "banner", "text": "%s quit" % TurfView.side_names(b)[int(ev.side)], "side": int(ev.side), "remove_side": int(ev.side)}
			out.wait = 1.0
		"score":
			var who := int(ev.get("scored", -1))
			out.line = "Hold the ground: %s." % ("%s scores" % _gang(b, who) if who >= 0 else "nobody scores")
			if who >= 0:
				out.cue = {"kind": "banner", "text": "%s scores" % TurfView.side_names(b)[who], "side": who}
		"arrival":
			out.line = "%s %s: %s." % [me, "arrives" if ev.arrives else "is still on the way", _test(ev.roll, ev.need)]
			out.dice = "Arrival %s" % _test(ev.roll, ev.need)
		"battle_end":
			var w := int(ev.get("winner", -1))
			out.line = "[b]The battle is over[/b]: %s%s." % ["%s win" % _gang(b, w) if w >= 0 else "a draw", (" (%s)" % str(ev.why)) if str(ev.get("why", "")) != "" else ""]
			out.wait = 0.8
		"refused":
			out.line = "[color=warn]%s: %s refused (%s)[/color]" % [str(ev.get("name", "")), str(ev.get("action", "")), str(ev.get("why", ""))]
		"round_end":
			out.line = ""
		_:
			out.line = "%s %s" % [me, t] if me != "" else t
	return out

static func _path(ev: Dictionary) -> Array:
	var p: Array = ev.get("path", [])
	var hs: Array = ev.get("heights", [])
	var out: Array = []
	for i in p.size():
		var v: Variant = p[i]
		var x: float
		var y: float
		if v is Vector2:
			x = v.x
			y = v.y
		else:
			x = float(v[0])
			y = float(v[1])
		out.append([x, y, float(hs[i]) if i < hs.size() else 0.0])
	return out

static func _hurt_words(h: Dictionary) -> String:
	if h.is_empty():
		return "no effect"
	if not bool(h.get("hurt", false)):
		return "not hurt"
	if bool(h.get("saved", false)):
		return "saved by armour"
	var t := "%d damage" % int(h.get("damage", 0))
	if h.has("trauma"):
		t += ", %s" % str(h.trauma).capitalize()
	return t

static func _hurt_dice(h: Dictionary) -> String:
	if h.is_empty():
		return ""
	var t := "hurt %s" % _test(h.hurt_roll, h.hurt_need)
	if h.has("armour_roll"):
		t += " armour %s" % _test(h.armour_roll, h.armour_need)
	return t

static func _results(b: TTBattle, results: Array) -> Array:
	var bits: Array = []
	for h in results:
		bits.append(_hurt_words(h))
	return bits

static func _mods(mods: Dictionary) -> String:
	var w := TurfOrders._mods_words(mods)
	return (" [color=dim](%s)[/color]" % w) if w != "" else ""

static func _shot(b: TTBattle, ev: Dictionary, out: Dictionary) -> Dictionary:
	var me := _who(b, ev.unit, ev.get("name"))
	var tg := _who(b, ev.target, ev.get("target_name"))
	var n := int(ev.need)
	var hits := int(ev.hits)
	var line := "%s %s %s with the %s at %.1f\": hit %d+%s %s, %d %s" % [me, "snap shoots" if bool(ev.get("snap", false)) else "shoots", tg, _w(b, ev.weapon), float(ev.get("range", 0.0)), n,
		_mods(ev.get("mods", {})), dice_list(ev.get("rolls", []), n), hits, "hit" if hits == 1 else "hits"]
	var res: Array = _results(b, ev.get("results", []))
	if not res.is_empty():
		line += " — " + "; ".join(res)
	if ev.has("spread"):
		var sp: Array = []
		for o in ev.spread:
			sp.append("%s %s" % [_who(b, o.unit, o.get("name")), ("hit: " + _hurt_words(o.get("result", {}))) if o.hit else "missed"])
		if not sp.is_empty():
			line += "; spread: " + ", ".join(sp)
	if ev.has("ignite"):
		for f in ev.ignite:
			if f.caught:
				line += "; %s catches fire" % _who(b, f.unit)
	if bool(ev.get("jammed", false)):
		line += "; [color=warn]the %s jams[/color] (%s)" % [_w(b, ev.weapon), die(int(ev.jam_roll))]
	out.line = line + "."
	var strip := "%s hit %d+  %s" % [_w(b, ev.weapon), n, dice_list(ev.get("rolls", []), n)]
	for h in ev.get("results", []):
		strip += "  · " + _hurt_dice(h)
	if ev.has("duck_rolls"):
		strip += "  · ducked %s" % dice_list(ev.duck_rolls, TurfRules.DUCK_ON)
	out.dice = strip
	out.cue = {"kind": "shot", "unit": int(ev.unit), "target": int(ev.target), "hit": hits > 0}
	out.floats.append([int(ev.target), ("%d %s" % [hits, "hit" if hits == 1 else "hits"]) if hits > 0 else "miss", "bad" if hits > 0 else "dim"])
	out.wait = 1.1
	return out

static func _fight(b: TTBattle, ev: Dictionary, out: Dictionary) -> Dictionary:
	var me := _who(b, ev.unit, ev.get("name"))
	var tg := _who(b, ev.target, ev.get("target_name"))
	var n := int(ev.need)
	var all: Array = []
	for rs in ev.get("rolls", []):
		all.append_array(rs)
	var ws: Array = (ev.get("weapons", []) as Array).map(func(x): return _w(b, x))
	var kind := "free strike" if bool(ev.get("free", false)) else ("charge" if bool(ev.get("charge", false)) else "fight")
	var hits := int(ev.hits)
	var line := "%s %s %s (%s): hit %d+%s %s, %d %s" % [me, {"free strike": "strikes at", "charge": "slams into", "fight": "fights"}[kind], tg, ", ".join(ws), n, _mods(ev.get("mods", {})), dice_list(all, n), hits, "hit" if hits == 1 else "hits"]
	var g: Array = ev.get("guarded", [])
	if not g.is_empty():
		line += " (Guard cancels %s)" % dice_list(g)
	var res := _results(b, ev.get("results", []))
	if not res.is_empty():
		line += " — " + "; ".join(res)
	out.line = line + "."
	var strip := "Fight hit %d+  %s" % [n, dice_list(all, n)]
	for h in ev.get("results", []):
		strip += "  · " + _hurt_dice(h)
	out.dice = strip
	out.cue = {"kind": "clash", "unit": int(ev.unit), "target": int(ev.target), "hit": hits > 0}
	out.floats.append([int(ev.target), ("%d %s" % [hits, "hit" if hits == 1 else "hits"]) if hits > 0 else "no hits", "bad" if hits > 0 else "dim"])
	out.wait = 1.1
	return out
