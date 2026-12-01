## Helpers the Turf tests share (no tests of its own): a bare table, fighters placed by
## hand, a battle already in round 1 so forced dice say exactly what is rolled.
class_name TurfTestKit
extends TTTest

## Answers the computer gives in tests, by question kind ("duck": bool, "snap_shot": weapon
## id or "").
var replies := {"duck": false, "snap_shot": ""}
var asked: Array = []

func battle(pieces: Array = [], sides: int = 2, scenario: String = "scrap") -> TTBattle:
	var s := TTFlatSpace.new()
	s.load_terrain({"size": [36, 36], "pieces": pieces})
	var rules := TurfRules.new()
	var b := TTBattle.new(rules, s, TTDice.new(1))
	b.sides = sides
	var sc: Dictionary = rules.data.scenario(scenario).duplicate(true)
	sc["attacker"] = 0 if str(sc.get("sides", "any")) != "any" else -1
	b.state["scenario"] = sc
	b.state["quit"] = []
	b.state["zones"] = TurfDeploy.zones(str(sc.get("deploy", "edges")), sides, Vector2(36, 36), int(sc.attacker))
	b.state["deploy"] = {"step": "done"}
	for side in sides:
		b.policies[side] = _reply
	return b

func _reply(_b: TTBattle, q: Dictionary) -> Variant:
	asked.append(q)
	return replies.get(q.kind)

## A fighter on the table. opts: stat names, "weapons" (ids), "gear", "skills", "role",
## "z", "health".
func fighter(b: TTBattle, side: int, at: Vector2, opts: Dictionary = {}) -> TurfFighter:
	var f := TurfFighter.new()
	f.side = side
	f.role = str(opts.get("role", "crew"))
	f.name = str(opts.get("name", "%s %d" % [f.role, b.units.size() + 1]))
	f.uid = "f%d" % (b.units.size() + 1)
	f.move = int(opts.get("move", 5))
	f.aim = int(opts.get("aim", 4))
	f.fight = int(opts.get("fight", 4))
	f.body = int(opts.get("body", 3))
	f.health_max = int(opts.get("health", 1))
	f.health = f.health_max
	f.nerve = int(opts.get("nerve", 4))
	for w in opts.get("weapons", []):
		f.weapons.append({"id": w, "jammed": false, "used": 0})
	f.gear = (opts.get("gear", []) as Array).duplicate()
	var data := (b.rules as TurfRules).data
	for g in f.gear:
		var arm := int(data.gear_item(g).get("armour", 0))
		if arm > 0:
			f.armour = arm
	f.skills = (opts.get("skills", []) as Array).duplicate()
	b.add(f)
	b.space.units = b.units
	b.space.place(f, at, float(opts.get("z", -1.0)))
	return f

## Round 1 under way with side 0 to act; no dice rolled for it.
func go(b: TTBattle, side: int = 0) -> void:
	b.space.units = b.units
	b.rules.setup(b)
	b.round_no = 1
	b.active_side = side

func rules(b: TTBattle) -> TurfRules:
	return b.rules as TurfRules

## Every forced die was used, and no other die was rolled since `from`.
func used_exactly(b: TTBattle, from: int, n: int, what: String = "dice") -> void:
	ok(b.dice.forced.is_empty(), "%s: every forced die rolled (%d left)" % [what, b.dice.forced.size()])
	eq(b.dice.rolled - from, n, "%s: dice rolled" % what)

func last(b: TTBattle, type: String) -> Dictionary:
	for i in range(b.events.size() - 1, -1, -1):
		if b.events[i].type == type:
			return b.events[i]
	return {}

func count(b: TTBattle, type: String) -> int:
	var n := 0
	for ev in b.events:
		if ev.type == type:
			n += 1
	return n

func act(b: TTBattle, u: TurfFighter, action: String, params: Dictionary = {}) -> Dictionary:
	return b.activate(u, action, params)
