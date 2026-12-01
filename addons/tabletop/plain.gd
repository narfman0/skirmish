## Plain data for saves, commands and the network: values that survive JSON and come back
## as they were. Vector2 becomes {"@v2": [x, y]} where it must come back as a Vector2, or
## [x, y] where a reader only looks at it; whole-number floats become ints, so the same
## battle always gives the same JSON text; a unit becomes its id.
class_name TTPlain
extends RefCounted

static func plain(v: Variant, tag_vectors: bool = true) -> Variant:
	if v is Vector2:
		return {"@v2": [num(v.x), num(v.y)]} if tag_vectors else [num(v.x), num(v.y)]
	if v is float:
		return num(v)
	if v is Dictionary:
		var out := {}
		for k in v:
			out[str(k) if not (k is String) else k] = plain(v[k], tag_vectors)
		return out
	if v is Array:
		var out: Array = []
		for x in v:
			out.append(plain(x, tag_vectors))
		return out
	if v is TTUnit:
		return v.id
	if v is Rect2:
		return [num(v.position.x), num(v.position.y), num(v.size.x), num(v.size.y)]
	return v

static func num(f: float) -> Variant:
	if is_finite(f) and f == floorf(f) and absf(f) < 1e15:
		return int(f)
	return f

## Back from plain(): {"@v2": [x, y]} to Vector2, whole floats to int.
static func unplain(v: Variant) -> Variant:
	if v is Dictionary:
		if v.size() == 1 and v.has("@v2"):
			return Vector2(float(v["@v2"][0]), float(v["@v2"][1]))
		var out := {}
		for k in v:
			out[k] = unplain(v[k])
		return out
	if v is Array:
		var out: Array = []
		for x in v:
			out.append(unplain(x))
		return out
	if v is float:
		return num(v)
	return v

static func point(v: Variant) -> Vector2:
	if v is Vector2:
		return v
	if v is Array and (v as Array).size() >= 2:
		return Vector2(float(v[0]), float(v[1]))
	return Vector2.ZERO

static func dice_data(d: TTDice) -> Dictionary:
	# The state is kept as text: it is a 64-bit number JSON would round.
	return {"seed": str(d.rng.seed), "state": str(d.rng.state), "forced": Array(d.forced), "rolled": d.rolled}

static func dice_from(data: Dictionary) -> TTDice:
	var d := TTDice.new(0)
	d.rng.seed = int(str(data.get("seed", "0")))
	d.rng.state = int(str(data.get("state", "0")))
	for f in data.get("forced", []):
		d.forced.append(int(f))
	d.rolled = int(data.get("rolled", 0))
	return d
