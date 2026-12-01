## The named things of the game (weapons, gear, traits, skills, gangs and their fighter
## types, outsiders, holdings, scenarios), read from data packs in rulesets/turf/packs/.
## The code knows things by id; names and texts are the pack's.
##
## A pack is a directory with any of: pack.json, weapons.json, gear.json, traits.json,
## skills.json, gangs.json, outsiders.json, holdings.json, scenarios.json. Packs load in
## order over the base pack: an entry whose id is already known is merged into it (so a
## setting renames the Rifle by giving {"id": "rifle", "name": "Longbow"}), a new id is
## added, and "remove": {"weapons": [ids], ...} in pack.json drops entries. docs/turf.md
## has every field.
class_name TurfData
extends RefCounted

const DIR := "res://rulesets/turf/packs"
## Kind -> the file it is in and the key of its list there.
const KINDS := {
	"weapons": ["weapons", "weapons"], "gear": ["gear", "gear"], "traits": ["traits", "traits"],
	"families": ["skills", "families"], "skills": ["skills", "skills"], "gangs": ["gangs", "gangs"],
	"outsiders": ["outsiders", "outsiders"], "holdings": ["holdings", "holdings"],
	"scenarios": ["scenarios", "scenarios"],
}
const ROLES: Array[String] = ["boss", "second", "specialist", "crew", "greenhorn", "outsider"]
const STATS: Array[String] = ["move", "aim", "fight", "body", "health", "nerve"]

static var _cache := {}

var packs: Array = []
## pack.json, merged: "money", "roles", "stats", "categories", "conditions".
var info: Dictionary = {}
## kind -> [entries in order]; kind -> {id: entry}.
var lists: Dictionary = {}
var by_id: Dictionary = {}

## The packs merged in order (the base pack first, always). Cached.
static func load_packs(ids: Array = []) -> TurfData:
	var all: Array = ["base"]
	for i in ids:
		if str(i) != "base":
			all.append(str(i))
	var key := ",".join(all)
	if _cache.has(key):
		return _cache[key]
	var d := TurfData.new()
	for p in all:
		d._load_pack(p)
	_cache[key] = d
	return d

static func base() -> TurfData:
	return load_packs([])

## Pack ids found under DIR.
static func available() -> Array:
	var out: Array = []
	for f in DirAccess.get_directories_at(DIR):
		out.append(f)
	out.sort()
	return out

## A pack is named by its directory under DIR, or by a full path ("user://my_pack").
func _load_pack(id: String) -> void:
	packs.append(id)
	var dir := id if id.contains("/") else "%s/%s" % [DIR, id]
	var pk := _read("%s/pack.json" % dir)
	for k in pk:
		if k == "remove":
			continue
		if info.get(k) is Dictionary and pk[k] is Dictionary:
			(info[k] as Dictionary).merge(pk[k], true)
		else:
			info[k] = pk[k]
	for kind in KINDS:
		if not lists.has(kind):
			lists[kind] = []
			by_id[kind] = {}
		var file: Dictionary = _read("%s/%s.json" % [dir, KINDS[kind][0]])
		for e in file.get(KINDS[kind][1], []):
			_put(kind, e)
	var rm: Dictionary = pk.get("remove", {})
	for kind in rm:
		for rid in rm[kind]:
			if by_id.get(kind, {}).has(rid):
				lists[kind].erase(by_id[kind][rid])
				by_id[kind].erase(rid)

func _put(kind: String, e: Dictionary) -> void:
	var id := str(e.get("id", ""))
	if by_id[kind].has(id):
		_merge(by_id[kind][id], e)
	else:
		var c: Dictionary = e.duplicate(true)
		lists[kind].append(c)
		by_id[kind][id] = c

## Merges b into a: dictionaries key by key, lists of entries with ids by id, anything else
## replaced.
static func _merge(a: Dictionary, b: Dictionary) -> void:
	for k in b:
		var v: Variant = b[k]
		if a.get(k) is Dictionary and v is Dictionary:
			_merge(a[k], v)
		elif a.get(k) is Array and v is Array and _has_ids(a[k]) and _has_ids(v):
			for e in v:
				var found := false
				for old in a[k]:
					if old.id == e.id:
						_merge(old, e)
						found = true
						break
				if not found:
					a[k].append((e as Dictionary).duplicate(true))
		else:
			a[k] = v.duplicate(true) if (v is Dictionary or v is Array) else v

static func _has_ids(l: Array) -> bool:
	return not l.is_empty() and l[0] is Dictionary and (l[0] as Dictionary).has("id")

static func _read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var p: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return p if p is Dictionary else {}

func list(kind: String) -> Array:
	return lists.get(kind, [])

func get_entry(kind: String, id: String) -> Dictionary:
	return by_id.get(kind, {}).get(id, {})

func weapon(id: String) -> Dictionary:
	return get_entry("weapons", id)

func gear_item(id: String) -> Dictionary:
	return get_entry("gear", id)

## A weapon or a piece of gear.
func item(id: String) -> Dictionary:
	var w := weapon(id)
	return w if not w.is_empty() else gear_item(id)

func is_weapon(id: String) -> bool:
	return by_id.weapons.has(id)

func skill(id: String) -> Dictionary:
	return get_entry("skills", id)

func gang(id: String) -> Dictionary:
	return get_entry("gangs", id)

## A gang's fighter type, or an outsider type (any gang may hire those).
func fighter_type(gang_id: String, type_id: String) -> Dictionary:
	for t in gang(gang_id).get("types", []):
		if t.id == type_id:
			return t
	return get_entry("outsiders", type_id)

## The gang's type for a role (its first one).
func type_for_role(gang_id: String, role: String) -> Dictionary:
	for t in gang(gang_id).get("types", []):
		if t.role == role:
			return t
	return {}

func holding(id: String) -> Dictionary:
	return get_entry("holdings", id)

func scenario(id: String) -> Dictionary:
	return get_entry("scenarios", id)

func name_of(kind: String, id: String) -> String:
	return str(get_entry(kind, id).get("name", id))

func role_name(role: String) -> String:
	return str(info.get("roles", {}).get(role, role))

## Skills of a family, in the pack's order.
func family_skills(family: String) -> Array:
	var out: Array = []
	for s in list("skills"):
		if s.family == family:
			out.append(s.id)
	return out

func family_learned(family: String) -> bool:
	return bool(get_entry("families", family).get("learned", true))
