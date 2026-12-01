## What a screen offers a Turf fighter, through the neutral door (TTPack.orders, preview,
## targets, move_range): every action the fighter could take now with its size, whether it
## can, why not, and what it needs (a spot, a target, a weapon, friends to call); and for an
## action not yet complete, what it would do: the way a move goes with its climbs and jumps,
## and for an attack the chance at each step of the chain (hit, hurt, armour, damage), read
## from the same numbers the rules roll against (TurfRules.shot_need, fight_need,
## hurt_need, armour_need).
class_name TurfOrders
extends RefCounted

## The order bar's order, grouped by size.
const SHOWN := ["move", "shoot", "close_in", "fight", "finish", "reload", "work", "call", "crawl", "enter",
	"run", "aim", "open_fire", "charge", "break_away", "tend", "pull_together",
	"steady", "rally", "shout", "tonic", "fade", "end"]
## What a click picks when no order is: the first that fits.
const PREFER := {"enemy": ["finish", "fight", "shoot", "aim", "open_fire", "charge", "close_in"],
	"friend": ["tend", "shout"], "ground": ["move", "run", "crawl", "fade", "break_away", "enter"]}
const NAMES := {"move": "Move", "run": "Run", "shoot": "Shoot", "aim": "Aim", "open_fire": "Open fire",
	"charge": "Charge", "close_in": "Close in", "fight": "Fight", "break_away": "Break away", "finish": "Finish",
	"reload": "Reload", "work": "Work", "tend": "Tend", "call": "Call", "enter": "Enter", "steady": "Steady",
	"rally": "Rally", "shout": "Shout", "tonic": "Tonic", "fade": "Fade", "crawl": "Crawl",
	"pull_together": "Pull together", "end": "End"}
const WHAT := {"move": "Move up to %s\".", "run": "Move up to %s\" (both actions).", "shoot": "Fire one ranged weapon that is not Cumbersome.",
	"aim": "Fire one ranged weapon with +%d to hit (both actions).", "open_fire": "Fire every ranged weapon carried, at one target or several (both actions).",
	"charge": "Up to %s\" into contact, then Fight with one extra hit die (both actions). The target may Snap shot first.",
	"close_in": "Up to 2\" into base contact with an enemy.", "fight": "Strike an enemy in base contact with hand weapons.",
	"break_away": "Free strikes from every enemy in contact, then a %d+ to get away up to %s\" (both actions).",
	"finish": "An enemy who is Down and in base contact goes Out.", "reload": "A jammed weapon is ready again.",
	"work": "Act on the objective in contact: %s.", "tend": "A Down friend in contact gets up (both actions).",
	"call": "Bring up to %d friends within %d\" into this turn: they activate next.", "enter": "Come on touching the gang's own table edge.",
	"steady": "A Nerve test: pass, stand up for free; fail, stand up for one action.",
	"rally": "A Nerve test: pass, no longer Rattled; fail, flee.", "shout": "A Rattled friend within 6\" takes a Nerve test.",
	"tonic": "Once a battle: stop being Pinned and Rattled.", "fade": "After shooting, move up to 2\".",
	"crawl": "A Down fighter moves up to 2\".", "pull_together": "A %d+ test: pass, get up Battered (both actions).",
	"end": "End this fighter's activation now."}
const MOD_WORDS := {"range": "range", "aim": "aim", "high": "high ground", "cover": "cover", "battered": "battered",
	"snap": "snap shot", "weakness": "spot weakness", "gang": "ganging up", "pinned": "target pinned",
	"blindside": "blindside", "wild": "wild swings"}

static func _r(b: TTBattle) -> TurfRules:
	return b.rules as TurfRules

static func _f(b: TTBattle, id: int) -> TurfFighter:
	return TurfRules.fighter_by_id(b, id)

## Why this fighter can't be ordered at all now, or "".
static func can_order(b: TTBattle, u: TurfFighter) -> String:
	if b.over:
		return "the battle is over"
	if b.round_no == 0 or not TurfDeploy.done(b):
		return "the battle has not begun"
	if u.side != b.active_side:
		return "it is another gang's turn"
	if u.removed:
		return "%s is out of the battle" % u.name
	if u.activated:
		return "%s has already activated this round" % u.name
	if not _r(b).is_ready(b, u):
		return "%s can't activate now" % u.name
	return _r(b).gate(b, u, "end")

static func orders(b: TTBattle, unit: int) -> Dictionary:
	var u := _f(b, unit)
	if u == null:
		return {}
	var why := can_order(b, u)
	if why != "":
		return {"unit": unit, "text": why, "orders": [], "why": why}
	var r := _r(b)
	var out: Array = []
	for a in SHOWN:
		if not _relevant(b, u, a):
			continue
		out.append(_order(b, u, a))
	return {"unit": unit, "text": status(b, u), "orders": out, "prefer": PREFER}

## What the fighter has left this activation, and what it must do first, in words.
static func status(b: TTBattle, u: TurfFighter) -> String:
	var left := u.actions if u.acting else TurfRules.ACTIONS
	var t := "[b]%s[/b]: " % u.name
	if left >= 2:
		t += "two actions (two quick ones, or one big one)"
	elif left == 1:
		t += "one action left (a quick one)"
	else:
		t += "no actions left (free ones only)"
	if u.is_down():
		t += ". [color=bad]Down[/color]: Crawl, Pull together or End."
	elif u.pinned:
		t += ". [color=warn]Pinned[/color]: Steady first."
	elif u.rattled:
		t += ". [color=warn]Rattled[/color]: Rally first."
	elif r_locked(b, u):
		t += ". [color=warn]Locked[/color] in a fight: Fight, Break away or Finish."
	elif not u.deployed and u.arriving:
		t += ". Arriving: Enter at the gang's edge first."
	if u.called:
		t += " Called by a leader."
	return t + "."

static func r_locked(b: TTBattle, u: TurfFighter) -> bool:
	return u.deployed and _r(b).is_locked(b, u)

## Is the order worth a button for this fighter now?
static func _relevant(b: TTBattle, u: TurfFighter, a: String) -> bool:
	var r := _r(b)
	if not u.deployed:
		return a in ["enter", "end"]
	if a == "enter":
		return false
	if u.is_down():
		return a in TurfRules.DOWN_OK
	if a in ["crawl", "pull_together"]:
		return false
	match a:
		"steady":
			return u.pinned
		"rally":
			return u.rattled
		"tonic":
			return u.has_gear("tonic") and not u.once.has("tonic")
		"fade":
			return u.has_skill("fade")
		"call", "shout":
			return u.role in ["boss", "second"] and not (a == "call" and u.called)
		"reload":
			return not jammed(u).is_empty()
		"work":
			return not TurfScenario.objectives(b).is_empty()
		"break_away", "fight":
			return r.is_locked(b, u)
		"finish":
			for e in r.enemies_of(b, u):
				if e.is_down() and r.in_contact(b, u, e):
					return true
			return false
		"tend":
			for f in r.friends_of(b, u):
				if f.is_down() and r.in_contact(b, u, f):
					return true
			return false
		"shoot", "aim", "open_fire":
			return not ranged(b, u, a).is_empty()
	return true

static func jammed(u: TurfFighter) -> Array:
	var out: Array = []
	for we in u.weapons:
		if bool(we.jammed):
			out.append(we.id)
	return out

## Ranged weapons the fighter could fire with this order: [{"id", "name", "ok", "why"}].
static func ranged(b: TTBattle, u: TurfFighter, action: String) -> Array:
	var r := _r(b)
	var out: Array = []
	for we in u.weapons:
		var w := r.data.weapon(we.id)
		if float(w.get("long", 0)) <= 0.0:
			continue
		var why := r.can_fire(b, u, we.id)
		if why == "" and action == "shoot" and bool(w.traits.get("cumbersome", false)):
			why = "Cumbersome: Aim or Open fire"
		out.append({"id": str(we.id), "name": str(w.name), "ok": why == "", "why": why})
	return out

static func _order(b: TTBattle, u: TurfFighter, a: String) -> Dictionary:
	var r := _r(b)
	var o := {"id": a, "name": NAMES[a], "size": TurfRules.SIZES[a], "text": _what(b, u, a), "pin": a == "end"}
	var why := r.gate(b, u, a)
	match a:
		"move", "run", "crawl", "fade", "break_away":
			var reach := r.allowance(u, a) if a not in ["fade", "break_away"] else (TurfRules.FADE if a == "fade" else float(u.move))
			o["dest"] = {"reach": reach, "kind": "move"}
			if why == "" and a == "run" and u.carrying != "":
				why = "can't Run while carrying"
			if why == "" and a == "fade":
				why = "" if u.shots > 0 else "Fade comes after shooting"
		"enter":
			o["dest"] = {"reach": 0.0, "kind": "spot"}
		"shoot", "aim", "open_fire":
			var ws := ranged(b, u, a)
			var usable := ws.filter(func(x): return x.ok)
			if why == "" and u.shots >= r.max_shots(u):
				why = "already shot this activation"
			if why == "" and usable.is_empty():
				why = "no ranged weapon to fire" if ws.is_empty() else str(ws[0].why)
			if a == "open_fire":
				var per: Array = []
				for w in usable:
					per.append({"id": w.id, "name": w.name, "count": 1})
				o["target"] = {"side": "enemy", "per_weapon": per, "max_targets": per.size()}
			else:
				o["weapon"] = {"among": ws, "default": str(usable[0].id) if not usable.is_empty() else ""}
				o["target"] = {"side": "enemy"}
		"charge", "close_in", "fight", "finish":
			o["target"] = {"side": "enemy"}
		"tend", "shout":
			o["target"] = {"side": "friend"}
		"reload":
			var js := jammed(u)
			o["weapon"] = {"among": js.map(func(x): return {"id": x, "name": str(r.data.weapon(x).name), "ok": true, "why": ""}), "default": js[0] if not js.is_empty() else ""}
		"call":
			var among: Array = []
			for f in r.friends_of(b, u):
				if r._check_call(b, u, {"fighters": [f.id]}) == "":
					among.append(f.id)
			o["picks"] = {"among": among, "min": 1, "max": r.call_count(u), "word": "friends to call"}
			if why == "":
				why = r._check_call(b, u, {"fighters": among.slice(0, 1)}) if not among.is_empty() else "no friend in reach to call"
		_:
			if why == "":
				why = r.check(b, u, a, {})
	if why == "" and o.has("target"):
		var cands := targets(b, {"unit": u.id, "action": a, "weapon": (o.get("weapon", {}) as Dictionary).get("default", "")})
		if cands.filter(func(c): return c.ok).is_empty() and not (a in ["shoot", "aim"] and _any_weapon_target(b, u, a)):
			why = "nobody to %s" % NAMES[a].to_lower() if cands.is_empty() else str(cands[0].why)
		o.target["among"] = cands.map(func(c): return c.unit)
	o["ok"] = why == ""
	o["why"] = why
	return o

static func _any_weapon_target(b: TTBattle, u: TurfFighter, a: String) -> bool:
	for w in ranged(b, u, a):
		if not w.ok:
			continue
		for c in targets(b, {"unit": u.id, "action": a, "weapon": w.id}):
			if c.ok:
				return true
	return false

static func _what(b: TTBattle, u: TurfFighter, a: String) -> String:
	var r := _r(b)
	var t: String = WHAT[a]
	match a:
		"move", "run", "charge":
			return t % _n(r.allowance(u, a))
		"aim":
			return t % (1 + (1 if u.has_gear("scope") else 0) + (1 if u.has_skill("steady_aim") else 0))
		"break_away":
			return t % [TurfRules.BREAK_ON, _n(float(u.move))]
		"work":
			return t % _work_words(b)
		"call":
			return t % [r.call_count(u), int(TurfRules.CALL_RANGE_LEADER if u.has_skill("born_leader") else TurfRules.CALL_RANGE)]
		"pull_together":
			return t % (TurfRules.PULL_ON_WIND if u.has_skill("second_wind") else TurfRules.PULL_ON)
	return t

static func _work_words(b: TTBattle) -> String:
	match str(_r(b).scenario(b).get("kind", "")):
		"grab":
			return "pick up a crate, or bank one in the gang's zone"
		"raid":
			return "wreck a cache (two Works)"
	return "the scenario says"

static func _n(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v

# ── Targets ──────────────────────────────────────────────────────────────────

## Every candidate for an order's target: [{"unit", "ok", "why", "short", "tip", "weapons"}].
static func targets(b: TTBattle, cmd: Dictionary) -> Array:
	var u := _f(b, int(cmd.get("unit", 0)))
	if u == null:
		return []
	var r := _r(b)
	var a := str(cmd.get("action", ""))
	var out: Array = []
	match a:
		"shoot", "aim":
			var wid := str(cmd.get("weapon", ""))
			for e in r.enemies_of(b, u):
				var why := r.can_shoot(b, u, wid, e) if wid != "" else "pick a weapon"
				var c := {"unit": e.id, "ok": why == "", "why": why, "weapons": [wid] if why == "" else []}
				if why == "":
					var ch := chain_shot(b, u, wid, e, {"aim": a == "aim"})
					c["short"] = "%s %s" % [_pct(ch.p_any), "to get through"]
					c["tip"] = ch.text
				else:
					c["tip"] = "[color=dim]%s[/color]" % why
				out.append(c)
		"open_fire":
			for e in r.enemies_of(b, u):
				var ws: Array = []
				var tips: Array = []
				var why := ""
				for w in ranged(b, u, a):
					if not w.ok:
						continue
					var wy := r.can_shoot(b, u, w.id, e)
					if wy == "":
						ws.append(w.id)
						tips.append(chain_shot(b, u, w.id, e, {}).text)
					elif why == "":
						why = wy
				out.append({"unit": e.id, "ok": not ws.is_empty(), "why": "" if not ws.is_empty() else why, "weapons": ws,
					"tip": "\n".join(tips) if not tips.is_empty() else "[color=dim]%s[/color]" % why})
		"charge":
			for e in r.enemies_of(b, u):
				var why := r.check(b, u, a, {"target": e})
				var c := {"unit": e.id, "ok": why == "", "why": why}
				if why == "":
					c["tip"] = charge_words(b, u, e)
				else:
					c["tip"] = "[color=dim]%s[/color]" % why
				out.append(c)
		"close_in", "fight", "finish":
			for e in r.enemies_of(b, u):
				var why := r.check(b, u, a, {"target": e})
				if a == "finish" and not e.is_down():
					continue
				if a != "finish" and e.is_down():
					continue
				var c := {"unit": e.id, "ok": why == "", "why": why}
				c["tip"] = (fight_words(b, u, e, {}) if a == "fight" else ("Goes Out." if a == "finish" else "Into base contact; then Fight with the second action.")) if why == "" else "[color=dim]%s[/color]" % why
				out.append(c)
		"tend", "shout":
			for f in r.friends_of(b, u):
				if (a == "tend" and not f.is_down()) or (a == "shout" and not f.rattled):
					continue
				var why := r.check(b, u, a, {"target": f})
				out.append({"unit": f.id, "ok": why == "", "why": why, "tip": ("Gets up." if a == "tend" else "Takes a Nerve test to stop being Rattled.") if why == "" else "[color=dim]%s[/color]" % why})
	return out

# ── The attack chain ─────────────────────────────────────────────────────────

static func _p(need: int) -> float:
	return clampf((7.0 - float(need)) / 6.0, 0.0, 1.0)

static func _pct(p: float) -> String:
	return "%d%%" % int(round(p * 100.0))

static func _mods_words(mods: Dictionary) -> String:
	var bits: Array = []
	for k in mods:
		var v := int(mods[k])
		if v != 0:
			bits.append("%s%d %s" % ["+" if v > 0 else "", v, MOD_WORDS.get(k, k)])
	return ", ".join(bits)

## A shot's chain: {"dice", "hit", "hurt", "armour" (0: none), "damage", "p_die" (one die
## gets through), "p_any" (at least one does), "expected", "text"}.
static func chain_shot(b: TTBattle, u: TurfFighter, wid: String, t: TurfFighter, ctx: Dictionary) -> Dictionary:
	var r := _r(b)
	var w := r.data.weapon(wid)
	var sn := r.shot_need(b, u, wid, t, ctx)
	var dice := int(w.traits.get("rate", 1))
	var hn := r.hurt_need(t, w, u, false)
	var an := r.armour_need(b, t, w, u, false)
	var c := _chain(dice, int(sn.need), hn, an, int(w.get("damage", 1)))
	var head := "[b]%s[/b] at %s, %.1f\" (%s)" % [str(w.name), t.name, float(sn.range), "short" if sn.short else "long"]
	var mw := _mods_words(sn.mods)
	var text := head + "\n" + _chain_text(c, int(sn.need), mw)
	var notes: Array = []
	if str(sn.cover) != "":
		notes.append("in cover" if not sn.mods.has("cover") else "")
	if r.can_react(b, t) and not t.pinned and not r.is_locked(b, t):
		notes.append("may Hit the dirt (each hit shrugged off on a 5+)")
	var rel := int(w.get("rel", 0))
	if rel > 0 and int(w.traits.get("few", 0)) == 0:
		notes.append("a 1 risks a jam (rel %d+)" % rel)
	notes = notes.filter(func(x): return x != "")
	if not notes.is_empty():
		text += "\n[color=dim]%s[/color]" % "; ".join(notes)
	text += "\n" + harm_words(t, c)
	c["text"] = text
	return c

## A Fight's chain with the weapons the fighter would strike with.
static func chain_fight(b: TTBattle, u: TurfFighter, t: TurfFighter, ctx: Dictionary) -> Dictionary:
	var r := _r(b)
	var ws := r.hand_weapons(u, ctx.get("weapons"))
	var fn := r.fight_need(b, u, t, ctx)
	var total := {"dice": 0, "expected": 0.0, "p_none": 1.0, "parts": []}
	for i in ws.size():
		var w := r.data.weapon(ws[i])
		var k := int(w.traits.get("rate", 1))
		if i == 0 and bool(ctx.get("charge", false)):
			k += 1
		if i == 0 and bool(fn.wild):
			k += 1
		var c := _chain(k, int(fn.need), r.hurt_need(t, w, u, true, {"blind": fn.blind}), r.armour_need(b, t, w, u, true), int(w.get("damage", 1)))
		total.dice += k
		total.expected += float(c.expected)
		total.p_none *= 1.0 - float(c.p_any)
		total.parts.append("%s: %d %s, %s" % [str(w.name), k, "die" if k == 1 else "dice", _chain_text(c, int(fn.need), "")])
	var guards := 0
	if not t.pinned:
		for we in t.weapons:
			if bool(r.data.weapon(we.id).traits.get("guard", false)):
				guards += 1
	var mw := _mods_words(fn.mods)
	var text := "[b]Fight[/b] %s: hit %d+%s\n%s" % [t.name, int(fn.need), (" (%s)" % mw) if mw != "" else "", "\n".join(total.parts)]
	if guards > 0:
		text += "\n[color=warn]Guard: cancels the best %s[/color]" % ("hit" if guards == 1 else "%d hits" % guards)
	var out := {"dice": total.dice, "expected": total.expected, "p_any": 1.0 - total.p_none}
	out["text"] = text + "\n" + harm_words(t, out)
	return out

static func _chain(dice: int, hit: int, hurt: int, armour: int, dmg: int) -> Dictionary:
	var p_die := _p(hit) * _p(hurt) * (1.0 - (_p(armour) if armour > 0 else 0.0))
	return {"dice": dice, "hit": hit, "hurt": hurt, "armour": armour, "damage": dmg, "p_die": p_die,
		"p_any": 1.0 - pow(1.0 - p_die, dice), "expected": dice * p_die * dmg}

static func _chain_text(c: Dictionary, hit: int, mods: String) -> String:
	var t := "%d %s · hit %d+ (%s)%s · hurt %d+ (%s)" % [int(c.dice), "die" if int(c.dice) == 1 else "dice", hit, _pct(_p(hit)),
		(" [color=dim]%s[/color]" % mods) if mods != "" else "", int(c.hurt), _pct(_p(int(c.hurt)))]
	t += " · armour %d+ (%s saved)" % [int(c.armour), _pct(_p(int(c.armour)))] if int(c.armour) > 0 else " · no armour roll"
	t += " → %d damage each" % int(c.damage)
	return t

## What getting through would do to the target, in words.
static func harm_words(t: TurfFighter, c: Dictionary) -> String:
	var p := float(c.p_any)
	var line := "[b]%s[/b] gets through" % _pct(p)
	if t.health > 1:
		line += "; %s has %d Health" % [t.name, t.health]
	elif t.health == 1:
		line += "; then trauma dice (%s has 1 Health)" % t.name
	else:
		line += "; straight to trauma dice (%s is at 0 Health)" % t.name
	return line

static func charge_words(b: TTBattle, u: TurfFighter, e: TurfFighter) -> String:
	var r := _r(b)
	var plan := r.charge_plan(b, u, e)
	var t := "[b]Charge[/b] %s: %.1f\" of %s\"" % [e.name, float(plan.get("inches", 0.0)), _n(r.allowance(u, "charge"))]
	if not (plan.get("jumps", []) as Array).is_empty():
		t += " [color=warn](jumps on the way: a miss falls and ends the charge)[/color]"
	var guns := r.snap_weapons(b, e, u)
	if not guns.is_empty():
		t += "\n[color=warn]%s may Snap shot first (%s, -1 to hit); pinned, the charge fails[/color]" % [e.name, ", ".join(guns.map(func(x): return str(r.data.weapon(x).name)))]
	var blind := not b.space.has_los(e, u)
	t += "\n" + chain_fight(b, u, e, {"charge": true, "blind": blind}).text
	return t

static func fight_words(b: TTBattle, u: TurfFighter, e: TurfFighter, ctx: Dictionary) -> String:
	return chain_fight(b, u, e, ctx).text

# ── Previews ─────────────────────────────────────────────────────────────────

## A command not yet complete: with "dest" the way the move goes; with "target" the odds.
static func preview(b: TTBattle, cmd: Dictionary) -> Dictionary:
	var u := _f(b, int(cmd.get("unit", 0)))
	if u == null:
		return {}
	var r := _r(b)
	var a := str(cmd.get("action", "move"))
	if cmd.get("dest") is Array:
		var d: Array = cmd.dest
		var p := Vector2(float(d[0]), float(d[1]))
		var z := float(d[2]) if d.size() > 2 else -1.0
		if a == "enter":
			var why := TurfDeploy.enter_check(b, u, p, z)
			return {"ok": why == "", "why": why, "area": TurfDeploy.zone(b, u.side).get("arrive", [])}
		var reach := r.allowance(u, a) if a not in ["fade", "break_away"] else (TurfRules.FADE if a == "fade" else float(u.move))
		var shut: Array = cmd.get("close", []) if a in ["move", "run"] else []
		var rp: Dictionary = b.space.route_preview(u, p, z, reach - TurfRules.DOOR * shut.size(), r.move_opts(u, {}))
		var plan: Dictionary = rp.plan
		var full: Dictionary = rp.full
		var steps: Array = []
		var warn: Array = []
		for s in full.get("steps", []):
			# A doorway walked through open is no step worth a word.
			if str(s.get("kind", "")) == "door" and not bool(s.get("opens", false)):
				continue
			var st: Dictionary = TTPlain.plain(s, false)
			st["word"] = step_words(u, s)
			steps.append(st)
		# Doors this move could also shut: the move with 2" less, through the door or at it.
		var doors: Array = []
		var one_more: Dictionary = {}
		for dr in b.space.door_list():
			var id := str(dr.id)
			if shut.has(id):
				st_shut(steps, dr)
				continue
			if not (a in ["move", "run"]) or bool(dr.opening):
				continue
			if one_more.is_empty():
				one_more = b.space.plan_move(u, p, reach - TurfRules.DOOR * (shut.size() + 1), r.move_opts(u, {"dest_z": z} if z >= 0.0 else {}, "dest"))
			if r.close_check(b, u, one_more, shut + [id], reach) == "":
				doors.append({"id": id, "at": [dr.at.x, dr.at.y, float(dr.z)], "word": "Shut the door (%d\")" % int(TurfRules.DOOR)})
		if not (plan.get("jumps", []) as Array).is_empty():
			warn.append("each jump is a test: a miss falls and ends the activation")
		if (b.space.traits_at(plan.end, plan.end_z) as Array).has("hazard"):
			warn.append("ends in a hazard: a Punch 3 hit")
		if a == "break_away":
			warn.append("free strikes first, then a %d+ to get away" % TurfRules.BREAK_ON)
		if not shut.is_empty():
			var why: String = r.close_check(b, u, plan, shut, reach)
			if why != "":
				warn.append(why)
		return {"path": _pts(plan.path, plan.heights), "full": _pts(full.path, full.heights), "inches": plan.inches + TurfRules.DOOR * shut.size(),
			"wanted": full.inches + TurfRules.DOOR * shut.size(), "reach": reach, "reached": rp.reached, "end": [plan.end.x, plan.end.y, plan.end_z],
			"steps": steps, "jumps": (plan.get("jumps", []) as Array).size(), "word": "%s %.1f\"" % [NAMES.get(a, a), float(plan.inches) + TurfRules.DOOR * shut.size()],
			"warn": "; ".join(warn), "doors": doors, "close": shut.duplicate()}
	if cmd.has("target"):
		var t := _f(b, int(cmd.target))
		if t == null:
			return {}
		var out := {"ok": true, "why": "", "lines": []}
		match a:
			"shoot", "aim":
				var why := r.can_shoot(b, u, str(cmd.get("weapon", "")), t)
				out.ok = why == ""
				out.why = why
				if why == "":
					out.lines = [chain_shot(b, u, str(cmd.weapon), t, {"aim": a == "aim"}).text]
			"charge":
				var why := r.check(b, u, a, {"target": t})
				out.ok = why == ""
				out.why = why
				if why == "":
					var plan := r.charge_plan(b, u, t)
					out["path"] = _pts(plan.path, plan.heights)
					out.lines = [charge_words(b, u, t)]
			"fight":
				var why := r.check(b, u, a, {"target": t})
				out.ok = why == ""
				out.why = why
				if why == "":
					out.lines = [fight_words(b, u, t, {})]
			_:
				var why := r.check(b, u, a, {"target": t})
				out.ok = why == ""
				out.why = why
		return out
	return {}

## A climb, drop or jump on the way, with what it costs or needs.
static func step_words(u: TurfFighter, s: Dictionary) -> String:
	var h := float(s.get("height", 0.0))
	var easier := (1 if u.has_gear("grip_boots") else 0) + (1 if u.has_skill("sure_feet") else 0)
	match str(s.get("kind", "")):
		"climb":
			# Up is only by a ladder (stairs and ramps are walked, faces are not climbed).
			return "up a ladder %s\" (costs %.1f\")" % [_n(snappedf(h, 0.5)), float(s.get("cost", h))]
		"climb_down":
			return "down a ladder %s\" (costs %.1f\")" % [_n(snappedf(h, 0.5)), float(s.get("cost", h))]
		"jump":
			return "jump down %s\" (needs %d+)" % [_n(snappedf(h, 0.5)), TurfRules.need(ceili(h - 0.01) - 1, easier)]
		"leap":
			return "jump a %.1f\" gap (needs %d+)" % [h, TurfRules.need(ceili(h - 0.01) + 1, easier)]
		"gap":
			return "step over %.1f\"" % h
		"door":
			return "open the door (%d\")" % int(TurfRules.DOOR)
		"shut":
			return "shut the door (%d\")" % int(TurfRules.DOOR)
	return "step down %s\"" % _n(snappedf(h, 0.5))

## A door shut in this move, as a step on the preview.
static func st_shut(steps: Array, d: Dictionary) -> void:
	steps.append({"kind": "shut", "at": [d.at.x, d.at.y], "z": float(d.z), "door": str(d.id), "height": 0.0,
		"cost": TurfRules.DOOR, "word": "shut the door (%d\")" % int(TurfRules.DOOR)})

static func move_range(b: TTBattle, unit: int, action: String) -> Dictionary:
	var u := _f(b, unit)
	if u == null or not u.deployed:
		return {}
	var r := _r(b)
	var reach := r.allowance(u, action) if action not in ["fade", "break_away"] else (TurfRules.FADE if action == "fade" else float(u.move))
	var rr: Dictionary = b.space.reach(u, reach, r.move_opts(u, {}))
	return {"reach": reach, "spots": rr.spots}

static func _pts(p: Array, heights: Array) -> Array:
	var out: Array = []
	for i in p.size():
		var v: Vector2 = p[i]
		out.append([v.x, v.y, float(heights[i]) if i < heights.size() else 0.0])
	return out

# ── Commands from the screen ─────────────────────────────────────────────────

## The screen's neutral command -> a Turf command (params as the rules take them).
static func command(b: TTBattle, cmd: Dictionary) -> Dictionary:
	var params := {}
	if cmd.get("dest") is Array:
		var d: Array = cmd.dest
		var key := "at" if str(cmd.get("action", "")) == "enter" else "dest"
		params[key] = [float(d[0]), float(d[1])]
		if d.size() > 2 and float(d[2]) >= 0.0:
			params[key + "_z"] = float(d[2])
	if cmd.get("target") != null and int(cmd.get("target", 0)) != 0:
		params["target"] = int(cmd.target)
	if str(cmd.get("weapon", "")) != "":
		params["weapon"] = str(cmd.weapon)
	if cmd.get("targets") is Dictionary:
		params["targets"] = (cmd.targets as Dictionary).duplicate()
	if cmd.get("picks") is Array:
		params["fighters"] = (cmd.picks as Array).map(func(x): return int(x))
	if cmd.has("weapons"):
		params["weapons"] = cmd.weapons
	if cmd.get("close") is Array and not (cmd.close as Array).is_empty():
		params["close"] = (cmd.close as Array).map(func(x): return str(x))
	return {"type": "activate", "unit": int(cmd.get("unit", 0)), "action": str(cmd.get("action", "end")), "params": params}
