## Finds the ruleset packs in the tree: every directory under res://rulesets/ with a
## `pack.gd` whose script extends TTPack. Nothing else names a pack: a pack whose directory
## is not there is simply not offered.
class_name TTPacks
extends RefCounted

const ROOT := "res://rulesets"

static var _found: Array = []
static var _scanned := false

## Every pack found, the default first, then by title.
static func all() -> Array:
	if not _scanned:
		_scanned = true
		_found = []
		var dirs: PackedStringArray = DirAccess.get_directories_at(ROOT) if DirAccess.dir_exists_absolute(ROOT) else PackedStringArray()
		for d in dirs:
			var path := ROOT.path_join(d).path_join("pack.gd")
			if not ResourceLoader.exists(path):
				continue
			var script: Variant = load(path)
			if not (script is GDScript):
				continue
			var p: Variant = (script as GDScript).new()
			if p is TTPack:
				_found.append(p)
		_found.sort_custom(func(a: TTPack, b: TTPack) -> bool:
			if a.is_default() != b.is_default():
				return a.is_default()
			return a.title() < b.title())
	return _found

static func ids() -> Array:
	return all().map(func(p: TTPack) -> String: return p.id())

## The pack with this id, or null.
static func get_pack(pack_id: String) -> TTPack:
	for p in all():
		if (p as TTPack).id() == pack_id:
			return p
	return null

## The pack to offer first: the one that says it is the default, else the first found.
static func default_pack() -> TTPack:
	var a := all()
	return a[0] if not a.is_empty() else null
