## Positional facts. The rules decide, the space measures: TTFlatSpace answers from terrain
## data (TTTerrain), and the 3D client's space extends it, so a headless test, the client
## and a server measure the same table the same way.
## All distances are inches between the closest edges of two bases.
##
## Levels: a unit stands at pos (seen from above) on a surface elev inches up (TTUnit.elev).
## Methods that take a point take its level as z: z < 0 means "the lowest surface a base can
## stand on there" (the ground, unless something solid is in the way).
class_name TTSpace
extends RefCounted

## Every unit on the table. The battle sets this.
var units: Array = []

## The table's width and depth in inches.
func table_size() -> Vector2:
	return Vector2(48, 48)

func distance(_a: TTUnit, _b: TTUnit) -> float:
	return 0.0

## From a unit to a point at height z (a marker on the ground by default).
func distance_to_point(_a: TTUnit, _p: Vector2, _z: float = 0.0) -> float:
	return 0.0

## The distance between two units if the first stood at `at` (on level at_z) instead.
func distance_if_at(_a: TTUnit, _at: Vector2, _b: TTUnit, _at_z: float = -1.0) -> float:
	return 0.0

func has_los(_a: TTUnit, _b: TTUnit) -> bool:
	return true

## Is the target in cover from this attacker?
func in_cover(_target: TTUnit, _from: TTUnit) -> bool:
	return false

## Move up to max_inches toward dest, staying clear of other units. Returns inches moved.
func move_toward(_u: TTUnit, _dest: Vector2, _max_inches: float) -> float:
	return 0.0

## Move into contact with the target if it is within max_inches. False (and no move) if not.
func move_into_contact(_u: TTUnit, _target: TTUnit, _max_inches: float) -> bool:
	return false

## Step back from the other unit until the two are at least gap inches apart.
func separate(_u: TTUnit, _from: TTUnit, _gap: float) -> void:
	pass

## Is most of the unit within `inches` of a terrain piece? (Rules that care about standing
## near terrain.)
func near_terrain(_u: TTUnit, _inches: float) -> bool:
	return false

## Could the unit stand at this point (on level z): on the table, clear of other units and
## of terrain it may not enter?
func can_stand(_u: TTUnit, _at: Vector2, _z: float = -1.0) -> bool:
	return true

## Standing at `at`, would the whole unit be within `margin` inches of the area (a
## rectangle in table inches)? margin 0 means fully inside it.
func within_area(_u: TTUnit, at: Vector2, area: Rect2, margin: float) -> bool:
	return area.grow(margin).has_point(at)

## Put the unit down at a point (deployment, Ambush, Teleport): no path, just there, on the
## surface nearest z.
func place(u: TTUnit, at: Vector2, z: float = -1.0) -> void:
	u.pos = at
	u.elev = maxf(z, 0.0)

## Terrain trait names that apply to a unit standing here on level z (whatever strings the
## layout gave its pieces).
func traits_at(_at: Vector2, _z: float = -1.0) -> Array:
	return []

## The height of the surface a unit standing here (nearest level z) stands on, in inches.
func height_at(_at: Vector2, _z: float = -1.0) -> float:
	return 0.0

## Every height a unit could stand at here, lowest first.
func levels_at(_at: Vector2) -> Array:
	return [0.0]

## Doors and openings in the table's walls: [{"id", "at": Vector2 (the doorway's middle),
## "z" (its storey), "top", "a", "b" (the doorway's ends), "wall" (the walled piece's id),
## "opening": bool (always open), "open": bool now}]. A move goes through a shut door only
## when plan_move's opts give "door_cost" (it opens it on the way: the plan's "doors").
func door_list() -> Array:
	return []

func door_open(_id: String) -> bool:
	return true

## The rules open and shut doors; sight and paths follow.
func set_door(_id: String, _open: bool) -> void:
	pass

## Every door's state at once ({id: open}), as a battle restored from a save has them.
func set_doors(_state: Dictionary) -> void:
	pass

## Is the spot within a wall's reach on level z (no base stands there: a building's wall
## rises over it)?
func by_wall(_at: Vector2, _z: float = 0.0) -> bool:
	return false

## Is the spot (level z, or the lowest there) a place reached from the ground under these
## move options (the same as plan_move's), from anywhere on the ground, however far, with
## nobody in the way? A space with no levels: yes.
func from_ground(_u: TTUnit, _at: Vector2, _z: float = -1.0, _opts: Dictionary = {}) -> bool:
	return true

## Is a base standing at `at` (level z) at this door: on its storey, its edge within
## `within` inches of the doorway, on either side?
func at_door(_id: String, _at: Vector2, _z: float, _within: float = 1.0) -> bool:
	return false

## Is the target in cover from this attacker, and why: "inside" (in a cover piece),
## "behind" (mostly hidden by something that blocks sight), or "" for none.
func cover_kind(target: TTUnit, from: TTUnit) -> String:
	return "inside" if in_cover(target, from) else ""

## Works out a move without making it. The rules then decide on jumps and falls and put the
## unit at "end" (place). opts, all optional: "dest_z" (the level wanted at dest; by default
## the one nearest the unit's own), "fly"
## (pass over terrain and units), "straight" (a straight shove that follows the ground and
## drops off edges, for pushes), "avoid" (traits to path around), "cap_trait" and "cap"
## (entering terrain with that trait limits the whole move to cap inches), "ignore" (traits
## that cap nothing), "free_drop" (inches of drop that are plain movement), "max_jump" (the
## most a unit may drop), "free_gap" (a gap crossed as plain movement), "max_gap" (the widest
## gap that may be jumped), "jumps" (false: no jumps at all, plain movement only),
## "climb_faces" (false: nothing is climbed but ladders; up is by stairs, ramps and ladders
## only. Default true: a face low enough or marked climbable may be climbed).
## Returns {"end": Vector2, "end_z": float, "inches": float, "path": [Vector2],
## "heights": [float], "crossed": [traits], "jumps": [{"kind": "drop" | "gap", "at",
## "at_z", "bottom", "bottom_z", "height" (the fall if missed), "length" (inches jumped)}],
## "steps": [{"kind": "climb" | "drop" | "jump" | "gap" | "door", "at", "z", "height", "cost"}],
## "doors": [{"id", "at", "z", "i"}] (shut doors it opens on the way)}: jumps and doors are in
## path order ("i": where in the path), jumps assumed made. "door_cost" in opts: what opening
## a shut door costs (without it a shut door is wall).
func plan_move(u: TTUnit, dest: Vector2, max_inches: float, _opts: Dictionary = {}) -> Dictionary:
	var was := u.pos
	var moved: float = self.move_toward(u, dest, max_inches)
	var end := u.pos
	u.pos = was
	return {"end": end, "end_z": u.elev, "inches": moved, "path": [was, end], "heights": [u.elev, u.elev],
		"crossed": [], "jumps": [], "steps": []}

## Works out a charge into base contact with the target within max_inches, without making
## it: {"ok": bool, ...} and the rest as plan_move.
func plan_charge(u: TTUnit, target: TTUnit, max_inches: float, _opts: Dictionary = {}) -> Dictionary:
	var was := u.pos
	var ok: bool = self.move_into_contact(u, target, max_inches)
	var end := u.pos
	u.pos = was
	return {"ok": ok, "end": end, "end_z": u.elev, "inches": was.distance_to(end), "path": [was, end],
		"heights": [u.elev, u.elev], "crossed": [], "jumps": [], "steps": []}

## Where a unit lands when it falls off an edge at `at` toward `bottom`.
func fall_spot(_u: TTUnit, _at: Vector2, bottom: Vector2) -> Vector2:
	return bottom

## Where a unit falling from height `from_z` off an edge at `at` toward `bottom` lands:
## {"at": Vector2, "z": float}, on the first surface below.
func landing(u: TTUnit, at: Vector2, bottom: Vector2, _from_z: float) -> Dictionary:
	return {"at": fall_spot(u, at, bottom), "z": 0.0}
