## Compiles every Turf script (and the engine's) and reports the first error of each:
##   godot --headless -s res://tools/turf_check_scripts.gd
extends SceneTree

func _init() -> void:
	var bad := 0
	var files: Array = []
	for dir in ["res://addons/tabletop", "res://rulesets/turf"]:
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				files.append(dir + "/" + f)
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_turf") and f.ends_with(".gd"):
			files.append("res://tests/" + f)
	for f in DirAccess.get_files_at("res://tools"):
		if f.begins_with("turf_") and f.ends_with(".gd"):
			files.append("res://tools/" + f)
	for path in files:
		var s: GDScript = load(path)
		if s == null or not s.can_instantiate():
			print("BAD %s" % path)
			bad += 1
	print("%d scripts, %d bad" % [files.size(), bad])
	print("ALL PASS" if bad == 0 else "FAILED")
	quit(0 if bad == 0 else 1)
