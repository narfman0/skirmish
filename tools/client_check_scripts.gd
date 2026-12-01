## Loads every script under addons/, rulesets/, server/, game/, tools/ and tests/ and says which ones fail to compile (a dev
## aid: the import only reports the first error of each file).
##   tools/client_godot.sh --headless -s res://tools/client_check_scripts.gd
extends SceneTree

func _init() -> void:
	var bad := 0
	for dir in ["res://addons", "res://rulesets", "res://server", "res://game", "res://tools", "res://tests"]:
		bad += _walk(dir)
	print("%d scripts failed" % bad)
	quit(1 if bad > 0 else 0)

func _walk(dir: String) -> int:
	var bad := 0
	for d in DirAccess.get_directories_at(dir):
		bad += _walk(dir.path_join(d))
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") and dir.path_join(f) != get_script().resource_path:
			var s: GDScript = load(dir.path_join(f))
			if s == null or not s.can_instantiate():
				print("FAIL ", dir.path_join(f))
				bad += 1
	return bad
