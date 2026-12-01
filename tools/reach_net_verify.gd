## Checks an online match played by tools/reach_net_play.sh: the server's record replays
## from its seed, gangs and commands to the same events, and each client was shown exactly
## those events and ended on the same score.
##   godot --headless -s res://tools/reach_net_verify.gd -- dir=<shared dir> record=<server record dir>
extends SceneTree

func _initialize() -> void:
	var opt := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var fails: Array = []
	var recs := DirAccess.get_files_at(str(opt.record))
	if recs.is_empty():
		print("VERIFY FAIL no game record")
		quit(1)
		return
	var rec: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(str(opt.record).path_join(recs[0])))
	var pack := TTPacks.get_pack(str(rec.get("ruleset", "")))
	if pack == null:
		print("VERIFY FAIL this tree has no ruleset %s" % str(rec.get("ruleset", "")))
		quit(1)
		return
	var b := pack.replay(rec.setup, rec.commands, {"table": rec.get("layout", ""), "layout": rec.get("layout", ""), "books": rec.get("books", []), "space": TableSpace.new()})
	var replayed := JSON.stringify(NetProtocol.plain(TTPlain.plain(b.events, false)))
	var served := JSON.stringify(NetProtocol.plain(rec.events))
	if replayed != served:
		fails.append("the replay of seed %d + gangs + %d commands differs from the server's battle" % [int(rec.seed), rec.commands.size()])
	if not b.over:
		fails.append("the replay does not end")
	var score := str(pack.view(b).get("score_text", ""))
	for role in ["host", "join"]:
		var path := str(opt.dir).path_join(role + ".json")
		if not FileAccess.file_exists(path):
			fails.append("%s wrote no result" % role)
			continue
		var c: Dictionary = NetProtocol.plain(JSON.parse_string(FileAccess.get_file_as_string(path)))
		if c.get("events") == null:
			pass  # a browser client reports no events (tools/reach_web_check.cjs)
		elif JSON.stringify(c.events) != served:
			fails.append("%s was shown %d events, the server had %d" % [role, c.events.size(), rec.events.size()])
		if str(c.state.get("score_text", "")) != score:
			fails.append("%s ended on score %s, the replay on %s" % [role, str(c.state.get("score_text", "")), score])
		if int(c.get("seed", -1)) != int(rec.seed):
			fails.append("%s was told seed %s, the server used %d" % [role, str(c.seed), int(rec.seed)])
		print("%s: side %d, %d orders, %d answers, %s events, score %s" % [role, int(c.side), int(c.get("orders", 0)), int(c.get("answers", 0)), str(c.events.size()) if c.get("events") != null else "?", str(c.state.get("score_text", ""))])
	print("game %s: seed %d, %d commands, %d events, replay %s" % [rec.code, int(rec.seed), rec.commands.size(), rec.events.size(), "equal" if replayed == served else "DIFFERENT"])
	for f in fails:
		print("FAIL ", f)
	print("ALL PASS" if fails.is_empty() else "FAILED")
	quit(0 if fails.is_empty() else 1)
