## Looks for banned terms in the repo's committed text. The terms come from the git-ignored
## private/banned_terms.txt, one per line (blank lines and lines starting with # skipped).
class_name TTBannedTerms
extends RefCounted

const LIST := "res://private/banned_terms.txt"
const SKIP_EXT := ["png", "jpg", "jpeg", "webp", "pdf", "ttf", "otf", "wav", "ogg", "mp3", "glb", "import", "uid"]

static func terms() -> Array:
	if not FileAccess.file_exists(LIST):
		return []
	var out: Array = []
	for line in FileAccess.get_file_as_string(LIST).split("\n"):
		var t := line.strip_edges()
		if t != "" and not t.begins_with("#"):
			out.append(t)
	return out

## Files git tracks or would add (not ignored), relative to the project. Without git: every
## file outside .godot/, data/ and private/.
static func files() -> Array:
	var root := ProjectSettings.globalize_path("res://")
	var out: Array = []
	var code := OS.execute("git", ["-C", root, "ls-files", "--cached", "--others", "--exclude-standard"], out, true)
	if code == 0 and not out.is_empty():
		var list: Array = []
		for f in str(out[0]).split("\n"):
			if f.strip_edges() != "":
				list.append(f.strip_edges())
		return list
	var walked: Array = []
	_walk("res://", "", walked)
	return walked

static func _walk(base: String, rel: String, out: Array) -> void:
	var d := DirAccess.open(base + rel)
	if d == null:
		return
	for f in d.get_files():
		out.append(rel + f)
	for sub in d.get_directories():
		if not (rel + sub) in [".godot", "data", "private", ".git"]:
			_walk(base, rel + sub + "/", out)

## Every place a term shows up in a text, as "line N: term". Case does not matter; a term
## matches whole words only.
static func scan_text(text: String, list: Array) -> Array:
	var hits: Array = []
	var lines := text.split("\n")
	for t in list:
		var re := RegEx.create_from_string("(?i)(?<![\\p{L}\\p{N}])" + _escape(t) + "(?![\\p{L}\\p{N}])")
		for i in lines.size():
			if re.search(lines[i]) != null:
				hits.append("line %d: %s" % [i + 1, t])
	return hits

static func _escape(t: String) -> String:
	var out := ""
	for ch in t:
		out += ("\\" + ch) if "\\^$.|?*+()[]{}".contains(ch) else ch
	return out

static func scan_repo(list: Array) -> Array:
	var hits: Array = []
	for f in files():
		if SKIP_EXT.has(f.get_extension().to_lower()):
			continue
		var text := FileAccess.get_file_as_string("res://" + f)
		for h in scan_text(text, list):
			hits.append("%s %s" % [f, h])
	return hits
