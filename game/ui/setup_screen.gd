## Setting up a battle, from what the ruleset says can be set up (TTPack.setup_options):
## the ruleset (when there is more than one), how many sides, the budget, the scenario,
## the table and the seed; for each side a team (gang), who plays it (you, the computer, or
## online the other player) and its roster: random (drawn from the seed exactly as the
## battle will draw it, so what is shown is what is played) or one built in the ruleset's
## own builder. It names no ruleset.
class_name SetupScreen
extends Control

signal start(config: Dictionary)
signal back

## Hosting a game on a server: each side is you, the computer or the other player, and the
## server rolls the seed (the field here is ignored).
var online := false

var packs: Array = []
var pack: TTPack
var opts: Dictionary = {}
var pack_pick: OptionButton
var sides_pick: OptionButton
var budget_edit: SpinBox
var seed_edit: SpinBox
var map_pick: OptionButton
var scen_pick: OptionButton
var scen_text: Label
var cols: BoxContainer
var status: Label
var start_btn: Button
var side_rows: Array = []
## A roster built by hand per side, or null for a random one.
var built: Array = []
var _layouts: Array = []
var _scens: Array = []
var _refreshing := false

func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.1, 0.12)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	packs = TTPacks.all()
	pack = TTPacks.default_pack()
	# On a compact (phone) screen everything scrolls as one column; otherwise the sides
	# share the height of the screen.
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	if UI.compact:
		var scroll := ScrollContainer.new()
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scroll.offset_left = 16
		scroll.offset_right = -16
		scroll.offset_top = 10
		scroll.offset_bottom = -64
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		add_child(scroll)
		root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(root)
	else:
		root.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.offset_left = 40
		root.offset_right = -40
		root.offset_top = 20
		root.offset_bottom = -20
		add_child(root)
	root.add_child(UI.label("Host an online game" if online else "New battle", 30, UI.ACCENT))
	var row1 := HFlowContainer.new()
	row1.add_theme_constant_override("h_separation", 10)
	row1.add_theme_constant_override("v_separation", 8)
	root.add_child(row1)
	if packs.size() > 1:
		row1.add_child(UI.label("Rules", 16))
		pack_pick = OptionButton.new()
		pack_pick.name = "PackPick"
		for p in packs:
			pack_pick.add_item((p as TTPack).title())
		pack_pick.select(packs.find(pack))
		pack_pick.item_selected.connect(func(i): pack = packs[i]; _build_for_pack())
		row1.add_child(pack_pick)
	row1.add_child(UI.label("Sides", 16))
	sides_pick = OptionButton.new()
	sides_pick.name = "SidesPick"
	sides_pick.item_selected.connect(func(_i): _build_sides())
	row1.add_child(sides_pick)
	row1.add_child(UI.label("Budget", 16))
	budget_edit = SpinBox.new()
	budget_edit.name = "Budget"
	budget_edit.custom_minimum_size.x = 110
	budget_edit.value_changed.connect(func(_v): _refresh())
	row1.add_child(budget_edit)
	row1.add_child(UI.label("Seed", 16))
	seed_edit = SpinBox.new()
	seed_edit.name = "Seed"
	seed_edit.min_value = 0
	seed_edit.max_value = 999999
	seed_edit.value = randi() % 1000
	seed_edit.custom_minimum_size.x = 120
	seed_edit.value_changed.connect(func(_v): _refresh())
	row1.add_child(seed_edit)
	row1.add_child(UI.button("Reroll", func(): seed_edit.value = randi() % 100000))
	var row2 := HFlowContainer.new()
	row2.add_theme_constant_override("h_separation", 10)
	row2.add_theme_constant_override("v_separation", 8)
	root.add_child(row2)
	row2.add_child(UI.label("Scenario", 16))
	scen_pick = OptionButton.new()
	scen_pick.name = "ScenarioPick"
	scen_pick.item_selected.connect(func(_i): _refresh())
	row2.add_child(scen_pick)
	row2.add_child(UI.label("Table", 16))
	map_pick = OptionButton.new()
	map_pick.name = "MapPick"
	map_pick.item_selected.connect(func(_i): _refresh())
	row2.add_child(map_pick)
	scen_text = UI.label("", 13, UI.DIM)
	scen_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(scen_text)
	cols = VBoxContainer.new() if UI.compact else HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 14)
	root.add_child(cols)
	status = UI.label("", 14, UI.DIM)
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	if UI.compact:
		# Always in reach under the scrolling lists.
		row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		row.offset_left = 16
		row.offset_right = -16
		row.offset_top = -58
		row.offset_bottom = -8
		add_child(row)
	else:
		root.add_child(row)
	row.add_child(UI.button("Back", func(): back.emit(), 120))
	start_btn = UI.button("Host the game" if online else "Start the battle", _start, 220)
	start_btn.name = "StartBtn"
	start_btn.add_theme_font_size_override("font_size", 18)
	row.add_child(start_btn)
	if pack == null:
		status.text = "No ruleset found under rulesets/."
		start_btn.disabled = true
		return
	_build_for_pack()

## Everything that depends on the ruleset: sides, budget, scenarios, tables, teams.
func _build_for_pack() -> void:
	_refreshing = true
	opts = pack.setup_options()
	var sr: Array = opts.get("sides", [2, 2])
	sides_pick.clear()
	var most := int(sr[1]) if not online else 2
	for n in range(int(sr[0]), most + 1):
		sides_pick.add_item("%d" % n)
	sides_pick.select(0)
	var bd: Dictionary = opts.get("budget", {})
	budget_edit.min_value = float(bd.get("min", 0))
	budget_edit.max_value = float(bd.get("max", 10000))
	budget_edit.step = float(bd.get("step", 1))
	budget_edit.value = float(bd.get("default", 400))
	budget_edit.prefix = ""
	budget_edit.tooltip_text = str(bd.get("word", "Budget"))
	_layouts = opts.get("layouts", [])
	map_pick.clear()
	map_pick.add_item("Random table")
	for l in _layouts:
		map_pick.add_item(str(l.name))
	map_pick.select(0)
	_refreshing = false
	_build_sides()

func side_count() -> int:
	var sr: Array = opts.get("sides", [2, 2])
	return int(sr[0]) + maxi(0, sides_pick.selected)

## The scenarios for this many sides, and a column per side.
func _build_sides() -> void:
	_refreshing = true
	var n := side_count()
	_scens = (opts.get("scenarios", []) as Array).filter(func(s): return n >= int(s.sides[0]) and n <= int(s.sides[1]))
	var keep := scen_pick.get_item_text(scen_pick.selected) if scen_pick.item_count > 0 else ""
	scen_pick.clear()
	scen_pick.add_item("Random scenario")
	for s in _scens:
		scen_pick.add_item(str(s.name))
	scen_pick.select(0)
	for i in scen_pick.item_count:
		if scen_pick.get_item_text(i) == keep:
			scen_pick.select(i)
	for c in cols.get_children():
		c.queue_free()
	side_rows = []
	built.resize(n)
	for side in n:
		cols.add_child(_side_column(side))
	_refreshing = false
	_refresh()

func _side_column(side: int) -> Control:
	var p := UI.panel()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	p.add_child(v)
	var teams: Array = opts.get("teams", [])
	var word := str(opts.get("team_word", "Team"))
	v.add_child(UI.label("%s %d" % [word, side + 1], 18, UI.side_color(side)))
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 6)
	v.add_child(h)
	var g := OptionButton.new()
	g.name = "Team%d" % side
	g.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for t in teams:
		g.add_item(str(t.name))
	if not teams.is_empty():
		g.select((side * 3 + 1) % teams.size())
	g.item_selected.connect(func(_i): built[side] = null; _refresh())
	h.add_child(g)
	var w := OptionButton.new()
	w.name = "Who%d" % side
	w.add_item("You")
	w.add_item("Computer")
	if online:
		w.add_item("Other player")
		w.select(0 if side == 0 else 2)
	else:
		w.select(0 if side == 0 else 1)
	w.item_selected.connect(func(_i): _refresh())
	h.add_child(w)
	var lm := HFlowContainer.new()
	lm.add_theme_constant_override("h_separation", 6)
	v.add_child(lm)
	var mode := UI.label("Random %s" % word.to_lower(), 14, UI.DIM)
	lm.add_child(mode)
	if bool(opts.get("builder", false)):
		lm.add_child(UI.button("Build / load…", func(): _open_builder(side)))
		lm.add_child(UI.button("Random", func(): built[side] = null; _refresh()))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 150 if UI.compact else 120
	v.add_child(sc)
	var l := UI.rich(13)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sc.add_child(l)
	side_rows.append({"team": g, "who": w, "mode": mode, "list": l})
	return p

func config() -> Dictionary:
	var teams: Array = []
	var humans: Array = []
	var team_list: Array = opts.get("teams", [])
	for r in side_rows:
		var gi: int = (r.team as OptionButton).selected
		teams.append(str(team_list[gi].id) if gi >= 0 and gi < team_list.size() else "")
		var wi: int = (r.who as OptionButton).selected
		humans.append(wi != 1 if online else wi == 0)
	var cfg := {"pack": pack.id(), "teams": teams, "humans": humans, "budget": int(budget_edit.value), "seed": int(seed_edit.value),
		"layout": "random" if map_pick.selected <= 0 else str(_layouts[map_pick.selected - 1].id),
		"scenario": "random" if scen_pick.selected <= 0 else str(_scens[scen_pick.selected - 1].id)}
	var rs: Array = []
	var any := false
	for i in side_rows.size():
		rs.append(built[i] if i < built.size() else null)
		any = any or (i < built.size() and built[i] != null)
	if any:
		cfg["rosters"] = rs
	if online:
		for i in side_rows.size():
			if (side_rows[i].who as OptionButton).selected == 0:
				cfg["side"] = i
	return cfg

## Online: exactly one side must be yours. "" or what is wrong.
func online_problem() -> String:
	if not online:
		return ""
	var mine := 0
	for r in side_rows:
		if (r.who as OptionButton).selected == 0:
			mine += 1
	return "" if mine == 1 else "Pick one side for yourself (the others are the computer's or the other player's)."

## The ruleset's own builder over this screen, for one side's team and budget.
func _open_builder(side: int) -> void:
	var cfg := config()
	var s: Object = pack.screen("builder", {"team": cfg.teams[side], "budget": cfg.budget, "roster": built[side] if built[side] != null else {}})
	if s == null or not (s is Control):
		return
	var c := s as Control
	c.connect("done", func(roster: Dictionary): _use_built(side, roster); c.queue_free())
	c.connect("cancelled", func(): c.queue_free())
	add_child(c)

## A roster from the builder: its team is picked to match (a loaded gang may be another).
func _use_built(side: int, roster: Dictionary) -> void:
	built[side] = roster
	var teams: Array = opts.get("teams", [])
	for i in teams.size():
		if str(teams[i].id) == str(roster.get("gang", roster.get("team", ""))):
			(side_rows[side].team as OptionButton).select(i)
	_refresh()

## Draws the battle as it will be played and shows each side's crew.
func _refresh() -> void:
	if _refreshing or pack == null or side_rows.is_empty():
		return
	var cfg := config()
	if scen_pick.selected > 0:
		scen_text.text = str(_scens[scen_pick.selected - 1].get("text", ""))
	else:
		scen_text.text = "A scenario for %d sides drawn by the seed." % side_count()
	var why := pack.setup_problem(cfg)
	if why == "":
		why = online_problem()
	var word := str(opts.get("team_word", "team")).to_lower()
	for i in side_rows.size():
		(side_rows[i].mode as Label).text = ("Built %s" % word) if built[i] != null else ("Random %s (the seed draws it)" % word)
	if why != "":
		status.text = why
		start_btn.disabled = true
		return
	start_btn.disabled = false
	var b := pack.setup_match(cfg)
	if b == null:
		status.text = "The ruleset could not set this up."
		start_btn.disabled = true
		return
	var v := pack.view(b)
	for side in side_rows.size():
		var t := ""
		var total := 0
		var n := 0
		for u in v.units:
			if int(u.side) != side:
				continue
			n += 1
			total += int(u.get("cost", 0))
			t += UI.paint(str(u.get("tip", u.name))) + "\n"
		t += "\n[b]%d in the crew, %d[/b]" % [n, total]
		(side_rows[side].list as RichTextLabel).text = t
	status.text = "The seed fixes the random gangs, the table, the scenario and every die rolled." if not online else \
		"Online: the server rolls the seed (random gangs are drawn from it) and tells it when the battle is over. A side marked Other player waits for whoever joins with the game's code."

func _start() -> void:
	if pack == null or start_btn.disabled or online_problem() != "":
		return
	start.emit(config())
