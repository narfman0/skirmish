## Runs every test headless: tests/test_*.gd, and each ruleset pack's own under
## rulesets/<pack>/tests/ (a pack that is not in the tree has none):
##   godot --headless -s res://tools/run_tests.gd [-- name_filter]
## A run passes on exit 0, the line ALL PASS, and no SCRIPT ERROR anywhere in its output.
extends SceneTree

func _init() -> void:
	var only := ""
	for a in OS.get_cmdline_user_args():
		only = a
	var files: Array = []
	var dirs: Array = ["res://tests"]
	for d in DirAccess.get_directories_at("res://rulesets"):
		if DirAccess.dir_exists_absolute("res://rulesets/%s/tests" % d):
			dirs.append("res://rulesets/%s/tests" % d)
	for dir in dirs:
		var here: Array = []
		for f in DirAccess.get_files_at(dir):
			if f.begins_with("test_") and f.ends_with(".gd") and (only == "" or f.contains(only)):
				here.append(f)
		here.sort()
		for f in here:
			files.append(dir.path_join(f))
	var failed := 0
	var checks := 0
	var tests := 0
	for f in files:
		var script: GDScript = load(f)
		if script == null or not script.can_instantiate():
			print("FAIL %s: does not load" % f)
			failed += 1
			continue
		var file_fail := 0
		var file_checks := 0
		for m in script.get_script_method_list():
			if not str(m.name).begins_with("test_"):
				continue
			var t: TTTest = script.new()
			t.current = m.name
			t.call(m.name)
			tests += 1
			if t.checks == 0:
				t.failures.append("%s: made no checks" % m.name)
			file_checks += t.checks
			file_fail += t.failures.size()
			for msg in t.failures:
				print("  FAIL %s" % msg)
		print("%s %s: %d checks" % ["ok  " if file_fail == 0 else "FAIL", str(f).trim_prefix("res://tests/").trim_prefix("res://"), file_checks])
		failed += file_fail
		checks += file_checks
	print("%d tests, %d checks, %d failed" % [tests, checks, failed])
	print("ALL PASS" if failed == 0 and tests > 0 else "FAILED")
	quit(0 if failed == 0 and tests > 0 else 1)
