## How much of each raised piece of Turf's tables is reached from the ground by walking,
## stairs, ramps, ladders, steps down to 2" and gaps to 1" (no jump test, no face climbed),
## as TurfTableGen.reach_report counts it:
##   godot --headless -s res://tools/turf_reach.gd [-- tables=docks,market] [codes=yard-low-normal-36-1,...]
## Prints, per table, every piece with a place to stand over the ground: its highest place,
## the share reached, and whether the layout marks it cover only. Without tables= or codes=,
## every hand-made table. Exit 1 if a piece not marked cover only is not wholly reached.
extends SceneTree

func _init() -> void:
	var opt := {"tables": "", "codes": "", "zones": "edges"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var todo: Array = []
	if str(opt.tables) == "" and str(opt.codes) == "":
		for n in TurfMatch.table_names():
			todo.append([n, TurfMatch.load_table(n)])
	if str(opt.tables) != "":
		for n in str(opt.tables).split(",", false):
			todo.append([n, TurfMatch.load_table(n)])
	if str(opt.codes) != "":
		for code in str(opt.codes).split(",", false):
			var ch := TurfTableGen.parse(code)
			ch["zones"] = str(opt.zones)
			todo.append([code, TurfTableGen.layout(ch)])
	var bad := 0
	for item in todo:
		var rep := TurfTableGen.reach_report(item[1])
		var places := 0
		var reached := 0
		var lines: Array = []
		var ids: Array = rep.keys()
		ids.sort()
		for id in ids:
			var e: Dictionary = rep[id]
			places += int(e.places)
			reached += int(e.reached)
			var share := 100.0 * float(e.reached) / maxf(1.0, float(e.places))
			var flag := ""
			if bool(e.cover_only):
				flag = "  cover only"
			elif int(e.reached) < int(e.places):
				flag = "  NOT REACHED"
				bad += 1
			lines.append("  %-18s %5.2f\" up  %3.0f%% reached%s" % [id, float(e.top), share, flag])
		print("%s: %d of %d raised places reached (%.0f%%)" % [item[0], reached, places, 100.0 * reached / maxf(1.0, places)])
		for l in lines:
			print(l)
	quit(1 if bad > 0 else 0)
