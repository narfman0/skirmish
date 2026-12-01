## A Turf campaign on screen (TurfPack.screen("campaign")): start one with two to six gangs
## (you or the computer for each), then each cycle in its steps (TurfCampaign): the
## challenges (who fights whom, the stake, the scenario, the table), the battles (yours on
## the table through the host's play_for, the computer's played out), what follows them
## (lasting harm, captives, pay, experience, standing), downtime (each of your fighters'
## task), and between cycles your gang's advances and the market (buy, sell, recruit, let
## go). Every gang's roster and holdings can be looked at. The campaign is saved after every
## step under user://, so the browser build keeps it too.
class_name TurfCampaignScreen
extends Control

signal back

const SAVE := "user://saves/turf_campaign.json"

## The client's root, which plays a battle for this screen (Main.play_for).
var host: Object
var c: Dictionary = {}
var message := ""
var _box: VBoxContainer
var _open := {}
var _last: Dictionary = {}
var _tasks := {}
var _start_rows: Array = []
var _cycles: SpinBox

func configure(ctx: Dictionary) -> void:
	host = ctx.get("host")
	c = ctx.get("campaign", {})

func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.09, 0.1, 0.12)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var sc := ScrollContainer.new()
	sc.name = "Scroll"
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.offset_left = 16 if UI.compact else 30
	sc.offset_right = -16 if UI.compact else -30
	sc.offset_top = 12
	sc.offset_bottom = -12
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_box = VBoxContainer.new()
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 10)
	sc.add_child(_box)
	if c.is_empty():
		_show_start()
	else:
		_show()

static func saved() -> Dictionary:
	if not FileAccess.file_exists(SAVE):
		return {}
	return TurfCampaign.load_text(FileAccess.get_file_as_string(SAVE))

func save() -> String:
	DirAccess.make_dir_recursive_absolute(SAVE.get_base_dir())
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f == null:
		return "can't write the save"
	f.store_string(TurfCampaign.save(c))
	f.close()
	return ""

func _data() -> TurfData:
	return TurfData.load_packs(c.get("packs", []))

func _clear() -> void:
	for ch in _box.get_children():
		ch.queue_free()

# ── Starting ─────────────────────────────────────────────────────────────────

func _show_start() -> void:
	_clear()
	_box.add_child(UI.label("Campaign", 30, UI.ACCENT))
	var intro := UI.label("Gangs fight over holdings for a run of cycles. Each cycle: challenges, battles, what follows them, downtime. Fighters gain experience, take lasting harm, and the gangs buy, sell and grow between cycles.", 15, UI.DIM)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(intro)
	var found := saved()
	if not found.is_empty():
		var b := UI.button("Continue the saved campaign (cycle %d of %d)" % [int(found.cycle) + 1, int(found.cycles)], func(): c = found; _show(), 440)
		b.name = "Continue"
		_box.add_child(b)
	var data := TurfData.base()
	var gangs := data.list("gangs")
	_start_rows = []
	for i in 6:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		_box.add_child(h)
		var on := CheckBox.new()
		on.button_pressed = i < 2
		on.text = "Gang %d" % (i + 1)
		on.add_theme_color_override("font_color", UI.side_color(i))
		h.add_child(on)
		var g := OptionButton.new()
		for x in gangs:
			g.add_item(str(x.name))
		g.select(i % gangs.size())
		h.add_child(g)
		var w := OptionButton.new()
		w.add_item("You")
		w.add_item("Computer")
		w.select(0 if i == 0 else 1)
		h.add_child(w)
		_start_rows.append([on, g, w])
	var row := HBoxContainer.new()
	_box.add_child(row)
	row.add_child(UI.label("Cycles ", 16))
	_cycles = SpinBox.new()
	_cycles.min_value = 2
	_cycles.max_value = 12
	_cycles.value = 6
	row.add_child(_cycles)
	var go := UI.button("Start a new campaign", _start_new, 300)
	go.name = "StartCampaign"
	_box.add_child(go)
	if message != "":
		_box.add_child(UI.label(message, 15, Looks.BAD))
		message = ""
	_box.add_child(UI.button("Back", func(): back.emit(), 160))

func _start_new() -> void:
	var data := TurfData.base()
	var gangs := data.list("gangs")
	var ids: Array = []
	var humans: Array = []
	for r in _start_rows:
		if (r[0] as CheckBox).button_pressed:
			ids.append(str(gangs[(r[1] as OptionButton).selected].id))
			humans.append((r[2] as OptionButton).selected == 0)
	if ids.size() < 2:
		message = "A campaign needs at least two gangs."
		_show_start()
		return
	start_new(ids, humans, randi() % 100000, int(_cycles.value))

## Starts a campaign: random legal gangs at the campaign budget.
func start_new(ids: Array, humans: Array, seed_value: int, cycles: int = 6) -> void:
	c = TurfCampaign.start(ids, {"seed": seed_value, "cycles": cycles, "humans": humans})
	_last = {}
	save()
	_show()

# ── The campaign as it stands ────────────────────────────────────────────────

func _person_gangs() -> Array:
	var out: Array = []
	for i in (c.gangs as Array).size():
		if bool(c.gangs[i].get("human", false)):
			out.append(i)
	return out

func _gang_name(i: int) -> String:
	return "[color=#%s][b]%s[/b][/color]" % [UI.hex(UI.side_color(i)), str(c.gangs[i].name)]

func _show() -> void:
	_clear()
	var over := bool(c.get("over", false))
	var head := "Campaign: cycle %d of %d · %s" % [mini(int(c.cycle) + 1, int(c.cycles)), int(c.cycles), PHASE_WORDS.get(str(c.phase), str(c.phase))] if not over else "Campaign over"
	_box.add_child(UI.label(head, 26, UI.ACCENT))
	if over:
		var w := int(c.get("winner", -1))
		var t := UI.rich(20)
		t.text = ("%s win the campaign" % _gang_name(w)) if w >= 0 else "The campaign ends undecided"
		_box.add_child(t)
	if message != "":
		_box.add_child(UI.label(message, 15, Looks.WARN))
		message = ""
	if not _last.is_empty():
		_box.add_child(_step_panel(_last))
	_box.add_child(_standings())
	if not over:
		_box.add_child(_next_panel())
	for i in (c.gangs as Array).size():
		_box.add_child(_gang_panel(i))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	_box.add_child(row)
	row.add_child(UI.button("Save", func(): var why := save(); message = "Saved." if why == "" else why; _show(), 120))
	row.add_child(UI.button("New campaign", func(): c = {}; _show_start(), 160))
	row.add_child(UI.button("Main menu", func(): back.emit(), 160))

const PHASE_WORDS := {"challenges": "challenges next", "battles": "battles", "aftermath": "after the battles", "downtime": "downtime"}

func _standings() -> Control:
	var p := UI.panel()
	var t := UI.rich(14)
	t.fit_content = true
	t.custom_minimum_size.x = 600
	var data := _data()
	var s := "[b]Standing[/b]\n"
	var order: Array = range((c.gangs as Array).size())
	order.sort_custom(func(a, b): return int(c.gangs[a].standing) > int(c.gangs[b].standing))
	for i in order:
		var g: Dictionary = c.gangs[i]
		s += "%s  %d  [color=#%s](%dW %dD %dL · %d %s · worth %d · %d holdings · %d fighters)%s[/color]\n" % [_gang_name(i), int(g.standing), UI.hex(UI.DIM),
			int(g.wins), int(g.draws), int(g.losses), int(g.funds), str(data.info.get("money", "funds")), TurfGang.cost(g, data),
			(g.holdings as Array).size(), (g.fighters as Array).size(), "  you" if bool(g.get("human", false)) else ""]
	var un: Array = (c.unclaimed as Array).map(func(h): return str(data.holding(h.kind).get("name", h.kind)))
	s += "Unclaimed holdings: %s" % (", ".join(un) if not un.is_empty() else "none")
	t.text = s
	p.add_child(t)
	return p

## What comes next, as buttons.
func _next_panel() -> Control:
	var p := UI.panel()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	match str(c.phase):
		"challenges":
			for gi in _person_gangs():
				v.add_child(_market(gi))
			var b := UI.button("Make the challenges", func(): _step(), 300)
			b.name = "Step"
			v.add_child(b)
		"battles":
			var t := UI.rich(14)
			t.fit_content = true
			var s := "[b]This cycle's battles[/b]\n"
			for k in (c.pending as Array).size():
				var bt: Dictionary = c.pending[k]
				var done := bt.has("result")
				s += "%s%s challenges %s for %s: %s on %s%s\n" % ["✓ " if done else ("→ " if k == int(c.next) else "   "), _gang_name(int(bt.challenger)), _gang_name(int(bt.other)),
					_stake_words(bt.stake), str(_data().scenario(bt.scenario).get("name", bt.scenario)), str(TurfMatch.load_table(bt.table).get("name", bt.table)),
					("  — " + _result_words(bt.result)) if done else ""]
			t.text = s
			v.add_child(t)
			var nxt: Dictionary = c.pending[int(c.next)]
			var mine := bool(c.gangs[int(nxt.challenger)].get("human", false)) or bool(c.gangs[int(nxt.other)].get("human", false))
			var b := UI.button("Play the next battle on the table" if mine else "Let the computer play the next battle", _battle, 360)
			b.name = "Step"
			v.add_child(b)
		"aftermath":
			var b := UI.button("After the battles: harm, captives, pay, experience", func(): _step(), 420)
			b.name = "Step"
			v.add_child(b)
		"downtime":
			for gi in _person_gangs():
				v.add_child(_tasks_panel(gi))
			var b := UI.button("Downtime: tasks, income, upkeep", _downtime, 360)
			b.name = "Step"
			v.add_child(b)
	return p

func _stake_words(h: Dictionary) -> String:
	if h.is_empty():
		return "nothing"
	return str(_data().holding(h.kind).get("name", h.kind))

func _result_words(r: Dictionary) -> String:
	var w := int(r.get("winner", -1))
	return ("%s won" % _gang_name(w)) if w >= 0 else "a draw"

func _step() -> void:
	_last = TurfCampaign.step(c)
	save()
	_show()

func _downtime() -> void:
	for gi in _tasks:
		c.gangs[int(gi)]["tasks"] = _tasks[gi]
	_tasks = {}
	_step()

## The next battle: the person's on the table, the computer's played out at once.
func _battle() -> void:
	if str(c.phase) != "battles" or int(c.next) >= (c.pending as Array).size():
		_show()
		return
	var nxt: Dictionary = c.pending[int(c.next)]
	var humans := [bool(c.gangs[int(nxt.challenger)].get("human", false)), bool(c.gangs[int(nxt.other)].get("human", false))]
	if not humans.has(true) or host == null:
		_step()
		return
	var b := TurfCampaign.begin_battle(c, {"space": TableSpace.new(), "humans": humans})
	var p := TTPacks.get_pack("turf")
	var session := LocalSession.wrap(p, b, humans, {"seed": int(nxt.seed)})
	save()
	host.call("play_for", self, session, _after_battle)

func _after_battle(session: GameSession) -> void:
	var ls := session as LocalSession
	if ls == null or not ls.battle.over:
		c = saved()
		message = "The battle was left unfinished: the campaign is as it was saved before it."
		_show()
		return
	_last = TurfCampaign.finish_battle(c, ls.battle, ls.refused)
	c.log.append(_last)
	save()
	_show()

func _step_panel(s: Dictionary) -> Control:
	var p := UI.panel()
	var t := UI.rich(14)
	t.fit_content = true
	var txt := ""
	match str(s.get("step", "")):
		"challenges":
			txt = "[b]Challenges made[/b]: %d %s this cycle.%s" % [int(s.battles), "battle" if int(s.battles) == 1 else "battles", ("  %s sits it out (+%d)." % [_gang_name(int(s.bye)), TurfCampaign.BYE_PAY]) if int(s.bye) >= 0 else ""]
		"battle":
			var w := int(s.get("winner", -1))
			txt = "[b]Battle over[/b]: %s after %d rounds." % [("%s won" % _gang_name(w)) if w >= 0 else "a draw", int(s.get("rounds", 0))]
		_:
			txt = "[b]%s[/b]" % str(s.get("step", "")).capitalize()
	var notes: Array = s.get("notes", [])
	for n in notes.slice(0, 40):
		txt += "\n· " + str(n)
	t.text = txt
	p.add_child(t)
	return p

# ── A gang: roster and holdings ──────────────────────────────────────────────

func _gang_panel(i: int) -> Control:
	var g: Dictionary = c.gangs[i]
	var data := _data()
	var p := UI.panel()
	var v := VBoxContainer.new()
	p.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var title := UI.rich(17)
	title.fit_content = true
	title.custom_minimum_size.x = 420
	title.text = "%s  [color=#%s]%s · %d %s[/color]" % [_gang_name(i), UI.hex(UI.DIM), str(data.gang(g.gang).get("name", g.gang)), int(g.funds), str(data.info.get("money", "funds"))]
	h.add_child(title)
	var key := str(i)
	h.add_child(UI.button("Hide" if _open.get(key, bool(g.get("human", false))) else "Roster and holdings", func(): _open[key] = not _open.get(key, bool(g.get("human", false))); _show()))
	if not _open.get(key, bool(g.get("human", false))):
		return p
	var hs: Array = (g.holdings as Array).map(func(x): var hd := data.holding(x.kind); return "%s (%s)" % [str(hd.get("name", x.kind)), str(hd.get("text", hd.get("perk", "")))])
	var hl := UI.label("Holdings: " + (", ".join(hs) if not hs.is_empty() else "none"), 13, UI.TEXT)
	hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hl)
	for e in g.fighters:
		var t := TurfGang.type_of(g, e, data)
		var st := TurfGang.stats_of(g, e, data)
		var bits: Array = []
		if int(e.get("captive", -1)) >= 0:
			bits.append("[color=#%s]captive of %s[/color]" % [UI.hex(Looks.BAD), str(c.gangs[int(e.captive)].name)])
		if bool(e.get("laid_up", false)):
			bits.append("[color=#%s]laid up[/color]" % UI.hex(Looks.WARN))
		var harm: Array = (e.get("harm", {}) as Dictionary).keys()
		if not harm.is_empty():
			bits.append("[color=#%s]harm: %s[/color]" % [UI.hex(Looks.BAD), ", ".join(harm)])
		var skills: Array = (t.get("skills", []) as Array) + (e.get("skills", []) as Array)
		var r := UI.rich(13)
		r.fit_content = true
		r.text = "[b]%s[/b] [color=#%s]%s · %d XP (%d earned) · %d advances · worth %d[/color] %s\n   M%d A%d+ F%d+ B%d H%d N%d+  ·  %s%s" % [str(e.name), UI.hex(UI.DIM),
			str(t.get("name", e.type)), int(e.get("xp", 0)), int(e.get("xp_total", 0)), int(e.get("advances", 0)), TurfGang.fighter_cost(g, e, data), " ".join(bits),
			int(st.move), int(st.aim), int(st.fight), int(st.body), int(st.health), int(st.nerve),
			", ".join(TurfGang.gear_of(g, e, data).map(func(x): return str(data.item(x).get("name", x)))),
			("  ·  " + ", ".join(skills.map(func(x): return str(data.skill(x).get("name", x))))) if not skills.is_empty() else ""]
		v.add_child(r)
	return p

# ── Downtime tasks ───────────────────────────────────────────────────────────

func _tasks_panel(gi: int) -> Control:
	var g: Dictionary = c.gangs[gi]
	var data := _data()
	var p := VBoxContainer.new()
	var head := UI.rich(15)
	head.fit_content = true
	head.text = "%s: each fighter's task this downtime (holdings pay only if worked)" % _gang_name(gi)
	p.add_child(head)
	if not _tasks.has(gi):
		_tasks[gi] = TurfCampaign.ai_tasks_for(c, gi)
	var tasks: Dictionary = _tasks[gi]
	for e in g.fighters:
		if int(e.get("captive", -1)) >= 0:
			continue
		var uid := str(e.uid)
		var h := HBoxContainer.new()
		p.add_child(h)
		var nl := UI.label(str(e.name), 14, UI.TEXT)
		nl.custom_minimum_size.x = 160
		h.add_child(nl)
		var ob := OptionButton.new()
		var opts: Array = []
		if bool(e.get("laid_up", false)):
			opts.append({"kind": "heal"})
		else:
			for hd in g.holdings:
				opts.append({"kind": "work", "holding_kind": hd.kind})
			opts.append({"kind": "trade"})
			opts.append({"kind": "train"})
		var cur: Dictionary = tasks.get(uid, opts[0] if not opts.is_empty() else {})
		for k in opts.size():
			var o: Dictionary = opts[k]
			ob.add_item({"heal": "See a healer (%d)" % TurfCampaign.HEALER, "trade": "Trade (find rare items)", "train": "Train (+XP)"}.get(o.kind, "Work %s" % str(data.holding(str(o.get("holding_kind", ""))).get("name", ""))))
			if str(o.kind) == str(cur.get("kind", "")) and str(o.get("holding_kind", "")) == str(cur.get("holding_kind", "")):
				ob.select(k)
		ob.item_selected.connect(func(k): tasks[uid] = opts[k])
		h.add_child(ob)
	return p

# ── Between cycles: advances and the market ──────────────────────────────────

func _market(gi: int) -> Control:
	var g: Dictionary = c.gangs[gi]
	var data := _data()
	var v := VBoxContainer.new()
	var head := UI.rich(15)
	head.fit_content = true
	head.text = "%s: advances and the market  [color=#%s](%d %s; rare items up to rarity %d this time)[/color]" % [_gang_name(gi), UI.hex(UI.DIM), int(g.funds), str(data.info.get("money", "funds")), int(g.get("find", 0))]
	v.add_child(head)
	var why := TurfCampaign.roster_problems(c, gi)
	if not why.is_empty():
		v.add_child(UI.label("Problems: " + "; ".join(why), 13, Looks.BAD))
	for e in g.fighters:
		if int(e.get("captive", -1)) >= 0:
			continue
		var uid := str(e.uid)
		var row := HFlowContainer.new()
		row.add_theme_constant_override("h_separation", 4)
		v.add_child(row)
		row.add_child(UI.label("%s (%d XP):" % [str(e.name), int(e.get("xp", 0))], 13, UI.TEXT))
		for opt in TurfCampaign.advance_options(c, gi, e):
			if int(e.get("xp", 0)) < int(opt.cost):
				continue
			var o: Dictionary = opt
			var label := ""
			match str(o.kind):
				"stat":
					label = "+%s" % str(data.info.get("stats", {}).get(o.stat, o.stat))
				"skill":
					label = str(data.skill(o.skill).get("name", o.skill))
				"random":
					label = "random %s skill" % str(o.family)
			var b := UI.button("%s (%d XP)" % [label, int(o.cost)], func(): _advance(gi, uid, o))
			b.add_theme_font_size_override("font_size", 12)
			row.add_child(b)
		for it in TurfGang.gear_of(g, e, data):
			if str(TurfGang.type_of(g, e, data).get("role", "")) == "outsider":
				break
			var iid := str(it)
			var b := UI.button("sell %s" % str(data.item(iid).get("name", iid)), func(): _act(TurfCampaign.sell(c, gi, _entry(gi, uid), iid)))
			b.add_theme_font_size_override("font_size", 12)
			row.add_child(b)
		var buy := OptionButton.new()
		buy.add_item("buy…")
		var items: Array = []
		for iid in TurfGang.allowed(g, TurfGang.type_of(g, e, data), data):
			if TurfCampaign.buy_check(c, gi, e, str(iid)) == "":
				items.append(str(iid))
				buy.add_item("%s (%d)" % [str(data.item(str(iid)).name), int(data.item(str(iid)).cost)])
		buy.item_selected.connect(func(k): if k > 0: _act(TurfCampaign.buy(c, gi, _entry(gi, uid), items[k - 1])))
		buy.disabled = items.is_empty()
		row.add_child(buy)
		var x := UI.button("let go", func(): _act(TurfCampaign.release(c, gi, uid)))
		x.add_theme_font_size_override("font_size", 12)
		row.add_child(x)
	var rec := HFlowContainer.new()
	rec.add_theme_constant_override("h_separation", 4)
	v.add_child(rec)
	rec.add_child(UI.label("Recruit:", 13, UI.ACCENT))
	for t in data.gang(g.gang).get("types", []) + data.list("outsiders"):
		var tid := str(t.id)
		var b := UI.button("%s (%d)" % [str(t.name), int(t.cost)], func(): var r := TurfCampaign.recruit(c, gi, tid); _act(str(r.get("error", ""))))
		b.add_theme_font_size_override("font_size", 12)
		b.disabled = int(g.funds) < int(t.cost) - 10
		rec.add_child(b)
	return v

func _entry(gi: int, uid: String) -> Dictionary:
	for e in c.gangs[gi].fighters:
		if str(e.uid) == uid:
			return e
	return {}

func _advance(gi: int, uid: String, opt: Dictionary) -> void:
	var d := TTPlain.dice_from(c.dice)
	var got := TurfCampaign.take_advance(c, gi, _entry(gi, uid), opt, d)
	c["dice"] = TTPlain.dice_data(d)
	message = ("%s: %s" % [str(_entry(gi, uid).get("name", "")), got]) if got != "" else "Not enough XP"
	save()
	_show()

func _act(why: String) -> void:
	message = why
	save()
	_show()
