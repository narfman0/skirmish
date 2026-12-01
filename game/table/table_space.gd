## The 3D table's space: TTFlatSpace, which answers every rules question from the terrain
## data, plus what the screen needs and the rules never ask:
##   formation   where each model of a unit is drawn round the unit's one position, on the
##               unit's own level
##   move_log    the path (with heights) every move took, so playback walks it
##   previews    the way a move would go and what it would cost, how far a unit could get
## It overrides nothing the rules read, so a battle on this table plays exactly as on
## TTFlatSpace with the same layout (tests/test_client_space.gd checks that).
class_name TableSpace
extends TTFlatSpace

## Formation spacing between model centres: a base and a small gap.
const SPACING := 1.2

## The screen's view of the same terrain (looks).
var map: TableMap
## Every move made, in order: {"unit": id, "kind": "move" | "contact" | "separate" |
## "place", "path": [[x, y, z], ...]}. The session hands these to the screen with the events.
var move_log: Array = []

var _plans := {}
var _formations := {}

func _init(l: Dictionary = {}) -> void:
	load_terrain(l if not l.is_empty() else {"name": "Open table", "size": [48, 48], "pieces": []})

func load_terrain(l: Dictionary) -> void:
	super.load_terrain(l)
	map = TableMap.from_layout(layout)
	_formations = {}

# ── Remembering moves for playback ───────────────────────────────────────────

func plan_move(u: TTUnit, dest: Vector2, max_inches: float, opts: Dictionary = {}) -> Dictionary:
	var plan := super.plan_move(u, dest, max_inches, opts)
	_plans[u.id] = plan
	return plan

func plan_charge(u: TTUnit, target: TTUnit, max_inches: float, opts: Dictionary = {}) -> Dictionary:
	var plan := super.plan_charge(u, target, max_inches, opts)
	plan["_charge"] = true
	_plans[u.id] = plan
	return plan

## The rules put a unit down at the end of every move: log the way it went. A unit put
## where its last plan ended walked that plan; one that fell off a jump walked to the
## takeoff and dropped; anything else (deployment, Teleport, landing) is placed.
func place(u: TTUnit, at: Vector2, z: float = -1.0) -> void:
	var from := Vector3(u.pos.x, u.pos.y, u.elev)
	var plan: Dictionary = _plans.get(u.id, {})
	_plans.erase(u.id)
	super.place(u, at, z)
	if not u.deployed:
		return
	var to := Vector3(u.pos.x, u.pos.y, u.elev)
	if from.is_equal_approx(to):
		return
	var kind := "contact" if plan.get("_charge", false) else "move"
	if not plan.is_empty() and (plan.end as Vector2).distance_to(u.pos) < 1e-3 and absf(float(plan.end_z) - u.elev) < 1e-3:
		_log(u, kind, plan.path, plan.heights)
		return
	if not plan.is_empty():
		for j in plan.get("jumps", []):
			var cut := _index_near(plan.path, j.at)
			if cut >= 0:
				var path: Array = plan.path.slice(0, cut + 1)
				var heights: Array = plan.heights.slice(0, cut + 1)
				path.append(u.pos)
				heights.append(u.elev)
				_log(u, "fall", path, heights)
				return
	_log(u, "place", [Vector2(from.x, from.y), u.pos], [from.z, u.elev])

func separate(u: TTUnit, from: TTUnit, gap: float) -> void:
	var start := u.pos
	var start_z := u.elev
	_plans.erase(u.id)
	super.separate(u, from, gap)
	# super.separate places through place(); relabel that entry.
	if not move_log.is_empty() and int(move_log[-1].unit) == u.id and (u.pos != start or u.elev != start_z):
		move_log[-1].kind = "separate"

static func _index_near(path: Array, p: Vector2) -> int:
	for i in path.size():
		if (path[i] as Vector2).distance_to(p) < 0.05:
			return i
	return -1

func _log(u: TTUnit, kind: String, path: Array, heights: Array) -> void:
	var pts: Array = []
	for i in path.size():
		var p: Vector2 = path[i]
		pts.append([p.x, p.y, float(heights[i]) if i < heights.size() else u.elev])
	move_log.append({"unit": u.id, "kind": kind, "path": pts})

# ── Formation ────────────────────────────────────────────────────────────────

## Where a unit's living models are drawn: the first on the unit's position, the rest in
## rings round it on the unit's level, skipping spots a base can't stand on or off the
## table. Each spot is (x, y, height). Facing is towards the enemy's table edge.
func formation(u: TTUnit) -> Array:
	var n := _alive_count(u)
	var key := [u.pos, u.elev, n]
	var cached: Array = _formations.get(u.id, [])
	if not cached.is_empty() and cached[0] == key:
		return cached[1]
	var out: Array = [Vector3(u.pos.x, u.pos.y, u.elev)]
	var ring := 1
	var facing := 0.0 if u.side == 0 else PI
	var s := terrain.size
	while out.size() < n and ring < 8:
		var slots := 6 * ring
		for k in slots:
			if out.size() >= n:
				break
			# Fill each ring from the front, alternating left and right.
			var idx := (k + 1) / 2 * (1 if k % 2 == 1 else -1)
			var ang := facing + PI * 0.5 + TAU * idx / slots
			var p: Vector2 = u.pos + Vector2(cos(ang), sin(ang)) * SPACING * ring
			if p.x < BASE_RADIUS or p.y < BASE_RADIUS or p.x > s.x - BASE_RADIUS or p.y > s.y - BASE_RADIUS:
				continue
			var lv := terrain.stand_at(p, u.elev)
			if lv.is_empty() or absf(float(lv[0]) - u.elev) > LEVEL:
				continue
			out.append(Vector3(p.x, p.y, float(lv[0])))
		ring += 1
	while out.size() < n:
		out.append(Vector3(u.pos.x, u.pos.y, u.elev))
	_formations[u.id] = [key, out]
	return out

func _alive_count(u: TTUnit) -> int:
	if u.has_method("size"):
		return maxi(1, u.size())
	return 1

# ── Previews: the engine's (TTFlatSpace), without touching the move log ─────

func route_preview(u: TTUnit, dest: Vector2, dest_z: float, max_inches: float, opts: Dictionary = {}) -> Dictionary:
	var keep: Variant = _plans.get(u.id)
	var r := super.route_preview(u, dest, dest_z, max_inches, opts)
	if keep != null:
		_plans[u.id] = keep
	else:
		_plans.erase(u.id)
	return r

func charge_preview(u: TTUnit, target: TTUnit, max_inches: float, opts: Dictionary = {}) -> Dictionary:
	var keep: Variant = _plans.get(u.id)
	var plan := super.charge_preview(u, target, max_inches, opts)
	if keep != null:
		_plans[u.id] = keep
	else:
		_plans.erase(u.id)
	return plan
