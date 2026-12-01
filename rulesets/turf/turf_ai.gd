## The computer player for any side. It picks a fighter and then one action at a time (each
## a command), from what the table shows: shots and charges by what they are expected to
## do, moves that make for the scenario's goal and end in cover or up high, Calls when a
## leader has friends ready nearby, Work on objectives, and answers to the questions the
## rules ask the side that is not acting. Its own random choices use its own dice stream
## (dice(b)), never the battle's. Doors: its moves open shut doors on the way like anyone's
## (2" each); it shuts a door it passes or stands at when that hides it or a friend from an
## enemy who shoots and it can spare the 2".
class_name TurfAI
extends RefCounted

const CANDIDATE_TURNS := [0.0, 0.6, -0.6, 1.2, -1.2]
const DEPLOY_SAMPLES := 36

static func dice(b: TTBattle) -> TTDice:
	if not b.has_meta("ai_dice"):
		b.set_meta("ai_dice", TTDice.new(int(b.state.get("setup", {}).get("seed", 1)) * 7919 + 104729))
	return b.get_meta("ai_dice")

static func _r(b: TTBattle) -> TurfRules:
	return b.rules as TurfRules

# ── Questions ────────────────────────────────────────────────────────────────

## The answer a computer side gives to a question (see TTBattle.ask). Uses no dice.
static func answer(b: TTBattle, q: Dictionary) -> Variant:
	match str(q.get("kind", "")):
		"duck":
			var t := TurfRules.fighter_by_id(b, int(q.unit))
			var w := _r(b).data.weapon(str(q.get("weapon", "")))
			if t == null:
				return false
			if t.carrying != "":
				return false
			return int(q.get("hits", 0)) >= 2 or t.health <= int(w.get("damage", 1))
		"snap_shot":
			var ws: Array = q.get("weapons", [])
			return ws[0] if not ws.is_empty() else ""
	return null

# ── Which fighter ────────────────────────────────────────────────────────────

static func pick_fighter(b: TTBattle, side: int) -> TurfFighter:
	var r := _r(b)
	var cur := int(b.state.get("current", 0))
	if cur != 0:
		return TurfRules.fighter_by_id(b, cur)
	var called := r._called_waiting(b)
	if not called.is_empty():
		return called[0]
	var best: TurfFighter = null
	var best_v := -INF
	for u in b.ready_units(side):
		var v := _urgency(b, u)
		if v > best_v:
			best_v = v
			best = u
	return best

static func _urgency(b: TTBattle, u: TurfFighter) -> float:
	var r := _r(b)
	if not u.deployed:
		return 5.0
	if u.is_down():
		return 0.5
	var v := 3.0 + u.cost / 200.0
	if u.role in ["boss", "second"] and not u.called and not _callable(b, u).is_empty():
		v += 6.0
	if r.is_locked(b, u):
		return 7.0 + v / 10.0
	var en := _enemies_up(b, u)
	for e in en:
		var d := b.space.distance(u, e)
		if _melee_minded(b, u) and d <= r.allowance(u, "charge"):
			v = maxf(v, 8.0)
		elif _best_range(b, u) >= d:
			v = maxf(v, 6.0)
	if u.pinned or u.rattled:
		v -= 1.5
	return v

static func _enemies_up(b: TTBattle, u: TurfFighter) -> Array:
	var out: Array = []
	for e in _r(b).enemies_of(b, u):
		if e.is_up():
			out.append(e)
	return out

static func _best_range(b: TTBattle, u: TurfFighter) -> float:
	var best := 0.0
	for we in u.weapons:
		var w := _r(b).data.weapon(we.id)
		if not bool(we.jammed):
			best = maxf(best, float(w.get("long", 0)))
	return best

## Does this fighter want to be in a Fight (better there than shooting)?
static func _melee_minded(b: TTBattle, u: TurfFighter) -> bool:
	var r := _r(b)
	var melee := 0.0
	for id in r.hand_weapons(u):
		melee += r._strike_value(u, r.data.weapon(id))
	melee *= (7.0 - u.fight) / 6.0
	var ranged := 0.0
	for we in u.weapons:
		var w := r.data.weapon(we.id)
		if float(w.get("long", 0)) > 0.0 and not bool(w.traits.get("close", false)):
			var p := (7.0 - u.aim) / 6.0
			ranged = maxf(ranged, p * float(w.traits.get("rate", 1)) * (int(w.damage)) * (7.0 - TurfRules.need(4 + 3 - int(w.punch), 0)) / 6.0)
	return melee >= ranged * 1.1

static func _callable(b: TTBattle, u: TurfFighter) -> Array:
	var r := _r(b)
	var out: Array = []
	if u.free_used.has("call") or u.called or not u.role in ["boss", "second"]:
		return out
	var rng := TurfRules.CALL_RANGE_LEADER if u.has_skill("born_leader") else TurfRules.CALL_RANGE
	for f in r.friends_of(b, u):
		if f.activated or f.acting or f.state != "up" or f.rattled or f.called:
			continue
		if b.space.distance(u, f) <= rng:
			out.append(f)
	return out

# ── What to do ───────────────────────────────────────────────────────────────

static func act(action: String, params: Dictionary = {}) -> Dictionary:
	return {"action": action, "params": params}

## The next action for this fighter: {"action", "params"}.
static func choose(b: TTBattle, u: TurfFighter) -> Dictionary:
	var r := _r(b)
	var first := not u.acting or u.actions >= TurfRules.ACTIONS
	var left := u.actions if u.acting else TurfRules.ACTIONS
	if not u.deployed:
		var spot: Variant = _entry_spot(b, u)
		if spot == null:
			return act("end")
		return act("enter", {"at": spot, "at_z": 0.0})
	if u.is_down():
		if first:
			return act("pull_together")
		var friend := _nearest(b, u, r.friends_of(b, u).filter(func(f): return f.is_up()))
		if friend != null and b.space.distance(u, friend) > TurfRules.CONTACT:
			var p := {"dest": friend.pos, "dest_z": friend.elev}
			if r.check(b, u, "crawl", p) == "":
				return act("crawl", p)
		return act("end")
	if u.pinned:
		return act("steady")
	if u.rattled:
		if u.has_gear("tonic") and not u.once.has("tonic"):
			return act("tonic")
		# Rattled again after rallying this activation: nothing is left but to end it.
		if u.free_used.has("rally"):
			return act("end")
		return act("rally")
	# A leader brings friends along first.
	if first and u.role in ["boss", "second"]:
		var cands := _callable(b, u)
		if not cands.is_empty():
			cands.sort_custom(func(x, y): return b.space.distance(u, x) < b.space.distance(u, y))
			var ids: Array = []
			for f in cands:
				if ids.size() < r.call_count(u):
					ids.append(f.id)
			var p := {"fighters": ids}
			if r.check(b, u, "call", p) == "":
				return act("call", p)
	# A Rattled friend near a leader gets a shout.
	if u.role in ["boss", "second"] and not u.free_used.has("shout"):
		for f in r.friends_of(b, u):
			if f.rattled and b.space.distance(u, f) <= TurfRules.SHOUT_RANGE:
				return act("shout", {"target": f})
	var foes := r.locking(b, u)
	for e in r.enemies_of(b, u):
		if e.is_down() and r.in_contact(b, u, e):
			return act("finish", {"target": e})
	if not foes.is_empty():
		if first and _should_break(b, u, foes):
			var dest := r._away_point(b, u, float(u.move))
			var p := {"dest": dest}
			if r.check(b, u, "break_away", p) == "":
				return act("break_away", p)
		var t := _weakest(b, u, foes)
		return act("fight", {"target": t})
	# Objectives.
	var wk := TurfScenario.work_target(b, r, u, {})
	if not wk.is_empty():
		return act("work", {"objective": wk.id})
	if first:
		for f in r.friends_of(b, u):
			if f.is_down() and r.in_contact(b, u, f) and _enemies_near(b, u, 6.0) == 0:
				return act("tend", {"target": f})
	# Shooting and charging.
	var shot := _best_shot(b, u, first)
	var charge := _best_charge(b, u) if first else {}
	if not charge.is_empty() and (_melee_minded(b, u) or float(charge.value) > float(shot.get("value", 0.0)) * 1.3):
		return act("charge", {"target": charge.target})
	if not shot.is_empty() and float(shot.value) >= 0.12:
		return act(shot.action, {"weapon": shot.weapon, "target": shot.target})
	# Get stuck in when close enough.
	if _melee_minded(b, u):
		for e in _enemies_up(b, u):
			var p := {"target": e}
			if r.check(b, u, "close_in", p) == "":
				return act("close_in", p)
	for we in u.weapons:
		if bool(we.jammed) and left >= 1 and _enemies_near(b, u, 4.0) == 0:
			return act("reload", {"weapon": we.id})
	var mv := _move_choice(b, u, left)
	if not mv.is_empty():
		return mv
	if not shot.is_empty():
		return act(shot.action, {"weapon": shot.weapon, "target": shot.target})
	return act("end")

static func _enemies_near(b: TTBattle, u: TurfFighter, inches: float) -> int:
	var n := 0
	for e in _enemies_up(b, u):
		if b.space.distance(u, e) <= inches:
			n += 1
	return n

static func _should_break(b: TTBattle, u: TurfFighter, foes: Array) -> bool:
	if _melee_minded(b, u):
		return false
	var mine := _melee_score(b, u, foes[0])
	var theirs := 0.0
	for f in foes:
		theirs += _melee_score(b, f, u)
	return (u.battered or u.health <= 0) and theirs > mine * 1.5

static func _nearest(b: TTBattle, u: TurfFighter, list: Array) -> TurfFighter:
	var best: TurfFighter = null
	var bd := INF
	for o in list:
		var d := b.space.distance(u, o)
		if d < bd:
			bd = d
			best = o
	return best

static func _weakest(b: TTBattle, u: TurfFighter, foes: Array) -> TurfFighter:
	var best: TurfFighter = foes[0]
	var bv := -INF
	for f in foes:
		var v := _melee_score(b, u, f) + (0.3 if f.role == "boss" else 0.0)
		if v > bv:
			bv = v
			best = f
	return best

## Chance a hit hurts and gets through armour, as a fraction.
static func _through(r: TurfRules, t: TurfFighter, punch: int, pierce: int, melee: bool) -> float:
	var hurt := (7.0 - TurfRules.need(4 + t.body - punch, 0)) / 6.0
	var base := t.armour
	var plus := (1 if melee and t.has_gear("shield") else 0) + (1 if t.has_skill("thick_skin") else 0)
	if base == 0 and plus > 0:
		base = 6
		plus -= 1
	var save := 0.0
	if base > 0:
		var an := maxi(2, base - plus + pierce)
		if an <= 6:
			save = (7.0 - an) / 6.0
	return hurt * (1.0 - save)

## What a target is worth taking damage: more when it is about to go Down, a leader, or
## carrying a crate.
static func _worth(b: TTBattle, t: TurfFighter, dmg: int) -> float:
	var v := 1.0 if t.health <= dmg else float(dmg) / float(maxi(1, t.health))
	if t.role == "boss":
		v *= 1.3
	if t.carrying != "":
		v *= 1.5
	if t.is_down():
		v *= 0.4
	if int(b.state.get("mark", 0)) == t.id:
		v *= 1.6
	return v

static func _melee_score(b: TTBattle, u: TurfFighter, t: TurfFighter, charge: bool = false) -> float:
	var r := _r(b)
	var ws := r.hand_weapons(u)
	var bonus := (1 if t.pinned else 0) - (1 if u.battered else 0)
	var p := (7.0 - TurfRules.need(u.fight, bonus)) / 6.0
	var v := 0.0
	for i in ws.size():
		var w := r.data.weapon(ws[i])
		var n := float(w.traits.get("rate", 1)) + (1.0 if charge and i == 0 else 0.0)
		v += n * p * _through(r, t, r.punch_of(u, w, true), int(w.pierce), true) * _worth(b, t, int(w.damage))
	return v

## The best shot this fighter could take now: {"action", "weapon", "target", "value"}.
static func _best_shot(b: TTBattle, u: TurfFighter, may_aim: bool) -> Dictionary:
	var r := _r(b)
	if u.shots >= r.max_shots(u):
		return {}
	var best := {}
	var bv := 0.0
	for we in u.weapons:
		var w := r.data.weapon(we.id)
		if r.can_fire(b, u, we.id) != "":
			continue
		var cumbersome := bool(w.traits.get("cumbersome", false))
		if cumbersome and not may_aim:
			continue
		for t in r.enemies_of(b, u):
			if r.can_shoot(b, u, we.id, t) != "":
				continue
			var d := b.space.distance(u, t)
			var acc := int(w.short_acc) if d <= float(w.short) else int(w.long_acc)
			var bonus := acc + (1 if u.elev - t.elev >= TurfRules.HIGH_GROUND else 0) - (1 if u.battered else 0)
			if b.space.cover_kind(t, u) != "" and not u.has_skill("through_the_gap"):
				bonus -= 1
			var aim_b := 1 + (1 if u.has_gear("scope") else 0) + (1 if u.has_skill("steady_aim") else 0)
			var rate := float(w.traits.get("rate", 1))
			var through := _through(r, t, r.punch_of(u, w, false), int(w.pierce), false)
			var worth := _worth(b, t, int(w.damage))
			var spread := 1.0 + (0.5 if float(w.traits.get("spread", 0.0)) > 0.0 else 0.0)
			var pin := 0.15 if t.is_up() and not t.pinned else 0.0
			for aimed in ([false, true] if may_aim else [false]):
				if cumbersome and not aimed:
					continue
				var p := (7.0 - TurfRules.need(u.aim, bonus + (aim_b if aimed else 0))) / 6.0
				var v := rate * p * (through * worth * spread + pin)
				# Aiming spends the whole activation: worth it only when it adds enough.
				if aimed and not cumbersome:
					v *= 0.62
				if int(w.traits.get("few", 0)) > 0:
					v *= 0.8
				if v > bv:
					bv = v
					best = {"action": "aim" if aimed else "shoot", "weapon": we.id, "target": t, "value": v}
	return best

static func _best_charge(b: TTBattle, u: TurfFighter) -> Dictionary:
	var r := _r(b)
	var best := {}
	var bv := 0.0
	for t in _enemies_up(b, u):
		if b.space.distance(u, t) > r.allowance(u, "charge") + 0.5:
			continue
		var p := {"target": t}
		if r.check(b, u, "charge", p) != "":
			continue
		var v := _melee_score(b, u, t, true)
		if not r.snap_weapons(b, t, u).is_empty():
			v *= 0.8
		if v > bv:
			bv = v
			best = {"target": t, "value": v}
	return best

# ── Moving ───────────────────────────────────────────────────────────────────

## Where this fighter is heading: the scenario's goal, else the nearest enemy.
static func goal(b: TTBattle, u: TurfFighter) -> Vector2:
	var r := _r(b)
	var sc := r.scenario(b)
	var att := int(sc.get("attacker", 0))
	match str(sc.get("kind", "")):
		"grab":
			if u.carrying != "":
				return _zone_point(b, u)
			var o := _nearest_objective(b, u, func(x): return int(x.banked) < 0 and int(x.carrier) == 0)
			if not o.is_empty() and not (u.role == "boss" and _melee_minded(b, u) == false and false):
				return o.at
			for e in _enemies_up(b, u):
				if e.carrying != "":
					return e.pos
		"hold":
			var mk: Dictionary = TurfScenario.objectives(b)[0]
			return mk.at
		"raid":
			if u.side == att:
				var o := _nearest_objective(b, u, func(x): return not bool(x.wrecked))
				if not o.is_empty():
					return o.at
			else:
				var o := _nearest_objective(b, u, func(x): return not bool(x.wrecked))
				var e := _nearest(b, u, _enemies_up(b, u))
				if e != null and (o.is_empty() or e.pos.distance_to(o.at) < 10.0):
					return e.pos
				if not o.is_empty():
					return o.at
		"night_run":
			if u.side == att:
				var edges: Array = TurfDeploy.zone(b, 1 - att).get("edges", ["n"])
				var y := 0.0 if edges.has("n") else b.space.table_size().y
				return Vector2(u.pos.x, y)
		"ambush":
			if u.side == att:
				var m := TurfRules.fighter_by_id(b, int(b.state.get("mark", 0)))
				if m != null and m.on_table():
					return m.pos
	var e := _nearest(b, u, _enemies_up(b, u))
	if e != null:
		return e.pos
	var e2 := _nearest(b, u, r.enemies_of(b, u))
	if e2 != null:
		return e2.pos
	return b.space.table_size() / 2.0

static func _zone_point(b: TTBattle, u: TurfFighter) -> Vector2:
	var z := TurfDeploy.zone(b, u.side)
	var best := TurfDeploy.home(b, u.side)
	var bd := INF
	for ra in z.get("rects", []):
		var rc := TurfDeploy.rect(ra).grow(-1.0)
		var p := Vector2(clampf(u.pos.x, rc.position.x, rc.end.x), clampf(u.pos.y, rc.position.y, rc.end.y))
		if p.distance_to(u.pos) < bd:
			bd = p.distance_to(u.pos)
			best = p
	return best

static func _nearest_objective(b: TTBattle, u: TurfFighter, keep: Callable) -> Dictionary:
	var best := {}
	var bd := INF
	for o in TurfScenario.objectives(b):
		if not keep.call(o):
			continue
		var d := u.pos.distance_to(o.at)
		if d < bd:
			bd = d
			best = o
	return best

## A move or run toward the goal, ending in cover or up high when it can.
static func _move_choice(b: TTBattle, u: TurfFighter, left: int) -> Dictionary:
	var r := _r(b)
	var g := goal(b, u)
	var melee := _melee_minded(b, u)
	var dist := u.pos.distance_to(g)
	if dist < 0.6:
		return {}
	var shooter_done := u.shots > 0 and not melee
	var action := "move"
	var inches := float(u.move)
	if left >= 2 and u.carrying == "" and not _shot_from_here(b, u):
		action = "run"
		inches = r.allowance(u, "run")
	if shooter_done:
		inches = float(u.move)
	var foes := _enemies_up(b, u)
	var watchers: Array = foes.duplicate()
	watchers.sort_custom(func(x, y): return b.space.distance(u, x) < b.space.distance(u, y))
	watchers = watchers.slice(0, 2)
	var best := {}
	var bv := -INF
	var dir := (g - u.pos).normalized()
	var stop_short := 0.0
	if not melee and not foes.is_empty() and _best_range(b, u) > 0.0:
		stop_short = minf(_best_range(b, u) * 0.6, 10.0)
	var cands: Array = []
	for turn in CANDIDATE_TURNS:
		for frac in [1.0, 0.5]:
			cands.append([turn, frac, -1.0, Vector2.ZERO])
	if not melee and u.carrying == "":
		for pc in _perches(b, u, g, inches):
			cands.append([0.0, 1.0, pc[1], pc[0]])
	for no_jumps in [true, false]:
		for cand in cands:
			var turn: float = cand[0]
			var frac: float = cand[1]
			var reach := minf(inches * frac, maxf(0.5, dist))
			var dest: Vector2 = u.pos + dir.rotated(turn) * reach
			if turn == 0.0 and frac == 1.0 and dist <= inches:
				dest = g
			var p := {"dest": dest, "no_jumps": no_jumps}
			if float(cand[2]) >= 0.0:
				dest = cand[3]
				p = {"dest": dest, "dest_z": cand[2], "no_jumps": no_jumps}
			var size := b.space.table_size()
			dest = Vector2(clampf(dest.x, 0.6, size.x - 0.6), clampf(dest.y, 0.6, size.y - 0.6))
			p["dest"] = dest
			var plan := b.space.plan_move(u, dest, inches, r.move_opts(u, p, "dest"))
			if plan.end.distance_to(u.pos) < 0.3 and absf(float(plan.end_z) - u.elev) < 0.1:
				continue
			var v := _spot_value(b, u, plan.end, float(plan.end_z), g, watchers, melee, stop_short)
			v -= float((plan.jumps as Array).size()) * 1.5
			if v > bv:
				bv = v
				best = {"dest": plan.end, "dest_z": plan.end_z, "no_jumps": no_jumps}
		if not best.is_empty():
			break
	if best.is_empty():
		return {}
	var shut := _doors_to_shut(b, u, best, inches)
	if not shut.is_empty() and r.check(b, u, action, best.merged({"close": shut})) == "":
		best["close"] = shut
	if r.check(b, u, action, best) != "":
		if action == "run" and r.check(b, u, "move", best) == "":
			return act("move", best)
		return {}
	return act(action, best)

## A door to shut as part of this move ([id] or []): one the move goes through or the
## fighter stands at, open after the move, whose shutting leaves fewer lines of sight from
## enemies who shoot to the fighter where it ends or to its friends; only when the move
## still gets there with 2" less.
static func _doors_to_shut(b: TTBattle, u: TurfFighter, best: Dictionary, inches: float) -> Array:
	var r := _r(b)
	var doors: Array = b.space.door_list().filter(func(d): return not bool(d.opening))
	if doors.is_empty():
		return []
	var shooters: Array = _enemies_up(b, u).filter(func(e): return not _melee_minded(b, e) and _best_range(b, e) > 0.0)
	if shooters.is_empty():
		return []
	var plan := b.space.plan_move(u, best.dest, inches - TurfRules.DOOR, r.move_opts(u, best, "dest"))
	if (plan.end as Vector2).distance_to(best.dest) > 0.3 or absf(float(plan.end_z) - float(best.dest_z)) > 0.1:
		return []
	var opened: Array = (plan.get("doors", []) as Array).map(func(d): return str(d.id))
	var was := u.pos
	var was_z := u.elev
	var out: Array = []
	for d in doors:
		var id := str(d.id)
		if not bool(d.open) and not opened.has(id):
			continue
		if not (TurfRules.passes_door(plan, id) or b.space.at_door(id, was, was_z, TurfRules.AT_DOOR) or b.space.at_door(id, plan.end, plan.end_z, TurfRules.AT_DOOR)):
			continue
		u.pos = plan.end
		u.elev = plan.end_z
		b.space.set_door(id, true)
		var open_lines := _lines_on(b, u, shooters)
		b.space.set_door(id, false)
		var shut_lines := _lines_on(b, u, shooters)
		b.space.set_door(id, bool(d.open))
		u.pos = was
		u.elev = was_z
		if shut_lines < open_lines:
			out.append(id)
			break
	return out

## Lines of sight from these enemies to the fighter and its friends who are Up.
static func _lines_on(b: TTBattle, u: TurfFighter, shooters: Array) -> int:
	var n := 0
	var mine: Array = [u]
	mine.append_array(_r(b).friends_of(b, u).filter(func(f): return f.is_up() and f.on_table()))
	for e in shooters:
		for f in mine:
			if b.space.has_los(e, f):
				n += 1
	return n

## Raised spots (2" up or more) a shooter might climb to this move: the few nearest that are
## no further from the goal than it is now, within the move's straight reach.
static func _perches(b: TTBattle, u: TurfFighter, g: Vector2, inches: float) -> Array:
	if not (b.space is TTFlatSpace):
		return []
	if not b.has_meta("turf_perches"):
		var t := (b.space as TTFlatSpace).terrain
		var all: Array = []
		for i in t.node_s.size():
			if t.node_h[i] < 2.0 or t.node_s[i] <= 0:
				continue
			var xy := t.node_xy[i]
			if int(roundf(xy.x * 2.0)) % 4 == 1 and int(roundf(xy.y * 2.0)) % 4 == 1:
				all.append([xy, float(t.node_h[i])])
		b.set_meta("turf_perches", all)
	var out: Array = []
	var here := u.pos.distance_to(g)
	for pc in b.get_meta("turf_perches"):
		var p: Vector2 = pc[0]
		var d := u.pos.distance_to(p)
		if d > inches or d < 1.0 or p.distance_to(g) > here + 2.0 or absf(float(pc[1]) - u.elev) < 1.0:
			continue
		out.append([p, pc[1], d])
	out.sort_custom(func(x, y): return x[2] < y[2])
	return out.slice(0, 4)

static func _shot_from_here(b: TTBattle, u: TurfFighter) -> bool:
	return not _best_shot(b, u, false).is_empty()

static func _spot_value(b: TTBattle, u: TurfFighter, at: Vector2, z: float, g: Vector2, watchers: Array, melee: bool, stop_short: float) -> float:
	var r := _r(b)
	var d_now := u.pos.distance_to(g)
	var d_then := at.distance_to(g)
	var v := d_now - d_then
	var reach := _best_range(b, u)
	# A shooter already in range of the goal cares less about getting closer.
	if not melee and reach > 0.0 and d_then <= reach:
		v *= 0.4
	if stop_short > 0.0 and d_then < stop_short:
		v -= (stop_short - d_then) * 0.6
	var was := u.pos
	var was_z := u.elev
	u.pos = at
	u.elev = z
	var shot_there := false
	for e in watchers:
		var seen := b.space.has_los(e, u)
		if seen and b.space.cover_kind(u, e) != "":
			v += 1.5 if not melee else 0.6
		elif not seen:
			v += 1.0 if not melee else 0.3
		if not melee and seen and b.space.distance(u, e) <= reach:
			v += 0.6
			shot_there = true
	if not melee:
		# Height is worth most where it gives a shot; climbing where it gives none only
		# spends the activation.
		v += minf(z, 6.0) * (0.6 if shot_there else 0.15)
		for e in watchers:
			if _melee_minded(b, e) and b.space.distance(u, e) <= r.allowance(e, "charge"):
				v -= 1.5
	u.pos = was
	u.elev = was_z
	return v

# ── Coming on, deploying ─────────────────────────────────────────────────────

static func _entry_spot(b: TTBattle, u: TurfFighter) -> Variant:
	var spots := TurfDeploy.edge_spots(b, u)
	if spots.is_empty():
		return null
	var g := goal(b, u)
	var best: Vector2 = spots[0]
	for p in spots:
		if p.distance_to(g) < best.distance_to(g):
			best = p
	return best

## The computer's next deployment command for whoever is to place, or {"error"}.
static func deploy_command(b: TTBattle) -> Dictionary:
	var side := TurfDeploy.turn(b)
	if side < 0:
		return {}
	var waiting := TurfDeploy.waiting(b, side)
	if waiting.is_empty():
		return {"error": "nothing to place"}
	waiting.sort_custom(func(x, y): return x.cost > y.cost or (x.cost == y.cost and x.id < y.id))
	var u: TurfFighter = waiting[0]
	if TurfDeploy.step(b) == "place" and u.has_skill("lurker"):
		return {"type": "set_aside", "unit": u.id}
	var spot: Variant = _deploy_spot(b, u)
	if spot == null:
		return {"error": "no room to place %s" % u.name}
	return {"type": "deploy", "unit": u.id, "at": [spot[0].x, spot[0].y], "z": spot[1]}

static func _deploy_spot(b: TTBattle, u: TurfFighter) -> Variant:
	var d := dice(b)
	var size := b.space.table_size()
	var areas: Array = []
	var lurk := TurfDeploy.step(b) == "lurk"
	if lurk:
		areas = [Rect2(Vector2(1, 1), size - Vector2(2, 2))]
	else:
		for ra in TurfDeploy.zone(b, u.side).get("rects", []):
			areas.append(TurfDeploy.rect(ra))
	var enemy_home := Vector2.ZERO
	var n := 0
	for s in b.sides:
		if s != u.side:
			enemy_home += TurfDeploy.home(b, s)
			n += 1
	enemy_home /= maxf(1.0, n)
	var probe := TurfFighter.new()
	probe.pos = enemy_home
	probe.elev = 0.0
	var melee := _melee_minded(b, u)
	var target := enemy_home
	var objs := TurfScenario.objectives(b)
	if not objs.is_empty():
		target = objs[0].at
	var best: Variant = null
	var bv := -INF
	for k in DEPLOY_SAMPLES * 3:
		if k >= DEPLOY_SAMPLES and best != null:
			break
		var area: Rect2 = areas[k % areas.size()]
		var p := Vector2(d.randf_range(area.position.x + 0.6, area.end.x - 0.6), d.randf_range(area.position.y + 0.6, area.end.y - 0.6))
		var lv: Array = b.space.levels_at(p)
		if lv.is_empty():
			continue
		var z: float = lv[-1] if not melee else lv[0]
		if TurfDeploy.check(b, u, p, z) != "":
			z = lv[0]
			if TurfDeploy.check(b, u, p, z) != "":
				continue
		var v := -p.distance_to(target) * 0.15
		u.pos = p
		u.elev = z
		if b.space.cover_kind(u, probe) != "":
			v += 2.0
		if not melee:
			v += minf(z, 6.0) * 0.4
		for f in b.units:
			if f != u and f.side == u.side and f.on_table() and f.pos.distance_to(p) < 2.0:
				v -= 1.0
		if v > bv:
			bv = v
			best = [p, z]
	u.pos = Vector2.ZERO
	u.elev = 0.0
	return best
