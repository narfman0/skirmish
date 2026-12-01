## The game server, headless, from this project:
##   tools/server_run.sh [port]      (or: godot --headless -s res://server/server_main.gd -- port=47000)
## Options after --: port=<n> (default 47000), bind=<address> (default every address),
## record=<dir> (write each finished game there as <code>.json: seed, setup, commands and
## events, enough to replay it), quit_after=<n> (stop after n games have finished; tests).
## Runs until stopped (Ctrl-C, or the process killed).
extends SceneTree

var server := NetServer.new()
var quit_after := 0

func _initialize() -> void:
	# A frame every 5 ms at most: quick answers without spinning a core.
	Engine.max_fps = 200
	var opt := {"port": str(NetProtocol.DEFAULT_PORT), "bind": "*"}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	if opt.has("seed"):
		server.fixed_seed = int(opt.seed)
	server.record_dir = str(opt.get("record", ""))
	quit_after = int(opt.get("quit_after", "0"))
	var why := server.listen(int(opt.port), str(opt.bind))
	if why != "":
		printerr(why)
		quit(1)
		return

var _done_at := 0

func _process(_delta: float) -> bool:
	server.poll()
	if quit_after <= 0 or server.finished < quit_after:
		return false
	# Done: let the last packets reach the players, then stop once they have left (or
	# after half a minute).
	if _done_at == 0:
		_done_at = Time.get_ticks_msec()
	return server.peers.is_empty() or Time.get_ticks_msec() - _done_at > 30000

func _finalize() -> void:
	server.stop()
