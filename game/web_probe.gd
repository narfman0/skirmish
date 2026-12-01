## For proving a web build without a person at the browser: opened with ?probe=1, the
## build reports what it reaches (menu, a battle started, each round, the result, any
## engine error) by POSTing lines to /log on the server that served it (tools/web_serve.sh
## writes them to export/web-probe.log), and plays a computer-against-computer battle.
class_name WebProbe
extends Node

var main: Main
var _round := -1
var _done := false
var _t := 0.0

static func wanted() -> bool:
	if not OS.has_feature("web"):
		return false
	var q: Variant = JavaScriptBridge.eval("window.location.search", true)
	return q is String and (q as String).contains("probe=1")

static func report(msg: String) -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("fetch('/log', {method: 'POST', body: %s}).catch(function(){})" % JSON.stringify(msg), true)
	print("probe: ", msg)

func _ready() -> void:
	report("menu reached: renderer %s, %d rulesets (%s), %d tables" % [
		RenderingServer.get_current_rendering_method(), TTPacks.all().size(), ", ".join(TTPacks.ids()), TableMap.available().size()])

func _process(delta: float) -> void:
	_t += delta
	if _done:
		return
	var p := main.screen as PlayScreen
	if p == null:
		if _t > 3.0:
			_t = 0.0
			main._on_menu("watch")
			var q := main.screen as PlayScreen
			if q != null:
				q.speed_i = 2
				report("battle started: %s vs %s on %s, seed %d" % [q.names[0], q.names[1], q.session.info.map, int(q.session.info.seed)])
			else:
				report("could not start a battle")
				_done = true
		return
	var r := int(p.st.get("round", 0))
	if r != _round and r > 0:
		_round = r
		report("round %d" % r)
	if p.ended:
		_done = true
		var ls := p.session as LocalSession
		report("battle over: winner %d, score %s, refused %d, rejected %d" % [int(p.st.winner), str(p.st.get("score_text", "")), ls.refused, p.errors.size()])
