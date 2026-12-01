## Table layouts kept as JSON files in a ruleset's directory (one layout per file, the
## format TTTerrain reads). Neutral: any ruleset points it at its own directory.
class_name TTLayouts
extends RefCounted

## Layout names in a directory (file names without .json), sorted.
static func names(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".json"):
			out.append(f.trim_suffix(".json"))
	out.sort()
	return out

## A layout by name, or {} if there is none.
static func load_layout(dir: String, layout_name: String) -> Dictionary:
	var path := "%s/%s.json" % [dir, layout_name]
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary):
		return {}
	var l: Dictionary = parsed
	if not l.has("id"):
		l["id"] = layout_name
	return l

## A random layout from the directory, picked with the given dice.
static func random_layout(dir: String, dice: TTDice) -> Dictionary:
	var n: Array = names(dir)
	if n.is_empty():
		return {}
	return load_layout(dir, dice.pick(n))
