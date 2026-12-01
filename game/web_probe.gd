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

## Tables the generator makes here, hashed, to compare with the desktop's and the server's
## (the same code must give the same bytes everywhere): code, scenario, gangs.
const GEN_CODES := [["streets-tall-normal-36-3", "scrap", 2], ["yard-low-dense-36-4", "scrap", 3],
	["works-flat-sparse-30-5", "ambush", 2], ["ruins-tall-normal-48-6", "raid", 2], ["yard-tall-dense-36-21", "grab", 2],
	["streets-low-sparse-30-8", "hold", 4]]

func _ready() -> void:
	report("menu reached: renderer %s, %d rulesets (%s), %d tables" % [
		RenderingServer.get_current_rendering_method(), TTPacks.all().size(), ", ".join(TTPacks.ids()), TableMap.available().size()])
	var pack := TTPacks.default_pack()
	if pack == null or pack.generator().is_empty():
		return
	var teams: Array = (pack.setup_options().get("teams", []) as Array).map(func(t): return str(t.id))
	for g in GEN_CODES:
		var t0 := Time.get_ticks_msec()
		var pt := pack.preview_table({"layout": "gen:" + str(g[0]), "scenario": str(g[1]), "teams": teams.slice(0, int(g[2])), "seed": 1, "budget": 800})
		report("generated %s %s %d %s in %d ms" % [g[0], g[1], int(g[2]), JSON.stringify(pt.get("layout", {})).md5_text(), Time.get_ticks_msec() - t0])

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
