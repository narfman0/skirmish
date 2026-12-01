## A whole Turf battle as plain JSON-safe data and back: every fighter with gear, state and
## conditions, the battle state (scenario, zones, objectives, deployment, scores), the table,
## the events, both dice streams, the command log and a waiting question, so a restored
## battle goes on exactly as the original would.
class_name TurfSnapshot
extends RefCounted

const VERSION := 1

static func save(b: TTBattle) -> Dictionary:
	var units: Array = []
	for u in b.units:
		units.append(u.to_dict())
	var size := b.space.table_size()
	var data := {
		"version": VERSION, "pack": "turf",
		"round_no": b.round_no, "active_side": b.active_side, "over": b.over, "sides": b.sides,
		"dice": TTPlain.dice_data(b.dice),
		"state": TTPlain.plain(b.state),
		"space": {"size": [size.x, size.y], "terrain": TTPlain.plain(b.state.get("terrain", {}))},
		"units": units,
		"events": TTPlain.plain(b.events),
	}
	if b.has_meta("ai_dice"):
		data["ai_dice"] = TTPlain.dice_data(b.get_meta("ai_dice"))
	if b.has_meta("commands"):
		data["commands"] = TTPlain.plain(b.get_meta("commands"), false)
	if b.has_meta("pending"):
		data["pending"] = TTPlain.plain(b.get_meta("pending"), false)
	return data

## A battle from save(), on a TTFlatSpace or the space given (it gets the saved table).
static func restore(data: Dictionary, into: TTFlatSpace = null) -> TTBattle:
	var space: TTFlatSpace = into if into != null else TTFlatSpace.new()
	var sd: Dictionary = data.get("space", {})
	var terrain: Dictionary = TTPlain.unplain(sd.get("terrain", {}))
	if not terrain.is_empty():
		space.load_terrain(terrain)
	elif sd.get("size") is Array:
		space.size = Vector2(float(sd.size[0]), float(sd.size[1]))
	var state: Dictionary = TTPlain.unplain(data.get("state", {}))
	var packs: Array = state.get("setup", {}).get("packs", [])
	var b := TTBattle.new(TurfRules.new(TurfData.load_packs(packs)), space, TTPlain.dice_from(data.get("dice", {})))
	b.sides = int(data.get("sides", 2))
	if data.has("ai_dice"):
		b.set_meta("ai_dice", TTPlain.dice_from(data.ai_dice))
	for ud in data.get("units", []):
		b.units.append(TurfFighter.from_dict(TTPlain.unplain(ud)))
	space.units = b.units
	b.round_no = int(data.get("round_no", 0))
	b.active_side = int(data.get("active_side", 0))
	b.over = bool(data.get("over", false))
	b.state = state
	TurfRules.sync_doors(b)
	b.events = TTPlain.unplain(data.get("events", []))
	if data.has("commands"):
		b.set_meta("commands", (data.commands as Array).duplicate(true))
	if data.has("pending"):
		b.set_meta("pending", (data.pending as Dictionary).duplicate(true))
	TurfMatch.set_policies(b)
	return b

static func to_json(b: TTBattle) -> String:
	return JSON.stringify(save(b))

static func from_json(text: String, into: TTFlatSpace = null) -> TTBattle:
	var parsed: Variant = JSON.parse_string(text)
	return restore(parsed, into) if parsed is Dictionary else null

## The events as JSON text with positions as [x, y] (what a client or a log keeps).
static func events_json(b: TTBattle) -> String:
	return JSON.stringify(TTPlain.plain(b.events, false))
