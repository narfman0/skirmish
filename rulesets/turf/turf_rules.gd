## The Turf rules for one battle (docs/turf_rules.md, sections 3-9): the round with its
## priority roll and end step, every action, movement over levels with jumps and falls,
## the attack chain for shooting and Fights, trauma, nerve and reactions.
##
## One command is one action of one fighter. A fighter's activation runs over several
## commands until its two actions are spent or it ends; the side keeps the turn meanwhile,
## and after a Call until every fighter called has gone.
##
## params, by action (units as TurfFighter, points as Vector2; a point's level "<key>_z"):
##   move, run, crawl, fade        "dest", "dest_z"; "no_jumps"; move and run "close": [door
##                                 ids] (shut as part of the move, 2" each)
##   shoot, aim                    "weapon" (id), "target"
##   open_fire                     "targets": {weapon id: target}, or "target" for all
##   charge, close_in              "target"; charge "weapons" as fight
##   fight                         "target"; "weapons": [ids] (hand weapons; default best)
##   break_away                    "dest", "dest_z"
##   finish, tend, shout           "target"
##   reload                        "weapon" (default the first jammed)
##   work                          "objective" (id; default the one in contact)
##   call                          "fighters": [ids]
##   enter                         "at", "at_z"
##   steady, rally, tonic, pull_together, end   nothing
## Every command may carry "answers" (see TTBattle.ask): the other side's reactions.
class_name TurfRules
extends TTRuleset

const ACTIONS := 2
const RUN_TIMES := 2
const CHARGE_EXTRA := 3.0
const CLOSE_IN := 2.0
const CRAWL := 2.0
const FADE := 2.0
const LONG_LEGS := 2.0
const QUICK_START := 2.0
const FREE_DROP := 2.0
const SURE_DROP := 3.0
const MAX_DROP := 6.0
## A fall longer than this does one more Damage, and one more again past twice it.
const LONG_FALL := 6.0
const FREE_GAP := 1.0
const MAX_GAP := 4.0
## Opening or shutting a door costs this much of a move.
const DOOR := 2.0
## A fighter whose base is within this of a doorway stands at that door.
const AT_DOOR := 1.0
const HIGH_GROUND := 3.0
const CALL_RANGE := 6.0
const CALL_RANGE_LEADER := 9.0
const SHOUT_RANGE := 6.0
const BOSS_RANGE := 6.0
const CRACK := 3.0
const CRACK_BOSS := 6.0
const DARK := 8.0
const UNSEEN := 12.0
const SHIELD_WALL := 2.0
const SAFETY := 3.0
const SAFETY_FRIENDS := 2
const SHOVE := 1.0
const SPREAD_ON := 4
const IGNITE_ON := 4
const DUCK_ON := 5
const PUT_OUT_ON := 4
const BREAK_ON := 3
const BREAK_ON_GRIP := 5
const PULL_ON := 4
const PULL_ON_WIND := 2
const STUBBORN_ON := 5
const BLEED_ON := 1
## A gang takes Hold tests once this share of its crew (rounded up) is Down or Out.
const HOLD_SHARE := 0.5
## Base contact: edge to edge within this.
const CONTACT := 0.05
const HAZARD := {"id": "hazard", "punch": 3, "pierce": 0, "damage": 1, "traits": {}}
const BURN := {"id": "fire", "punch": 3, "pierce": 0, "damage": 1, "traits": {}}

const SIZES := {
	"move": "quick", "run": "big", "shoot": "quick", "aim": "big", "open_fire": "big",
	"charge": "big", "close_in": "quick", "fight": "quick", "break_away": "big", "finish": "quick",
	"reload": "quick", "work": "quick", "tend": "big", "call": "quick", "enter": "quick",
	"steady": "free", "rally": "free", "shout": "free", "tonic": "free", "fade": "free",
	"crawl": "quick", "pull_together": "big", "end": "free",
}
## What a Locked fighter may still do.
const LOCKED_OK: Array[String] = ["fight", "break_away", "finish", "call", "steady", "rally", "shout", "tonic", "end"]
const DOWN_OK: Array[String] = ["crawl", "pull_together", "end"]

var data: TurfData

func _init(d: TurfData = null) -> void:
	data = d if d != null else TurfData.base()

static func fighter_by_id(b: TTBattle, id: int) -> TurfFighter:
	for u in b.units:
		if u.id == id:
			return u
	return null

func fighters(b: TTBattle) -> Array:
	return b.units

## Fighters on the table (deployed, not removed).
func on_table(b: TTBattle) -> Array:
	var out: Array = []
	for u in b.units:
		if u.deployed and not u.removed:
			out.append(u)
	return out

func enemies_of(b: TTBattle, u: TurfFighter) -> Array:
	var out: Array = []
	for o in on_table(b):
		if o.side != u.side:
			out.append(o)
	return out

func friends_of(b: TTBattle, u: TurfFighter) -> Array:
	var out: Array = []
	for o in on_table(b):
		if o.side == u.side and o != u:
			out.append(o)
	return out

func in_contact(b: TTBattle, a: TurfFighter, o: TurfFighter) -> bool:
	return a != o and a.on_table() and o.on_table() and b.space.distance(a, o) <= CONTACT

## Enemies in base contact who are not Down.
func locking(b: TTBattle, u: TurfFighter) -> Array:
	var out: Array = []
	if not u.is_up() or not u.on_table():
		return out
	for o in enemies_of(b, u):
		if o.is_up() and in_contact(b, u, o):
			out.append(o)
	return out

func is_locked(b: TTBattle, u: TurfFighter) -> bool:
	return not locking(b, u).is_empty()

## The number a test needs after modifiers (bonus makes it easier), never better than 2+
## or worse than 6+.
static func need(base: int, bonus: int) -> int:
	return clampi(base - bonus, 2, 6)

func scenario(b: TTBattle) -> Dictionary:
	return b.state.get("scenario", {})

# ── The round ────────────────────────────────────────────────────────────────

func setup(b: TTBattle) -> void:
	if not b.state.has("quit"):
		b.state["quit"] = []
	if not b.state.has("doors"):
		init_doors(b)
	sync_doors(b)
	b.state["current"] = 0
	b.state["called"] = []

func is_ready(_b: TTBattle, u: TTUnit) -> bool:
	var f := u as TurfFighter
	return not f.removed and (f.deployed or f.arriving) and not f.activated and not f.benched

func round_started(b: TTBattle) -> void:
	for u in b.units:
		u.reacted = false
		u.called = false
	b.state["current"] = 0
	b.state["called"] = []

## Sides still in the battle: not quit, with a fighter on the table who is not Down or
## one still to arrive.
func gangs_in(b: TTBattle) -> Array:
	var out: Array = []
	for s in b.sides:
		if (b.state.get("quit", []) as Array).has(s):
			continue
		for u in b.units:
			if u.side == s and not u.benched and ((u.on_table() and u.is_up()) or u.late or u.arriving or u.lurking or (not u.deployed and not u.removed and u.state == "up")):
				out.append(s)
				break
	return out

func up_count(b: TTBattle, side: int) -> int:
	var n := 0
	for u in on_table(b):
		if u.side == side and u.is_up():
			n += 1
	return n

## The priority roll: every gang still in rolls a D6, +1 for the fewest fighters Up, +1 for
## a Planner Up, +1 for a Lookout (first roll of the battle); highest goes first, ties roll
## again.
func first_side(b: TTBattle) -> int:
	var in_now := gangs_in(b)
	if in_now.is_empty():
		return 0
	var fewest := 1 << 30
	var most := -1
	for s in in_now:
		fewest = mini(fewest, up_count(b, s))
		most = maxi(most, up_count(b, s))
	var bonus := {}
	for s in in_now:
		var n := 0
		if up_count(b, s) == fewest and most > fewest:
			n += 1
		for u in on_table(b):
			if u.side == s and u.is_up() and u.has_skill("planner"):
				n += 1
				break
		var once: Dictionary = b.state.get("priority_once", {})
		if once.has(str(s)) and b.round_no == 1:
			n += int(once[str(s)])
		bonus[s] = n
	var rolling: Array = in_now.duplicate()
	var all_rolls := {}
	var guard := 0
	while rolling.size() > 1 and guard < 20:
		guard += 1
		var best := -1
		var top: Array = []
		for s in rolling:
			var r := b.dice.d6()
			if not all_rolls.has(str(s)):
				all_rolls[str(s)] = []
			all_rolls[str(s)].append(r)
			var t: int = r + int(bonus[s])
			if t > best:
				best = t
				top = [s]
			elif t == best:
				top.append(s)
		rolling = top
	var first: int = rolling[0]
	b.record("priority", {"rolls": all_rolls, "bonus": TTPlain.plain(bonus), "first": first})
	return first

func activation_counts(_b: TTBattle, _u: TTUnit, res: Dictionary) -> bool:
	return bool(res.get("done", false))

func keeps_turn(b: TTBattle, _u: TTUnit) -> bool:
	if int(b.state.get("current", 0)) != 0:
		return true
	return not _called_waiting(b).is_empty()

func _called_waiting(b: TTBattle) -> Array:
	var out: Array = []
	for id in b.state.get("called", []):
		var f := fighter_by_id(b, int(id))
		if f != null and is_ready(b, f) and f.side == b.active_side:
			out.append(f)
	return out

func round_ended(b: TTBattle) -> void:
	# 1. Bleeding.
	for u in on_table(b):
		if not u.is_down():
			continue
		var helped := false
		for o in friends_of(b, u):
			if o.is_up() and in_contact(b, u, o):
				helped = true
				break
		if helped:
			continue
		var r := b.dice.d6()
		var out := r <= BLEED_ON
		b.record("bleed", {"unit": u.id, "name": u.name, "roll": r, "out": out})
		if out:
			go_out(b, u, null)
	# 2. Hold tests.
	for s in b.sides:
		if (b.state.quit as Array).has(s) or b.over:
			continue
		hold_test(b, s)
	# 3. The scenario: scoring, victory, late arrivals.
	if not b.over:
		TurfScenario.end_step(b, self)
	# 4. Over?
	if not b.over and not bool(b.state.get("over", false)):
		if gangs_in(b).size() <= 1 or b.round_no >= int(scenario(b).get("rounds", 8)):
			TurfScenario.final(b, self)

func hold_test(b: TTBattle, s: int) -> void:
	var crew := 0
	var lost := 0
	var waiting := false
	for u in b.units:
		if u.side != s or u.benched:
			continue
		crew += 1
		if u.state == "out" or u.is_down():
			lost += 1
		if u.late or u.arriving or u.lurking:
			waiting = true
	if crew == 0:
		return
	var tester: TurfFighter = null
	for u in on_table(b):
		if u.side == s and u.is_up() and u.role == "boss":
			tester = u
	if tester == null:
		for u in on_table(b):
			if u.side == s and u.is_up() and (tester == null or u.nerve < tester.nerve):
				tester = u
	if tester == null:
		if not waiting:
			b.record("hold_test", {"side": s, "lost": lost, "crew": crew, "auto": true, "held": false})
			quit(b, s, "no fighter standing")
		return
	var share := ceili(crew * HOLD_SHARE - 0.001)
	if lost < share:
		return
	var t := nerve_test(b, tester, -(lost - share))
	b.record("hold_test", {"side": s, "lost": lost, "crew": crew, "unit": tester.id, "name": tester.name,
		"roll": t.roll, "need": t.need, "held": t.pass})
	if not t.pass:
		quit(b, s, "lost its nerve")

## A gang leaves the battle: every fighter of it comes off the table.
func quit(b: TTBattle, s: int, why: String) -> void:
	if (b.state.quit as Array).has(s):
		return
	b.state.quit.append(s)
	for u in b.units:
		if u.side != s:
			continue
		if u.carrying != "":
			TurfScenario.drop(b, u)
		if u.on_table() and u.state == "up":
			u.state = "fled"
		u.removed = true
		u.late = false
		u.arriving = false
		u.lurking = false
	b.record("quit", {"side": s, "why": why})

func is_over(b: TTBattle) -> bool:
	return bool(b.state.get("over", false))

func winner(b: TTBattle) -> int:
	return int(b.state.get("winner", -1))

## Ends the battle at once (an instant victory).
func end_battle(b: TTBattle, w: int, why: String) -> void:
	if b.over:
		return
	b.state["over"] = true
	b.state["winner"] = w
	b.state["why"] = why
	b.over = true
	b.record("battle_end", {"winner": w, "why": why})

# ── Saving for questions ─────────────────────────────────────────────────────

func save_state(b: TTBattle) -> Variant:
	var us: Array = []
	for u in b.units:
		us.append(u.to_dict())
	return {"units": us, "state": b.state.duplicate(true)}

func load_state(b: TTBattle, d: Variant) -> void:
	var dd: Dictionary = d
	for i in b.units.size():
		b.units[i].load_dict(dd.units[i])
	b.state = (dd.state as Dictionary).duplicate(true)
	sync_doors(b)

# ── Activations ──────────────────────────────────────────────────────────────

func perform(b: TTBattle, tu: TTUnit, action: String, params: Dictionary) -> Dictionary:
	var u := tu as TurfFighter
	var why := check(b, u, action, params)
	if why != "":
		return {"error": why}
	if not u.acting:
		_start(b, u)
	var size: String = SIZES[action]
	var cost := 0
	if size == "quick":
		cost = 1
	elif size == "big":
		cost = 2
	if action == "reload" and u.has_skill("gun_care") and not u.free_used.has("gun_care"):
		cost = 0
		u.free_used.append("gun_care")
	u.actions -= cost
	if size == "free" and action != "end":
		u.free_used.append(action)
	if action == "call":
		u.free_used.append("call")
	var res := _do(b, u, action, params)
	res["unit"] = u.id
	res["action"] = action
	if u.actions <= 0 or bool(res.get("end", false)) or not u.on_table() or b.over:
		finish_activation(b, u)
		res["done"] = true
	return res

func _start(b: TTBattle, u: TurfFighter) -> void:
	u.acting = true
	u.actions = ACTIONS
	u.shots = 0
	u.free_used = []
	u.lit = false
	b.state["current"] = u.id

## The end of a fighter's activation: fire burns, the turn moves on.
func finish_activation(b: TTBattle, u: TurfFighter) -> void:
	if u.burning and u.on_table() and u.state != "out" and not b.over:
		var hit := wound(b, u, BURN, null, 0, false, {})
		var r := b.dice.d6()
		var out := r >= PUT_OUT_ON
		if out:
			u.burning = false
		b.record("burn", {"unit": u.id, "name": u.name, "hit": hit, "roll": r, "put_out": out})
	u.acting = false
	u.actions = 0
	u.shots = 0
	u.free_used = []
	b.state["current"] = 0
	var called: Array = b.state.get("called", [])
	called.erase(u.id)
	b.record("activation_end", {"unit": u.id, "name": u.name})

## Why this action can't be taken now, or "".
func check(b: TTBattle, u: TurfFighter, action: String, params: Dictionary) -> String:
	var why := gate(b, u, action)
	if why != "":
		return why
	return _check_action(b, u, action, params)

## Why the fighter can't take this kind of action now whatever it is aimed at, or "":
## whose activation it is, actions left, the fighter's state (Down, Pinned, Rattled,
## Locked, off the table). The screen's order bar says this for each order.
func gate(b: TTBattle, u: TurfFighter, action: String) -> String:
	if not SIZES.has(action):
		return "no action called '%s'" % action
	var cur := int(b.state.get("current", 0))
	if cur != 0 and cur != u.id:
		var other := fighter_by_id(b, cur)
		return "%s is in the middle of an activation" % (other.name if other != null else "another fighter")
	if cur == 0:
		var waiting := _called_waiting(b)
		if not waiting.is_empty() and not waiting.has(u):
			return "a fighter who was called must activate first"
	var size: String = SIZES[action]
	var left := u.actions if u.acting else ACTIONS
	if size == "big" and left < ACTIONS:
		return "%s is a big action: it must be the first" % action
	var free_reload := action == "reload" and u.has_skill("gun_care") and not u.free_used.has("gun_care")
	if size == "quick" and left < 1 and not free_reload:
		return "no actions left"
	if size == "free" and action != "end" and u.free_used.has(action):
		return "%s once an activation" % action
	if not u.deployed:
		if not u.arriving:
			return "%s is off the table" % u.name
		if action != "enter" and action != "end":
			return "%s must Enter first" % u.name
	elif action == "enter":
		return "%s is already on the table" % u.name
	if u.is_down():
		if not DOWN_OK.has(action):
			return "a Down fighter can only Crawl or Pull together"
	elif u.state != "up":
		return "%s is out of the battle" % u.name
	elif u.pinned and not action in ["steady", "tonic", "end"]:
		return "%s is Pinned and must Steady first" % u.name
	elif u.rattled and not u.pinned and not action in ["rally", "tonic", "end"]:
		return "%s is Rattled and must Rally first" % u.name
	if u.deployed and u.is_up() and not LOCKED_OK.has(action) and is_locked(b, u):
		return "%s is Locked in a fight" % u.name
	return ""

func _check_action(b: TTBattle, u: TurfFighter, action: String, params: Dictionary) -> String:
	match action:
		"move", "run":
			if action == "run" and u.carrying != "":
				return "can't Run while carrying"
			return _check_move(b, u, params, allowance(u, action))
		"crawl":
			if not (params.get("close", []) as Array).is_empty():
				return "a Down fighter can't shut a door"
			return _check_move(b, u, params, CRAWL)
		"fade":
			if not (params.get("close", []) as Array).is_empty():
				return "only a Move or a Run shuts a door"
			if not u.has_skill("fade"):
				return "only a fighter with Fade"
			if u.shots == 0:
				return "Fade comes after shooting"
			return _check_move(b, u, params, FADE)
		"shoot", "aim":
			if u.shots >= max_shots(u):
				return "already shot this activation"
			var wid := str(params.get("weapon", ""))
			var why := can_fire(b, u, wid)
			if why != "":
				return why
			if action == "shoot" and bool(data.weapon(wid).traits.get("cumbersome", false)):
				return "a Cumbersome weapon needs Aim or Open fire"
			return can_shoot(b, u, wid, params.get("target") as TurfFighter)
		"open_fire":
			if u.shots >= max_shots(u):
				return "already shot this activation"
			var plan := open_fire_plan(b, u, params)
			if plan.is_empty():
				return "nothing to fire at"
			for p in plan:
				var why := can_shoot(b, u, p[0], p[1])
				if why != "":
					return why
			return ""
		"charge":
			var t := params.get("target") as TurfFighter
			var why := _check_target(b, u, t, true)
			if why != "":
				return why
			if not b.space.has_los(u, t):
				return "can't see %s" % t.name
			if not charge_plan(b, u, t, params).get("ok", false):
				return "%s is out of charge reach" % t.name
			return ""
		"close_in":
			var t := params.get("target") as TurfFighter
			var why := _check_target(b, u, t, true)
			if why != "":
				return why
			if in_contact(b, u, t):
				return "already in contact"
			if not b.space.plan_charge(u, t, CLOSE_IN, move_opts(u, params)).get("ok", false):
				return "%s is more than %d\" away" % [t.name, int(CLOSE_IN)]
			return ""
		"fight":
			var t := params.get("target") as TurfFighter
			var why := _check_target(b, u, t, true)
			if why != "":
				return why
			if not in_contact(b, u, t):
				return "%s is not in base contact" % t.name
			if params.has("weapons") and hand_weapons(u, params.get("weapons")).is_empty():
				return "those weapons can't be used together in a Fight"
			return ""
		"break_away":
			var dest: Variant = params.get("dest")
			if not (dest is Vector2):
				return "where to? (dest)"
			var plan := b.space.plan_move(u, dest, float(u.move), move_opts(u, params, "dest"))
			if not _clear_of_enemies(b, u, plan.end, plan.end_z):
				return "that does not get clear of the enemy"
			return ""
		"finish":
			var t := params.get("target") as TurfFighter
			if t == null or t.side == u.side or not t.on_table():
				return "no enemy to finish"
			if not t.is_down():
				return "%s is not Down" % t.name
			if not in_contact(b, u, t):
				return "%s is not in base contact" % t.name
			return ""
		"tend":
			var t := params.get("target") as TurfFighter
			if t == null or t.side != u.side or not t.on_table() or not t.is_down():
				return "no Down friend to tend"
			if not in_contact(b, u, t):
				return "%s is not in base contact" % t.name
			return ""
		"reload":
			if reload_target(u, params).is_empty():
				return "nothing to reload"
			return ""
		"work":
			return TurfScenario.work_check(b, self, u, params)
		"call":
			return _check_call(b, u, params)
		"enter":
			var at: Variant = params.get("at")
			if not (at is Vector2):
				return "where to come on? (at)"
			return TurfDeploy.enter_check(b, u, at, float(params.get("at_z", -1.0)))
		"steady":
			return "" if u.pinned else "%s is not Pinned" % u.name
		"rally":
			return "" if u.rattled else "%s is not Rattled" % u.name
		"shout":
			if not u.role in ["boss", "second"]:
				return "only a Boss or a Second can Shout"
			var t := params.get("target") as TurfFighter
			if t == null or t.side != u.side or not t.on_table() or not t.rattled:
				return "no Rattled friend to shout at"
			if b.space.distance(u, t) > SHOUT_RANGE:
				return "%s is too far to hear" % t.name
			return ""
		"tonic":
			if not u.has_gear("tonic") or u.once.has("tonic"):
				return "no Tonic left"
			return ""
		"pull_together", "end":
			return ""
	return ""

func _check_target(b: TTBattle, u: TurfFighter, t: TurfFighter, not_down: bool) -> String:
	if t == null:
		return "no target"
	if t.side == u.side:
		return "%s is a friend" % t.name
	if not t.on_table():
		return "%s is not on the table" % t.name
	if not_down and t.is_down():
		return "%s is Down (Finish instead)" % t.name
	return ""

func _check_move(b: TTBattle, u: TurfFighter, params: Dictionary, inches: float) -> String:
	var dest: Variant = params.get("dest")
	if not (dest is Vector2):
		return "where to? (dest)"
	var shut: Array = params.get("close", [])
	var plan := b.space.plan_move(u, dest, inches - DOOR * shut.size(), move_opts(u, params, "dest"))
	if not shut.is_empty():
		return close_check(b, u, plan, shut, inches)
	if plan.end.distance_to(u.pos) < 0.01 and absf(float(plan.end_z) - u.elev) < 0.01:
		return "can't move toward there"
	return ""

## Why these doors can't be shut in this move, or "": each must be a door (not an
## opening), open now or opened on the way, and one the fighter goes through or stands at
## when the move starts or ends; each costs DOOR of the move.
func close_check(b: TTBattle, u: TurfFighter, plan: Dictionary, shut: Array, inches: float) -> String:
	if inches - DOOR * shut.size() < -1e-4:
		return "shutting %d door%s takes %d\" of the move" % [shut.size(), "" if shut.size() == 1 else "s", int(DOOR * shut.size())]
	var opens: Array = (plan.get("doors", []) as Array).map(func(d): return str(d.id))
	var known := {}
	for d in b.space.door_list():
		known[str(d.id)] = d
	for id in shut:
		var k := str(id)
		if not known.has(k):
			return "no door called '%s'" % k
		if bool(known[k].opening):
			return "an opening can't be shut"
		if not b.space.door_open(k) and not opens.has(k):
			return "that door is already shut"
		if shut.count(id) > 1:
			return "a door is shut once"
		if not (passes_door(plan, k) or b.space.at_door(k, u.pos, u.elev, AT_DOOR) or b.space.at_door(k, plan.end, plan.end_z, AT_DOOR)):
			return "%s is not at that door" % u.name
	return ""

## Does the move go through this doorway?
static func passes_door(plan: Dictionary, id: String) -> bool:
	for st in plan.get("steps", []):
		if str(st.get("kind", "")) == "door" and str(st.get("door", "")) == id:
			return true
	return false

func _clear_of_enemies(b: TTBattle, u: TurfFighter, at: Vector2, z: float) -> bool:
	for o in enemies_of(b, u):
		if o.is_up() and b.space.distance_if_at(u, at, o, z) <= CONTACT:
			return false
	return true

func _check_call(b: TTBattle, u: TurfFighter, params: Dictionary) -> String:
	if not u.role in ["boss", "second"]:
		return "only a Boss or a Second can Call"
	if u.called:
		return "a fighter who was called can't Call"
	if u.free_used.has("call"):
		return "one Call an activation"
	var ids: Array = params.get("fighters", [])
	var most := call_count(u)
	if ids.is_empty():
		return "call whom? (fighters)"
	if ids.size() > most:
		return "can Call at most %d" % most
	var r := CALL_RANGE_LEADER if u.has_skill("born_leader") else CALL_RANGE
	for id in ids:
		var f := fighter_by_id(b, int(id))
		if f == null or f.side != u.side or f == u:
			return "fighter %s can't be called" % str(id)
		if not f.on_table() or f.activated or f.acting:
			return "%s can't be called now" % f.name
		if f.is_down() or f.rattled or f.state != "up":
			return "%s is in no state to come" % f.name
		if b.space.distance(u, f) > r:
			return "%s is more than %d\" away" % [f.name, int(r)]
	return ""

func call_count(u: TurfFighter) -> int:
	var n := 2 if u.role == "boss" else (1 if u.role == "second" else 0)
	if n > 0 and u.has_skill("born_leader"):
		n += 1
	return n

func max_shots(u: TurfFighter) -> int:
	return 2 if u.has_skill("second_shot") else 1

func allowance(u: TurfFighter, action: String) -> float:
	match action:
		"run":
			return u.move * RUN_TIMES + (LONG_LEGS if u.has_skill("long_legs") else 0.0)
		"charge":
			return u.move + CHARGE_EXTRA + (QUICK_START if u.has_skill("quick_start") else 0.0)
		"close_in":
			return CLOSE_IN
		"crawl":
			return CRAWL
	return float(u.move)

## The numbers a move goes by: free drops, the longest jump down, gaps. Up is by stairs,
## ramps and ladders only: no face is climbed (section 5).
func move_opts(u: TurfFighter, params: Dictionary = {}, key: String = "") -> Dictionary:
	var o := {"free_drop": SURE_DROP if u.has_skill("sure_feet") else FREE_DROP, "max_jump": MAX_DROP,
		"free_gap": FREE_GAP, "max_gap": MAX_GAP, "jumps": not bool(params.get("no_jumps", false)) and not u.is_down(),
		"climb_faces": false}
	# A fighter who is Up opens a shut door on the way, for DOOR of the move.
	if not u.is_down():
		o["door_cost"] = DOOR
	if key != "" and params.has(key + "_z"):
		o["dest_z"] = float(params[key + "_z"])
	return o

func charge_plan(b: TTBattle, u: TurfFighter, t: TurfFighter, params: Dictionary = {}) -> Dictionary:
	return b.space.plan_charge(u, t, allowance(u, "charge"), move_opts(u, params))

# ── Doing it ─────────────────────────────────────────────────────────────────

func _do(b: TTBattle, u: TurfFighter, action: String, params: Dictionary) -> Dictionary:
	match action:
		"move", "run", "crawl", "fade":
			var inches := allowance(u, action) if action != "fade" else FADE
			var shut: Array = params.get("close", []) if action in ["move", "run"] else []
			var plan := b.space.plan_move(u, params.dest, inches - DOOR * shut.size(), move_opts(u, params, "dest"))
			var res := follow(b, u, plan, action)
			if not bool(res.fell) and u.is_up():
				for id in shut:
					set_door(b, u, str(id), false)
			return res
		"shoot", "aim":
			u.shots += 1
			var ev := shoot(b, u, str(params.weapon), params.target, {"aim": action == "aim"})
			return {"shot": ev}
		"open_fire":
			u.shots += 1
			var out: Array = []
			for p in open_fire_plan(b, u, params):
				if not u.is_up():
					break
				if (p[1] as TurfFighter).on_table():
					out.append(shoot(b, u, p[0], p[1], {}))
			return {"shots": out}
		"charge":
			return _charge(b, u, params.target, params)
		"close_in":
			var plan := b.space.plan_charge(u, params.target, CLOSE_IN, move_opts(u, params))
			return follow(b, u, plan, "close_in")
		"fight":
			return {"fight": fight(b, u, params.target, {"weapons": params.get("weapons")})}
		"break_away":
			return break_away(b, u, params.dest, float(params.get("dest_z", -1.0)), params)
		"finish":
			var t: TurfFighter = params.target
			b.record("finish", {"unit": u.id, "name": u.name, "target": t.id, "target_name": t.name})
			go_out(b, t, u)
			return {}
		"tend":
			var t: TurfFighter = params.target
			t.state = "up"
			if u.has_gear("medkit"):
				t.health = 1
				t.battered = false
			else:
				t.health = 0
				t.battered = true
			b.record("tend", {"unit": u.id, "name": u.name, "target": t.id, "target_name": t.name, "medkit": u.has_gear("medkit")})
			return {}
		"reload":
			var w := reload_target(u, params)
			w.jammed = false
			b.record("reload", {"unit": u.id, "name": u.name, "weapon": w.id})
			return {}
		"work":
			return TurfScenario.work(b, self, u, params)
		"call":
			var ids: Array = []
			for id in params.fighters:
				var f := fighter_by_id(b, int(id))
				f.called = true
				ids.append(f.id)
			var called: Array = b.state.get("called", [])
			called.append_array(ids)
			b.state["called"] = called
			b.record("call", {"unit": u.id, "name": u.name, "fighters": ids})
			return {}
		"enter":
			TurfDeploy.enter(b, u, params.at, float(params.get("at_z", -1.0)))
			return {}
		"steady":
			var t := nerve_test(b, u)
			u.pinned = false
			if not t.pass:
				u.actions -= 1
			b.record("steady", {"unit": u.id, "name": u.name, "roll": t.roll, "need": t.need, "free": t.pass})
			return {}
		"rally":
			var t := nerve_test(b, u)
			b.record("rally", {"unit": u.id, "name": u.name, "roll": t.roll, "need": t.need, "rallied": t.pass})
			if t.pass:
				u.rattled = false
				return {}
			flee(b, u)
			return {"end": true}
		"shout":
			var f: TurfFighter = params.target
			var t := nerve_test(b, f)
			if t.pass:
				f.rattled = false
			b.record("shout", {"unit": u.id, "name": u.name, "target": f.id, "target_name": f.name, "roll": t.roll, "need": t.need, "rallied": t.pass})
			return {}
		"tonic":
			u.pinned = false
			u.rattled = false
			u.once.append("tonic")
			b.record("tonic", {"unit": u.id, "name": u.name})
			return {}
		"pull_together":
			var on := PULL_ON_WIND if u.has_skill("second_wind") else PULL_ON
			var r := b.dice.d6()
			var ok := r >= on
			if ok:
				u.state = "up"
				u.battered = true
				u.health = 0
			b.record("pull_together", {"unit": u.id, "name": u.name, "roll": r, "need": on, "up": ok})
			return {}
		"end":
			return {"end": true}
	return {}

## The Damage of a fall of h inches: 1, 2 for more than LONG_FALL, 3 for more than twice it.
static func fall_damage(h: float) -> int:
	return 1 + (1 if h > LONG_FALL + 1e-4 else 0) + (1 if h > LONG_FALL * 2.0 + 1e-4 else 0)

# ── Doors ────────────────────────────────────────────────────────────────────

## Every door's state at the start, as the table sets it: b.state.doors {id: open}.
static func init_doors(b: TTBattle) -> void:
	var st := {}
	for d in b.space.door_list():
		if not bool(d.opening):
			st[str(d.id)] = bool(d.open)
	b.state["doors"] = st

## The space measures with the doors as the battle has them.
static func sync_doors(b: TTBattle) -> void:
	b.space.set_doors(b.state.get("doors", {}))

## Opens or shuts a door (u: who did it, or null) and says so.
static func set_door(b: TTBattle, u: TurfFighter, id: String, open: bool) -> void:
	if not b.state.has("doors"):
		init_doors(b)
	b.state.doors[id] = open
	b.space.set_door(id, open)
	var ev := {"door": id, "open": open}
	if u != null:
		ev["unit"] = u.id
		ev["name"] = u.name
	b.record("door", ev)

## Moves a fighter along a planned move: each jump is tested in turn, a failed one falls.
## Returns {"inches", "fell", "end"}.
func follow(b: TTBattle, u: TurfFighter, plan: Dictionary, kind: String) -> Dictionary:
	var from := u.pos
	var from_z := u.elev
	var doors: Array = plan.get("doors", [])
	for j in plan.get("jumps", []):
		# Doors on the way before this jump are opened as the fighter gets to them.
		while not doors.is_empty() and int(doors[0].get("i", 0)) <= int(j.get("i", 0)):
			set_door(b, u, str(doors.pop_front().id), true)
		var t := jump_test(b, u, j)
		b.record("jump", {"unit": u.id, "name": u.name, "kind": j.kind, "length": j.length, "roll": t.roll, "need": t.need, "made": t.pass})
		if not t.pass:
			b.record("move", {"unit": u.id, "name": u.name, "kind": kind, "from": from, "from_z": from_z,
				"to": j.at, "to_z": j.at_z, "path": plan.path, "heights": plan.heights, "inches": plan.inches})
			b.space.place(u, j.at, j.at_z)
			fall(b, u, j.at, j.bottom, float(j.at_z))
			return {"inches": plan.inches, "fell": true, "end": true}
	for d in doors:
		set_door(b, u, str(d.id), true)
	b.space.place(u, plan.end, plan.end_z)
	b.record("move", {"unit": u.id, "name": u.name, "kind": kind, "from": from, "from_z": from_z, "to": u.pos,
		"to_z": u.elev, "path": plan.path, "heights": plan.heights, "inches": plan.inches})
	if (b.space.traits_at(u.pos, u.elev) as Array).has("hazard") and u.state != "out":
		b.record("hazard", {"unit": u.id, "name": u.name})
		wound(b, u, HAZARD, null, 0, false, {})
	if u.on_table():
		TurfScenario.after_move(b, self, u)
	return {"inches": plan.inches, "fell": false}

## A jump test: down a drop needs (the drop, rounded up) - 1; a gap (the gap, rounded up)
## + 1. Grip boots and Sure feet make it easier.
func jump_test(b: TTBattle, u: TurfFighter, j: Dictionary) -> Dictionary:
	var base := 0
	if str(j.kind) == "gap":
		base = ceili(float(j.length) - 0.01) + 1
	else:
		base = ceili(float(j.length) - 0.01) - 1
	var bonus := (1 if u.has_gear("grip_boots") else 0) + (1 if u.has_skill("sure_feet") else 0)
	var n := need(base, bonus)
	var r := b.dice.d6()
	return {"pass": r >= n, "roll": r, "need": n}

## A fall from an edge at `at` (height from_z) toward `bottom`: lands on the first surface
## below, takes a hit of Punch half the height (rounded up, at least 1) and Damage 1 (2 for
## a fall of more than 6", 3 for more than 12"), no armour roll, and is Pinned if still Up.
func fall(b: TTBattle, u: TurfFighter, at: Vector2, bottom: Vector2, from_z: float) -> void:
	var land := b.space.landing(u, at, bottom, from_z)
	b.space.place(u, land.at, land.z)
	var h := maxf(0.0, from_z - float(land.z))
	var punch := maxi(1, ceili(h / 2.0 - 0.001))
	var dmg := fall_damage(h)
	b.record("fall", {"unit": u.id, "name": u.name, "height": h, "punch": punch, "damage": dmg, "at": u.pos, "z": u.elev})
	wound(b, u, {"id": "fall", "punch": punch, "pierce": 0, "damage": dmg, "traits": {}}, null, 0, false, {"no_armour": true})
	if u.is_up():
		u.pinned = true

## Flee: Break away if Locked, else up to twice Move straight away from the nearest enemy
## in sight (toward the gang's own edge when none is).
func flee(b: TTBattle, u: TurfFighter) -> void:
	if is_locked(b, u):
		var dest := _away_point(b, u, float(u.move))
		break_away(b, u, dest, -1.0, {})
		return
	var dest := _away_point(b, u, u.move * RUN_TIMES)
	var plan := b.space.plan_move(u, dest, u.move * RUN_TIMES, move_opts(u))
	b.record("flee", {"unit": u.id, "name": u.name})
	follow(b, u, plan, "flee")

func _away_point(b: TTBattle, u: TurfFighter, inches: float) -> Vector2:
	var nearest: TurfFighter = null
	var best := INF
	for o in enemies_of(b, u):
		if not o.is_up():
			continue
		var d := b.space.distance(u, o)
		if d < best and (in_contact(b, u, o) or b.space.has_los(u, o)):
			best = d
			nearest = o
	var dir := Vector2.ZERO
	if nearest != null and nearest.pos.distance_to(u.pos) > 0.01:
		dir = (u.pos - nearest.pos).normalized()
	else:
		var home := TurfDeploy.home(b, u.side)
		dir = (home - u.pos).normalized() if home.distance_to(u.pos) > 0.01 else Vector2.ZERO
	var size := b.space.table_size()
	var p := u.pos + dir * inches
	return Vector2(clampf(p.x, 0.5, size.x - 0.5), clampf(p.y, 0.5, size.y - 0.5))

# ── Shooting ─────────────────────────────────────────────────────────────────

## Why the fighter can't fire this weapon at all now, or "".
func can_fire(_b: TTBattle, u: TurfFighter, wid: String) -> String:
	var we := u.weapon_entry(wid)
	if we.is_empty():
		return "%s does not carry '%s'" % [u.name, wid]
	var w := data.weapon(wid)
	if float(w.get("long", 0)) <= 0.0:
		return "%s is not a ranged weapon" % w.name
	if bool(we.jammed):
		return "%s is jammed" % w.name
	var few := int(w.traits.get("few", 0))
	if few > 0 and int(we.used) >= few:
		return "no %s left" % w.name
	return ""

## Why this weapon can't be fired at this target, or "".
func can_shoot(b: TTBattle, u: TurfFighter, wid: String, t: TurfFighter) -> String:
	var why := can_fire(b, u, wid)
	if why != "":
		return why
	why = _check_target(b, u, t, false)
	if why != "":
		return why
	var w := data.weapon(wid)
	var d := b.space.distance(u, t)
	if d > float(w.long) + 1e-4:
		return "%s is out of range (%.1f\")" % [t.name, d]
	if not b.space.has_los(u, t):
		return "can't see %s" % t.name
	for f in friends_of(b, u):
		if f.is_up() and in_contact(b, f, t):
			return "%s is Locked with a friend" % t.name
	if bool(scenario(b).get("dark", false)) and d > DARK and not (t.lit or t.burning) and not u.has_gear("goggles"):
		return "too dark to see %s" % t.name
	if t.has_skill("unseen") and d > UNSEEN and b.space.cover_kind(t, u) != "":
		return "%s can't be picked out from there" % t.name
	return ""

## open_fire's pairs [weapon id, target] from params.
func open_fire_plan(_b: TTBattle, u: TurfFighter, params: Dictionary) -> Array:
	var out: Array = []
	var targets: Dictionary = params.get("targets", {}) if params.get("targets") is Dictionary else {}
	for we in u.weapons:
		var w := data.weapon(we.id)
		if float(w.get("long", 0)) <= 0.0 or bool(we.jammed):
			continue
		var t: Variant = targets.get(we.id, params.get("target"))
		if t is TurfFighter:
			out.append([str(we.id), t])
	return out

## One shooting attack: hit dice, a chance to Hit the dirt, hurt, armour, damage; Spread,
## Ignite, Shove and pinning; reliability. ctx: "aim" (bool), "snap" (bool).
## The hit roll a shot needs: {"need", "mods": {why: change}, "range" (inches), "short",
## "cover" (kind or "")}. ctx: "aim", "snap". The screen's odds read the same numbers.
func shot_need(b: TTBattle, u: TurfFighter, wid: String, t: TurfFighter, ctx: Dictionary) -> Dictionary:
	var w := data.weapon(wid)
	var d := b.space.distance(u, t)
	var short := d <= float(w.short) + 1e-4
	var mods := {}
	mods["range"] = int(w.short_acc) if short else int(w.long_acc)
	if bool(ctx.get("aim", false)):
		mods["aim"] = 1 + (1 if u.has_gear("scope") else 0) + (1 if u.has_skill("steady_aim") else 0)
	if u.elev - t.elev >= HIGH_GROUND - 1e-4:
		mods["high"] = 1
	var cover := b.space.cover_kind(t, u)
	if cover != "" and not u.has_skill("through_the_gap"):
		mods["cover"] = -1
	if u.battered:
		mods["battered"] = -1
	if bool(ctx.get("snap", false)):
		mods["snap"] = -1
	if t.pinned and u.has_skill("spot_weakness"):
		mods["weakness"] = 1
	var bonus := 0
	for k in mods:
		bonus += int(mods[k])
	return {"need": need(u.aim, bonus), "mods": mods, "range": d, "short": short, "cover": cover}

func shoot(b: TTBattle, u: TurfFighter, wid: String, t: TurfFighter, ctx: Dictionary) -> Dictionary:
	var w := data.weapon(wid)
	var we := u.weapon_entry(wid)
	var sn := shot_need(b, u, wid, t, ctx)
	var d: float = sn.range
	var mods: Dictionary = sn.mods
	var cover: String = sn.cover
	var n: int = sn.need
	var rate := int(w.traits.get("rate", 1))
	var rolls := b.dice.roll(rate)
	var hits: Array = []
	for r in rolls:
		if r >= n:
			hits.append(r)
	if int(w.traits.get("few", 0)) > 0:
		we.used = int(we.used) + 1
	var ev := {"unit": u.id, "name": u.name, "target": t.id, "target_name": t.name, "weapon": wid,
		"range": d, "need": n, "mods": mods, "cover": cover, "rolls": rolls, "hits": hits.size(), "snap": bool(ctx.get("snap", false))}
	var was_hit := not hits.is_empty()
	if was_hit and can_react(b, t) and not t.pinned and not is_locked(b, t):
		var key := "duck:%d:%d:%d" % [u.id, t.id, b.events.size()]
		var q := {"kind": "duck", "unit": t.id, "unit_name": t.name, "attacker": u.id, "attacker_name": u.name,
			"weapon": wid, "hits": hits.size()}
		if bool(b.ask(t.side, key, q, false)):
			t.pinned = true
			t.reacted = true
			var dirt := b.dice.roll(hits.size())
			var kept: Array = []
			for i in hits.size():
				if dirt[i] < DUCK_ON:
					kept.append(hits[i])
			ev["duck_rolls"] = dirt
			hits = kept
			b.record("duck", {"unit": t.id, "name": t.name, "rolls": dirt, "kept": kept.size()})
	var results: Array = []
	for h in hits:
		if t.state == "out":
			break
		results.append(wound(b, t, w, u, int(h), false, {}))
	ev["results"] = results
	var victims: Array = [t] if was_hit else []
	var spread := float(w.traits.get("spread", 0.0))
	if was_hit and spread > 0.0:
		var sp: Array = []
		for o in on_table(b):
			if o == t or o == u:
				continue
			if b.space.distance(t, o) <= spread + 1e-4:
				var r := b.dice.d6()
				var hit := r >= SPREAD_ON
				var one := {"unit": o.id, "name": o.name, "roll": r, "hit": hit}
				if hit:
					one["result"] = wound(b, o, w, u, 0, false, {})
					victims.append(o)
				sp.append(one)
		ev["spread"] = sp
	_after_hits(b, u, w, victims, ev)
	_jam(b, u, we, w, rolls, ev)
	if not bool(w.traits.get("quiet", false)):
		u.lit = true
	b.record("shoot", ev)
	return ev

## Ignite, Shove, Stun and pinning for every fighter a shooting attack hit.
func _after_hits(b: TTBattle, u: TurfFighter, w: Dictionary, victims: Array, ev: Dictionary) -> void:
	var fire: Array = []
	for v in victims:
		if bool(w.traits.get("ignite", false)) and v.on_table() and v.state != "out":
			var r := b.dice.d6()
			if r >= IGNITE_ON:
				v.burning = true
			fire.append({"unit": v.id, "roll": r, "caught": r >= IGNITE_ON})
	if not fire.is_empty():
		ev["ignite"] = fire
	for v in victims:
		if v.is_up() and v.on_table():
			v.pinned = true
	if bool(w.traits.get("shove", false)) and not victims.is_empty():
		var t: TurfFighter = victims[0]
		if t.is_up() and t.on_table():
			shove(b, u, t)

func _jam(b: TTBattle, u: TurfFighter, we: Dictionary, w: Dictionary, rolls: Array, ev: Dictionary) -> void:
	var rel := int(w.get("rel", 0))
	if rel <= 0 or int(w.traits.get("few", 0)) > 0 or not rolls.has(1):
		return
	var r := b.dice.d6()
	var t := r + (1 if u.has_gear("ammo_belt") else 0) + (1 if u.has_skill("gun_care") else 0)
	var jammed := t < rel
	if jammed:
		we.jammed = true
	ev["jam_roll"] = r
	ev["jammed"] = jammed

## Pushes a fighter 1" straight away from the attacker; over an edge, a fall.
func shove(b: TTBattle, a: TurfFighter, t: TurfFighter) -> void:
	var dir := t.pos - a.pos
	if dir.length() < 0.001:
		dir = Vector2(0, 1)
	var plan := b.space.plan_move(t, t.pos + dir.normalized() * SHOVE, SHOVE, {"straight": true})
	var from := t.pos
	if not (plan.jumps as Array).is_empty():
		var j: Dictionary = plan.jumps[0]
		b.record("shove", {"unit": t.id, "name": t.name, "from": from, "to": j.at, "over_edge": true})
		b.space.place(t, j.at, j.at_z)
		fall(b, t, j.at, j.bottom, float(j.at_z))
		return
	b.space.place(t, plan.end, plan.end_z)
	b.record("shove", {"unit": t.id, "name": t.name, "from": from, "to": t.pos, "over_edge": false})

## Can this fighter make a reaction now?
func can_react(_b: TTBattle, t: TurfFighter) -> bool:
	return t.is_up() and t.on_table() and not t.rattled and not t.reacted

# ── Fights ───────────────────────────────────────────────────────────────────

## The hand weapons a fighter strikes with: the ids asked for if they fit two hands, else
## the best that do. [{"id", "entry"}]; Fists when nothing else.
func hand_weapons(u: TurfFighter, ask: Variant = null) -> Array:
	var cands: Array = []
	for we in u.weapons:
		var w := data.weapon(we.id)
		var close := bool(w.traits.get("close", false))
		if str(w.cat) != "melee" and not close:
			continue
		if close and (bool(we.jammed) or (int(w.traits.get("few", 0)) > 0 and int(we.used) >= int(w.traits.few))):
			continue
		cands.append(we.id)
	var hands := 1 if u.has_gear("shield") else 2
	if ask is Array and not (ask as Array).is_empty():
		var used := 0
		for id in ask:
			if not cands.has(id) and id != "fists":
				return []
			used += 2 if bool(data.weapon(id).traits.get("two_handed", false)) else 1
		if used > hands:
			return []
		return ask
	var best: Array = []
	var best_v := -1.0
	var combos: Array = []
	for i in cands.size():
		combos.append([cands[i]])
		for j in range(i + 1, cands.size()):
			combos.append([cands[i], cands[j]])
	for c in combos:
		var used := 0
		var v := 0.0
		for id in c:
			var w := data.weapon(id)
			used += 2 if bool(w.traits.get("two_handed", false)) else 1
			v += _strike_value(u, w)
		if used <= hands and v > best_v:
			best_v = v
			best = c
	if best.is_empty():
		best = ["fists"]
	return best

func _strike_value(u: TurfFighter, w: Dictionary) -> float:
	var p := punch_of(u, w, true)
	var hurt := (7.0 - need(4 + 3 - p, 0)) / 6.0
	return float(w.traits.get("rate", 1)) * hurt * (int(w.damage) + 0.3 * int(w.pierce))

func punch_of(u: TurfFighter, w: Dictionary, melee: bool) -> int:
	var p := int(w.get("punch", 0))
	if bool(w.get("plus_body", false)):
		p += u.body if u != null else 0
	if melee and u != null and u.has_skill("heavy_hands"):
		p += 1
	return p

## The hit roll a Fight needs: {"need", "mods", "blind", "wild"}. ctx as fight().
func fight_need(b: TTBattle, u: TurfFighter, t: TurfFighter, ctx: Dictionary) -> Dictionary:
	var mods := {}
	var gang := 0
	for f in friends_of(b, u):
		if f.is_up() and not f.pinned and in_contact(b, f, t):
			gang += 1
	if gang > 0:
		mods["gang"] = mini(2, gang)
	if t.pinned:
		mods["pinned"] = 1
		if u.has_skill("spot_weakness"):
			mods["weakness"] = 1
	if u.battered:
		mods["battered"] = -1
	var blind := bool(ctx.get("blind", false)) and u.has_skill("blindside")
	if blind:
		mods["blindside"] = 1
	var wild := u.has_skill("wild_swings") and not bool(ctx.get("free", false))
	if wild:
		mods["wild"] = -1
	var bonus := 0
	for k in mods:
		bonus += int(mods[k])
	return {"need": need(u.fight, bonus), "mods": mods, "blind": blind, "wild": wild}

## A Fight: the attacker's hit dice against one enemy in contact; Guard cancels the best
## hits; then hurt, armour, damage. ctx: "charge" (one more die), "blind" (Blindside),
## "weapons" (ids), "free" (a free strike: one die with the best weapon).
func fight(b: TTBattle, u: TurfFighter, t: TurfFighter, ctx: Dictionary) -> Dictionary:
	var ws := hand_weapons(u, ctx.get("weapons"))
	if bool(ctx.get("free", false)):
		ws = [ws[0]]
		var best := -1.0
		for id in ws + hand_weapons(u):
			var v := _strike_value(u, data.weapon(id))
			if v > best:
				best = v
				ws = [id]
	var fn := fight_need(b, u, t, ctx)
	var mods: Dictionary = fn.mods
	var blind: bool = fn.blind
	var wild: bool = fn.wild
	var n: int = fn.need
	var dice_for: Array = []
	for i in ws.size():
		var w := data.weapon(ws[i])
		var k := 1 if bool(ctx.get("free", false)) else int(w.traits.get("rate", 1))
		if i == 0 and bool(ctx.get("charge", false)):
			k += 1
		if i == 0 and wild:
			k += 1
		dice_for.append(k)
	var rolls: Array = []
	var hits: Array = []
	for i in ws.size():
		var rs := b.dice.roll(dice_for[i])
		rolls.append(rs)
		for r in rs:
			if r >= n:
				hits.append([i, r])
	var guards := 0
	if not t.pinned:
		for we in t.weapons:
			if bool(data.weapon(we.id).traits.get("guard", false)):
				guards += 1
	var cancelled: Array = []
	for g in guards:
		if hits.is_empty():
			break
		var bi := 0
		for i in hits.size():
			if int(hits[i][1]) > int(hits[bi][1]):
				bi = i
		cancelled.append(hits[bi][1])
		hits.remove_at(bi)
	var ev := {"unit": u.id, "name": u.name, "target": t.id, "target_name": t.name, "weapons": ws, "need": n,
		"mods": mods, "rolls": rolls, "hits": hits.size(), "guarded": cancelled, "charge": bool(ctx.get("charge", false)),
		"free": bool(ctx.get("free", false))}
	var results: Array = []
	var stunned := false
	var shoved := false
	var ignite := false
	for h in hits:
		if t.state == "out":
			break
		var w := data.weapon(ws[h[0]])
		results.append(wound(b, t, w, u, int(h[1]), true, {"blind": blind}))
		stunned = stunned or bool(w.traits.get("stun", false))
		shoved = shoved or bool(w.traits.get("shove", false))
		ignite = ignite or bool(w.traits.get("ignite", false))
	ev["results"] = results
	if stunned and t.is_up() and t.on_table():
		t.pinned = true
	if ignite and t.on_table() and t.state != "out":
		var r := b.dice.d6()
		if r >= IGNITE_ON:
			t.burning = true
		ev["ignite"] = [{"unit": t.id, "roll": r, "caught": r >= IGNITE_ON}]
	for i in ws.size():
		if ws[i] == "fists":
			continue
		var w := data.weapon(ws[i])
		if bool(w.traits.get("close", false)):
			_jam(b, u, u.weapon_entry(ws[i]), w, rolls[i], ev)
	b.record("fight", ev)
	if shoved and t.is_up() and t.on_table():
		shove(b, u, t)
	return ev

func _charge(b: TTBattle, u: TurfFighter, t: TurfFighter, params: Dictionary) -> Dictionary:
	var plan := charge_plan(b, u, t, params)
	var blind := not b.space.has_los(t, u)
	b.record("charge", {"unit": u.id, "name": u.name, "target": t.id, "target_name": t.name, "unseen": blind})
	# The target may Snap shot before the charger moves.
	var guns := snap_weapons(b, t, u)
	if not guns.is_empty():
		var key := "snap:%d:%d:%d" % [u.id, t.id, b.events.size()]
		var q := {"kind": "snap_shot", "unit": t.id, "unit_name": t.name, "attacker": u.id, "attacker_name": u.name, "weapons": guns}
		var pick := str(b.ask(t.side, key, q, ""))
		if pick != "" and guns.has(pick):
			t.reacted = true
			b.record("snap_shot", {"unit": t.id, "name": t.name, "target": u.id, "weapon": pick})
			shoot(b, t, pick, u, {"snap": true})
			if not u.is_up() or u.pinned or not u.on_table():
				b.record("charge_failed", {"unit": u.id, "name": u.name})
				return {"end": true, "failed": true}
	var mv := follow(b, u, plan, "charge")
	if bool(mv.fell) or not u.is_up() or not in_contact(b, u, t):
		return {"end": true}
	if u.has_skill("battering_charge") and t.is_up():
		t.pinned = true
	var f := fight(b, u, t, {"charge": true, "blind": blind, "weapons": params.get("weapons")})
	return {"fight": f}

## Ranged weapons a fighter could Snap shot with at a charger (empty: no snap shot).
func snap_weapons(b: TTBattle, t: TurfFighter, charger: TurfFighter) -> Array:
	var out: Array = []
	if not can_react(b, t) or t.pinned or is_locked(b, t):
		return out
	for we in t.weapons:
		var w := data.weapon(we.id)
		if float(w.get("long", 0)) <= 0.0 or bool(w.traits.get("cumbersome", false)):
			continue
		if can_shoot(b, t, we.id, charger) == "":
			out.append(we.id)
	return out

## Break away: free strikes from every enemy Locked with the fighter, then a 3+ (5+ against
## Vice grip) to get away up to Move inches.
func break_away(b: TTBattle, u: TurfFighter, dest: Vector2, dest_z: float, params: Dictionary) -> Dictionary:
	var foes := locking(b, u)
	var slip := u.has_skill("slip_free")
	var grip := false
	b.record("break_away", {"unit": u.id, "name": u.name, "foes": foes.map(func(o): return o.id)})
	for o in foes:
		if o.has_skill("vice_grip"):
			grip = true
		if slip or not u.is_up():
			continue
		fight(b, o, u, {"free": true})
	if not u.is_up() or not u.on_table():
		return {"end": true}
	var ok := true
	var r := 0
	var n := BREAK_ON_GRIP if grip else BREAK_ON
	if not slip:
		r = b.dice.d6()
		ok = r >= n
	b.record("break_roll", {"unit": u.id, "name": u.name, "roll": r, "need": n, "free": slip, "away": ok})
	if not ok:
		return {"end": true}
	var p := params.duplicate()
	if dest_z >= 0.0:
		p["dest_z"] = dest_z
	var plan := b.space.plan_move(u, dest, float(u.move), move_opts(u, p, "dest"))
	follow(b, u, plan, "break_away")
	return {}

func reload_target(u: TurfFighter, params: Dictionary) -> Dictionary:
	var want := str(params.get("weapon", ""))
	for we in u.weapons:
		if bool(we.jammed) and (want == "" or we.id == want):
			return we
	return {}

# ── Damage, trauma, nerve ────────────────────────────────────────────────────

## One hit that may hurt: the hurt roll, armour, then damage. by: the attacker (or null);
## natural: the hit die (for Keen; 0 if none). ctx: "no_armour", "blind" (+1 Punch).
## Returns {"hurt", "hurt_roll", "hurt_need", "armour_roll", "armour_need", "saved",
## "damage", "trauma"}.
func wound(b: TTBattle, t: TurfFighter, w: Dictionary, by: TurfFighter, natural: int, melee: bool, ctx: Dictionary) -> Dictionary:
	var hn := hurt_need(t, w, by, melee, ctx)
	var hr := b.dice.d6()
	var out := {"hurt_roll": hr, "hurt_need": hn, "hurt": hr >= hn}
	if hr < hn:
		if bool(w.get("traits", {}).get("stun", false)) and t.is_up():
			t.pinned = true
		return out
	if not bool(ctx.get("no_armour", false)):
		var an := armour_need(b, t, w, by, melee)
		if an > 0:
			var ar := b.dice.d6()
			out["armour_roll"] = ar
			out["armour_need"] = an
			if ar >= an:
				out["saved"] = true
				return out
	var dmg := int(w.get("damage", 1))
	if natural == 6 and bool(w.get("traits", {}).get("keen", false)):
		dmg += 1
	out["damage"] = dmg
	var inj := damage(b, t, dmg, by)
	if inj != "":
		out["trauma"] = inj
	return out

## The hurt roll a hit needs: 4 + Body - Punch, within 2+ and 6+.
func hurt_need(t: TurfFighter, w: Dictionary, by: TurfFighter, melee: bool, ctx: Dictionary = {}) -> int:
	var punch := punch_of(by, w, melee) if by != null else int(w.punch)
	if bool(ctx.get("blind", false)):
		punch += 1
	return need(4 + t.body - punch, 0)

## The armour roll a hurt needs (no 6+ limit), or 0 when there is none to make.
func armour_need(b: TTBattle, t: TurfFighter, w: Dictionary, by: TurfFighter, melee: bool) -> int:
	var base := t.armour
	var plus := 0
	if melee and t.has_gear("shield"):
		plus += 1
	if t.has_skill("thick_skin"):
		plus += 1
	if not melee and by != null and t.has_skill("shield_wall"):
		for f in friends_of(b, t):
			if f.is_up() and b.space.distance(t, f) <= SHIELD_WALL:
				plus += 1
				break
	if base == 0 and plus > 0:
		base = 6
		plus -= 1
	if base <= 0:
		return 0
	var an := maxi(2, base - plus + int(w.get("pierce", 0)))
	return an if an <= 6 else 0

## Damage off Health; at 0, trauma dice (the worst counts). Returns "", "battered", "down"
## or "out".
func damage(b: TTBattle, t: TurfFighter, n: int, by: TurfFighter) -> String:
	if t.state == "out" or t.removed or n <= 0:
		return ""
	var count := 0
	if t.health > 0:
		if n < t.health:
			t.health -= n
			b.record("damage", {"unit": t.id, "name": t.name, "damage": n, "health": t.health})
			return ""
		count = 1 + (n - t.health)
		t.health = 0
	else:
		count = n
	var rolls := b.dice.roll(count)
	var worst := 0
	for r in rolls:
		var v: int = r - (1 if t.has_skill("hard_to_kill") else 0) + (2 if t.is_down() else 0)
		worst = maxi(worst, v)
	var res := "battered" if worst <= 2 else ("down" if worst <= 5 else "out")
	if t.is_down() and res == "battered":
		res = "down"
	if res == "battered" and t.battered:
		res = "down"
	var stub := 0
	if res == "down" and t.is_up() and t.has_skill("stubborn") and not t.battered:
		stub = b.dice.d6()
		if stub >= STUBBORN_ON:
			res = "battered"
	var ev := {"unit": t.id, "name": t.name, "damage": n, "rolls": rolls, "result": res}
	if stub > 0:
		ev["stubborn_roll"] = stub
	b.record("trauma", ev)
	match res:
		"battered":
			t.battered = true
		"down":
			if t.is_up():
				go_down(b, t, by)
		"out":
			go_out(b, t, by)
	return res

func go_down(b: TTBattle, t: TurfFighter, by: TurfFighter) -> void:
	t.state = "down"
	t.pinned = false
	t.rattled = false
	t.health = 0
	if t.carrying != "":
		TurfScenario.drop(b, t)
	if by != null and by.side != t.side and not by.downs_caused.has(t.id):
		by.downs_caused.append(t.id)
		t.downed_by = by.id
	b.record("down", {"unit": t.id, "name": t.name, "by": by.id if by != null else 0})
	crack(b, t)

func go_out(b: TTBattle, t: TurfFighter, by: TurfFighter) -> void:
	if t.state == "out":
		return
	if t.carrying != "":
		TurfScenario.drop(b, t)
	t.state = "out"
	t.pinned = false
	t.rattled = false
	t.burning = false
	t.removed = true
	if by != null and by.side != t.side and not by.outs_caused.has(t.id):
		by.outs_caused.append(t.id)
	b.record("out", {"unit": t.id, "name": t.name, "by": by.id if by != null else 0})
	crack(b, t)
	TurfScenario.on_out(b, self, t)

## Friends near a fighter who went Down or Out test their nerve.
func crack(b: TTBattle, fallen: TurfFighter) -> void:
	var r := CRACK_BOSS if fallen.role == "boss" else CRACK
	for f in friends_of(b, fallen):
		if not f.is_up() or f.rattled:
			continue
		if b.space.distance(f, fallen) > r:
			continue
		var t := nerve_test(b, f)
		if not t.pass:
			f.rattled = true
		b.record("crack", {"unit": f.id, "name": f.name, "fallen": fallen.id, "roll": t.roll, "need": t.need, "rattled": not t.pass})

## A Nerve test: +1 with the Boss Up within 6", -1 Battered, skills. extra: more modifiers.
func nerve_test(b: TTBattle, f: TurfFighter, extra: int = 0) -> Dictionary:
	var bonus := extra
	if f.role != "boss":
		for o in friends_of(b, f):
			if o.role == "boss" and o.is_up() and b.space.distance(f, o) <= BOSS_RANGE:
				bonus += 1
				break
	if f.battered:
		bonus -= 1
	if f.has_skill("cool_head"):
		bonus += 1
	if f.has_skill("safety_in_numbers"):
		var near := 0
		for o in friends_of(b, f):
			if o.is_up() and b.space.distance(f, o) <= SAFETY:
				near += 1
		if near >= SAFETY_FRIENDS:
			bonus += 1
	var n := need(f.nerve, bonus)
	var r := b.dice.d6()
	return {"pass": r >= n, "roll": r, "need": n}
