## Makes a table with the generator and keeps it as a hand-made one, to play by name and
## edit by hand:
##   godot --headless -s res://tools/turf_table_make.gd -- code=streets-tall-dense-36-4821
##       [zones=edges|corners|raid|ambush] [name=my_table] [title="My table"] [force=1]
##       [dir=res://rulesets/turf/tables]
## Prints what the checks said and how many tries it took, and writes <dir>/<name>.json in
## the layout format (docs/layouts.md), without the generator's note: from then on it is a
## table like the others. Without name= it only prints. A table made for corners suits two
## to four gangs; one made for edges, two.
extends SceneTree

func _init() -> void:
	var opt := {"code": "", "zones": "edges", "name": "", "title": "", "force": "0", "dir": "res://rulesets/turf/tables"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var ch := TurfTableGen.parse(str(opt.code))
	if ch.is_empty():
		printerr("not a table code: '%s' (place-height-crowd-size-seed, like streets-tall-dense-36-4821)" % opt.code)
		quit(2)
		return
	ch["zones"] = str(opt.zones)
	var r := TurfTableGen.make(ch)
	if (r.layout as Dictionary).is_empty():
		printerr("no table after %d tries: %s" % [r.tries, str(r.problems)])
		quit(1)
		return
	var l: Dictionary = r.layout
	print("%s for %s: %d pieces, made in %d tries, every check passed" % [TurfTableGen.title(ch), opt.zones, (l.pieces as Array).size(), r.tries])
	var name := str(opt.name)
	if name == "":
		print("(name=<id> keeps it as a table)")
		quit(0)
		return
	if not name.is_valid_filename() or name.contains(" "):
		printerr("name it with letters, digits and underscores: '%s'" % name)
		quit(2)
		return
	var path := "%s/%s.json" % [opt.dir, name]
	if FileAccess.file_exists(path) and opt.force != "1":
		printerr("%s is there already (force=1 overwrites it)" % path)
		quit(2)
		return
	l.erase("generated")
	l["id"] = name
	l["name"] = str(opt.title) if str(opt.title) != "" else name.capitalize()
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("can't write %s" % path)
		quit(1)
		return
	f.store_string(JSON.stringify(l, " ") + "\n")
	f.close()
	print("wrote ", ProjectSettings.globalize_path(path))
	quit(0)
