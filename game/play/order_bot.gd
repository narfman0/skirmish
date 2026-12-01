## Orders one unit through the play screen's own order code (select, pick an order, a
## weapon, a target, friends, a spot on the table, Go), as a player would. What to order is
## the computer's suggestion (GameSession.suggest, in the door's command shape), so a smoke
## run or a screenshot tool plays a person's side of any ruleset through the screens.
class_name OrderBot
extends RefCounted

## Orders the rules refused, which the bot then replaced with another (shown in the smoke
## output, with the reasons).
static var refused: Array = []

## Places or orders one thing the way a player would. Returns what it did ("place:deploy",
## an order id, "none" or "refused").
static func order_one(p: PlayScreen, failures: Array = []) -> String:
	if p._deploying():
		var kind := p.deploy_as_suggested()
		if kind == "":
			failures.append("a placement step with nothing to do")
			return "none"
		return "place:" + kind
	var ids := p._ready_ids()
	if ids.is_empty():
		failures.append("a person's turn with nothing ready")
		return "none"
	var c := p.session.suggest()
	if str(c.get("type", "")) != "activate":
		failures.append("no suggestion for a person's turn (%s)" % str(c))
		return "none"
	var before := p.errors.size()
	var done := carry_out(p, c)
	if done != "" and p.errors.size() == before:
		return done
	for k in range(before, p.errors.size()):
		refused.append(p.errors[k])
	p.errors.resize(before)
	# Fall back to what always works: end the activation, or an order that needs nothing.
	var unit := int(c.get("unit", ids[0]))
	if p.sel != unit:
		p.select_unit(unit)
	for o in p.ords.get("orders", []):
		if not bool(o.ok):
			continue
		before = p.errors.size()
		if PlayScreen._needs_nothing(o):
			p.pick_order(str(o.id))
		else:
			# An order whose needs are all optional (stay put) will do as it is.
			p._clear_orders()
			p._set_order(o)
			if p.command().is_empty():
				p._clear_orders()
				continue
			p._confirm()
		if p.errors.size() == before:
			return "fallback:" + str(o.id)
	failures.append("unit %d: every order was refused (%s)" % [unit, str(c)])
	return "refused"

## Carries out a command through the screen's controls. Returns the order id, or "".
static func carry_out(p: PlayScreen, c: Dictionary) -> String:
	var unit := int(c.unit)
	if p.sel != unit:
		p.select_unit(unit)
	if p.sel != unit:
		return ""
	var action := str(c.action)
	var o := p._find_order(action)
	if o.is_empty() or not bool(o.ok):
		p.errors.append("the screen does not offer %s: %s" % [action, str(o.get("why", "not listed"))])
		return ""
	if str(p.order.get("id", "")) != action:
		p.pick_order(action)
		if PlayScreen._needs_nothing(o):
			return action
	if c.has("weapon"):
		p.pick_weapon(str(c.weapon))
	if c.get("dest") is Array:
		var d: Array = c.dest
		p.click_ground(Vector2(float(d[0]), float(d[1])), float(d[2]) if d.size() > 2 else -1.0)
	if c.get("targets") is Dictionary:
		for w in c.targets:
			var t := int(c.targets[w])
			if p.assign.get(w, 0) != t:
				p.assign[w] = t
	if c.has("target"):
		p.click_enemy(int(c.target))
	for id in c.get("picks", []):
		p.click_enemy(int(id))
	if p.command().is_empty():
		p.errors.append("the order %s still needs something: %s" % [action, str(c)])
		return ""
	p._confirm()
	return action
