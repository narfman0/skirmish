## Commands: everything a player or the computer does to a Turf battle, as plain data
## (fighter ids, points as [x, y]), so it can be saved, sent and replayed. apply() carries
## one out and returns a plain result, {"error"} with nothing changed, or {"ask": question}
## when the side that is not acting must answer first (TurfMatch keeps the command and
## submits it again with the answer).
##
## {"type": "activate", "unit": id, "action": see TurfRules.SIZES, "params": {...}}
##     params as TurfRules takes them, units as ids, points as [x, y], a point's level as
##     "<key>_z"; "answers": {question key: answer} once answered
## {"type": "deploy", "unit": id, "at": [x, y], "z": level}   deployment and Lurkers
## {"type": "set_aside", "unit": id}                            hold a Lurker back
## {"type": "begin"}                                            after deployment
## {"type": "withdraw", "side": n}                              on the side's turn
## {"type": "note", "event": type, "data": {...}}               records an event only
class_name TurfCommand
extends RefCounted

const UNIT_KEYS := ["target"]
const POINT_KEYS := ["dest", "at"]

static func activate(u: TTUnit, action: String, params: Dictionary = {}) -> Dictionary:
	return {"type": "activate", "unit": u.id, "action": action, "params": encode_params(params)}

static func encode_params(params: Dictionary) -> Dictionary:
	var out := {}
	for k in params:
		var v: Variant = params[k]
		if str(k).begins_with("_"):
			continue
		if v is TTUnit:
			out[k] = v.id
		elif v is Vector2:
			out[k] = [TTPlain.num(v.x), TTPlain.num(v.y)]
		elif k == "targets" and v is Dictionary:
			var m := {}
			for w in v:
				m[w] = v[w].id if v[w] is TTUnit else v[w]
			out[k] = m
		elif k == "fighters" and v is Array:
			out[k] = v.map(func(x): return x.id if x is TTUnit else int(x))
		else:
			out[k] = TTPlain.plain(v, false)
	return out

static func decode_params(b: TTBattle, plain: Dictionary) -> Dictionary:
	var out := {}
	for k in plain:
		var v: Variant = plain[k]
		if k in UNIT_KEYS:
			out[k] = TurfRules.fighter_by_id(b, int(v)) if v != null else null
		elif k in POINT_KEYS and v is Array:
			out[k] = Vector2(float(v[0]), float(v[1]))
		elif k == "targets" and v is Dictionary:
			var m := {}
			for w in v:
				m[w] = TurfRules.fighter_by_id(b, int(v[w]))
			out[k] = m
		elif k == "fighters" and v is Array:
			out[k] = v.map(func(x): return int(x))
		elif k == "answers" and v is Dictionary:
			out[k] = (v as Dictionary).duplicate(true)
		else:
			out[k] = v
	return out

static func apply(b: TTBattle, cmd: Dictionary) -> Dictionary:
	var t := str(cmd.get("type", ""))
	var u: TurfFighter = null
	if cmd.has("unit") and int(cmd.unit) != 0:
		u = TurfRules.fighter_by_id(b, int(cmd.unit))
		if u == null:
			return {"error": "no fighter %s" % str(cmd.unit)}
	var res: Dictionary = {}
	match t:
		"activate":
			if u == null:
				return {"error": "activate needs a fighter"}
			if b.round_no == 0:
				return {"error": "the battle has not begun"}
			res = b.activate(u, str(cmd.get("action", "end")), decode_params(b, cmd.get("params", {})))
		"deploy":
			if u == null:
				return {"error": "deploy needs a fighter"}
			res = TurfDeploy.place(b, u, TTPlain.point(cmd.get("at")), float(cmd.get("z", -1.0)))
		"set_aside":
			if u == null:
				return {"error": "set_aside needs a fighter"}
			res = TurfDeploy.set_aside(b, u)
		"withdraw":
			var side := int(cmd.get("side", -1))
			if b.round_no == 0 or b.over:
				return {"error": "no battle to withdraw from"}
			if side != b.active_side or int(b.state.get("current", 0)) != 0:
				return {"error": "a gang withdraws on its own turn, between activations"}
			(b.rules as TurfRules).quit(b, side, "withdrew")
			b.pass_turn()
		"note":
			b.record(str(cmd.get("event", "note")), cmd.get("data", {}))
		"begin":
			if b.round_no != 0:
				return {"error": "the battle has already begun"}
			if not TurfDeploy.done(b):
				return {"error": "deployment is not finished (%s)" % TurfDeploy.step(b)}
			b.begin()
		_:
			return {"error": "unknown command '%s'" % t}
	if res.has("error"):
		return res
	return TTPlain.plain(res, false)
