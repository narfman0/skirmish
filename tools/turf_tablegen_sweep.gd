## Makes many generated tables and checks each (TurfTableGen.make runs every check):
##   godot --headless -s res://tools/turf_tablegen_sweep.gd -- seeds=500 [from=1]
##       [kind=a,b] [height=..] [crowd=..] [size=..] [zones=..] [shard=i/n] [same=1]
## Every combination of the choices given (all of each by default), seeds from..from+n-1.
## Prints a line per combination (made, failed, tries mean and most, ms mean and most) and
## one RESULT line. same=1 also makes each table twice and compares the bytes; each table's
## md5 goes to the HASH lines (to compare across processes and platforms). skip=<file>:
## combinations already done, one "kind-height-crowd-size|zones" a line (from COMBO lines).
extends SceneTree

func _init() -> void:
	var opt := {"seeds": "500", "from": "1", "kind": ",".join(TurfTableGen.KINDS), "height": ",".join(TurfTableGen.HEIGHTS),
		"crowd": ",".join(TurfTableGen.CROWDS), "size": "30,36,48", "zones": ",".join(TurfTableGen.ZONE_KINDS), "shard": "0/1", "same": "0", "hashes": "0"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var combos: Array = []
	for k in str(opt.kind).split(","):
		for h in str(opt.height).split(","):
			for c in str(opt.crowd).split(","):
				for s in str(opt.size).split(","):
					for z in str(opt.zones).split(","):
						combos.append({"kind": k, "height": h, "crowd": c, "size": int(s), "zones": z})
	if opt.has("skip"):
		var done := {}
		for line in FileAccess.get_file_as_string(str(opt.skip)).split("\n"):
			if line.strip_edges() != "":
				done[line.strip_edges()] = true
		combos = combos.filter(func(cb): return not done.has("%s-%s-%s-%d|%s" % [cb.kind, cb.height, cb.crowd, cb.size, cb.zones]))
	var sh := str(opt.shard).split("/")
	var si := int(sh[0])
	var sn := maxi(1, int(sh[1]))
	var made := 0
	var failed := 0
	var differ := 0
	var tries_all: Array = []
	var t_all := Time.get_ticks_msec()
	for ci in combos.size():
		if ci % sn != si:
			continue
		var ch: Dictionary = combos[ci]
		var ok := 0
		var bad := 0
		var tries := 0
		var most := 0
		var ms := 0
		var ms_most := 0
		for k in int(opt.seeds):
			var c2 := ch.duplicate()
			c2["seed"] = int(opt.from) + k
			var t0 := Time.get_ticks_msec()
			var r := TurfTableGen.make_fresh(c2)
			var dt := Time.get_ticks_msec() - t0
			ms += dt
			ms_most = maxi(ms_most, dt)
			tries += int(r.tries)
			most = maxi(most, int(r.tries))
			tries_all.append(int(r.tries))
			if (r.layout as Dictionary).is_empty():
				bad += 1
				print("FAILED %s %s: %s" % [TurfTableGen.code_of(c2), ch.zones, str(r.problems)])
				continue
			ok += 1
			var text := JSON.stringify(r.layout)
			if opt.hashes == "1":
				print("HASH %s %s %s" % [TurfTableGen.code_of(c2), ch.zones, text.md5_text()])
			if opt.same == "1" and JSON.stringify(TurfTableGen.make_fresh(c2).layout) != text:
				differ += 1
				print("DIFFERS %s %s" % [TurfTableGen.code_of(c2), ch.zones])
		made += ok
		failed += bad
		var n := maxi(1, ok + bad)
		print("COMBO %s-%s-%s-%d %s: made %d failed %d, tries mean %.2f most %d, ms mean %d most %d" % [ch.kind, ch.height, ch.crowd, ch.size, ch.zones, ok, bad, float(tries) / n, most, ms / n, ms_most])
	tries_all.sort()
	var p99: int = tries_all[mini(tries_all.size() - 1, int(tries_all.size() * 0.99))] if not tries_all.is_empty() else 0
	print("RESULT made %d failed %d differ %d tries p99 %d, %d s" % [made, failed, differ, p99, (Time.get_ticks_msec() - t_all) / 1000])
	quit(1 if failed > 0 or differ > 0 else 0)
