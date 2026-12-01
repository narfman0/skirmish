## Building a Turf gang before a battle (TurfPack.screen("builder")): add fighters of the
## gang's types (and outsiders), name them, buy each one's gear from the armoury, and see
## the cost and every gang-building rule the roster breaks, with its reason, as it
## changes (TurfGang.check). A random legal gang at the budget, save and load (under
## user://gangs/, which the browser build keeps too). Emits done(roster) or cancelled.
class_name TurfGangScreen
extends Control

signal done(roster: Dictionary)
signal cancelled

const SAVE_DIR := "user://gangs"

var data: TurfData
var roster: Dictionary = {}
var budget := TurfGang.ONE_OFF_BUDGET
var picked := ""
var _list: VBoxContainer
var _add: VBoxContainer
var _gear: VBoxContainer
var _status: RichTextLabel
var _title: Label
var _use: Button
var _loads: HFlowContainer
var _gang_pick: OptionButton

func configure(ctx: Dictionary) -> void:
	data = TurfData.base()
	budget = int(ctx.get("budget", TurfGang.ONE_OFF_BUDGET))
	var r: Dictionary = ctx.get("roster", {})
	if r.is_empty() or not r.has("fighters"):
		roster = {"gang": str(ctx.get("team", "bruisers")), "name": "", "fighters": []}
		_name_gang()
	else:
		roster = r.duplicate(true)

func _ready() -> void:
	if data == null:
		configure({})
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bg := ColorRect.new()
	bg.color = Color(0.08, 0.09, 0.11, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 16 if UI.compact else 30
	root.offset_right = -16 if UI.compact else -30
	root.offset_top = 10 if UI.compact else 18
	root.offset_bottom = -10 if UI.compact else -18
	root.add_theme_constant_override("separation", 8)
	add_child(root)
	var head := HFlowContainer.new()
	head.add_theme_constant_override("h_separation", 10)
	root.add_child(head)
	_title = UI.label("", 24 if UI.compact else 28, UI.ACCENT)
	head.add_child(_title)
	_gang_pick = OptionButton.new()
	_gang_pick.name = "GangPick"
	for g in data.list("gangs"):
		_gang_pick.add_item(str(g.name))
	_gang_pick.item_selected.connect(_change_gang)
	head.add_child(_gang_pick)
	var nm := LineEdit.new()
	nm.name = "GangName"
	nm.placeholder_text = "gang name"
	nm.text = str(roster.get("name", ""))
	nm.custom_minimum_size.x = 200
	nm.text_changed.connect(func(t): roster["name"] = t)
	head.add_child(nm)
	var body: BoxContainer = VBoxContainer.new() if UI.compact else HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	var outer: Control = body
	if UI.compact:
		var sc := ScrollContainer.new()
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(body)
		outer = sc
	root.add_child(outer)
	_list = _column(body, "The gang", 1.3)
	_gear = _column(body, "Gear", 1.0)
	_add = _column(body, "Hire", 0.8)
	_status = UI.rich(14)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.y = 40
	root.add_child(_status)
	_loads = HFlowContainer.new()
	_loads.add_theme_constant_override("h_separation", 6)
	root.add_child(_loads)
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 8)
	row.alignment = FlowContainer.ALIGNMENT_END
	root.add_child(row)
	row.add_child(UI.button("Random gang", _random, 150))
	row.add_child(UI.button("Clear", func(): roster.fighters = []; picked = ""; _refresh(), 100))
	row.add_child(UI.button("Save", _save, 100))
	row.add_child(UI.button("Load…", _show_loads, 100))
	row.add_child(UI.button("Cancel", func(): cancelled.emit(), 110))
	_use = UI.button("Use this gang", func(): done.emit(roster.duplicate(true)), 180)
	_use.name = "UseGang"
	row.add_child(_use)
	_refresh()

func _column(parent: Control, title: String, ratio: float) -> VBoxContainer:
	var p := UI.panel()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.size_flags_stretch_ratio = ratio
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	v.add_child(UI.label(title, 17, UI.ACCENT))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.custom_minimum_size.y = 180 if UI.compact else 120
	v.add_child(sc)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 4)
	sc.add_child(inner)
	return inner

func _gang() -> Dictionary:
	return data.gang(str(roster.get("gang", "")))

func _name_gang() -> void:
	roster["name"] = "The %s" % str(data.gang(str(roster.gang)).get("name", "Gang"))

func _change_gang(i: int) -> void:
	var g: Dictionary = data.list("gangs")[i]
	if str(g.id) == str(roster.gang):
		return
	roster = {"gang": str(g.id), "name": "", "fighters": []}
	_name_gang()
	picked = ""
	(find_child("GangName", true, false) as LineEdit).text = roster.name
	_refresh()

func _entry(uid: String) -> Dictionary:
	for e in roster.fighters:
		if str(e.uid) == uid:
			return e
	return {}

func _next_uid() -> String:
	var n := 1
	var taken := {}
	for e in roster.fighters:
		taken[str(e.uid)] = true
	while taken.has("f%d" % n):
		n += 1
	return "f%d" % n

func _hire(type_id: String) -> void:
	var t := data.fighter_type(str(roster.gang), type_id)
	var count := 1
	for e in roster.fighters:
		if str(e.type) == type_id:
			count += 1
	var e := {"uid": _next_uid(), "type": type_id, "name": "%s %d" % [str(t.name), count], "gear": [], "skills": [], "adv": {}, "harm": {}, "xp": 0, "advances": 0}
	roster.fighters.append(e)
	picked = str(e.uid)
	_refresh()

func _fire(uid: String) -> void:
	roster.fighters = (roster.fighters as Array).filter(func(e): return str(e.uid) != uid)
	if picked == uid:
		picked = ""
	_refresh()

func _toggle(uid: String, item: String) -> void:
	var e := _entry(uid)
	var g: Array = e.get("gear", [])
	if g.has(item):
		g.erase(item)
	else:
		g.append(item)
	e["gear"] = g
	_refresh()

func _random() -> void:
	var dice := TTDice.new(randi() % 1000000)
	roster = TurfGang.random(str(roster.gang), budget, dice, data)
	picked = ""
	(find_child("GangName", true, false) as LineEdit).text = str(roster.get("name", ""))
	_refresh()

static func _file_name(n: String) -> String:
	var s := ""
	for ch in n.to_lower():
		s += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "_"
	return s.strip_edges() if s.strip_edges() != "" else "gang"

func _save() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	var path := SAVE_DIR.path_join(_file_name(str(roster.get("name", "gang"))) + ".json")
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		_status.text = "[color=#%s]Can't write %s[/color]" % [UI.hex(Looks.BAD), path]
		return
	f.store_string(JSON.stringify(roster, " "))
	f.close()
	_refresh()
	_status.text += "\n[color=#%s]Saved as %s.[/color]" % [UI.hex(Looks.GOOD), path.get_file()]

## Saved gangs on this device, newest names first.
static func saved() -> Array:
	var out: Array = []
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return out
	for f in DirAccess.get_files_at(SAVE_DIR):
		if f.ends_with(".json"):
			out.append(SAVE_DIR.path_join(f))
	out.sort()
	return out

func _show_loads() -> void:
	for c in _loads.get_children():
		c.queue_free()
	var files := saved()
	if files.is_empty():
		_loads.add_child(UI.label("No saved gangs yet.", 14, UI.DIM))
		return
	for path in files:
		var p: String = path
		_loads.add_child(UI.button(p.get_file().get_basename(), func(): _load(p)))

func _load(path: String) -> void:
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not (parsed is Dictionary) or not (parsed as Dictionary).has("fighters"):
		_status.text = "[color=#%s]%s is not a gang[/color]" % [UI.hex(Looks.BAD), path.get_file()]
		return
	roster = parsed
	for e in roster.fighters:
		for k in ["xp", "advances"]:
			if e.has(k):
				e[k] = int(e[k])
	picked = ""
	(find_child("GangName", true, false) as LineEdit).text = str(roster.get("name", ""))
	for c in _loads.get_children():
		c.queue_free()
	_refresh()

func _refresh() -> void:
	var g := _gang()
	_title.text = "Build a gang"
	var gi := -1
	var all := data.list("gangs")
	for i in all.size():
		if str(all[i].id) == str(roster.gang):
			gi = i
	if gi >= 0:
		_gang_pick.select(gi)
	for c in _list.get_children():
		c.queue_free()
	for e in roster.fighters:
		_list.add_child(_row(e))
	if (roster.fighters as Array).is_empty():
		_list.add_child(UI.label("Nobody yet: hire from the right, or take a random gang.", 14, UI.DIM))
	for c in _add.get_children():
		c.queue_free()
	_add.add_child(UI.label(str(g.get("text", "")), 13, UI.DIM))
	(_add.get_child(-1) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for t in g.get("types", []):
		var tid := str(t.id)
		var b := UI.button("%s (%s) · %d" % [str(t.name), data.role_name(str(t.role)), int(t.cost)], func(): _hire(tid))
		b.name = "Hire_" + tid
		b.tooltip_text = _stat_words(t.stats) + "\n" + "Gear: " + ", ".join((t.get("gear", []) as Array).map(func(x): return str(data.info.get("categories", {}).get(x, x))))
		b.add_theme_font_size_override("font_size", 13)
		_add.add_child(b)
	_add.add_child(UI.label("Outsiders (their own kit)", 14, UI.ACCENT))
	for o in data.list("outsiders"):
		var oid := str(o.id)
		var b := UI.button("%s · %d" % [str(o.name), int(o.cost)], func(): _hire(oid))
		b.tooltip_text = "%s\nCarries: %s" % [_stat_words(o.stats), ", ".join((o.get("kit", []) as Array).map(func(x): return str(data.item(x).get("name", x))))]
		b.add_theme_font_size_override("font_size", 13)
		_add.add_child(b)
	_fill_gear()
	var why := TurfGang.check(roster, budget, data)
	var c := TurfGang.cost(roster, data)
	var t2 := "[b]%d fighters, %d of %d %s[/b]" % [(roster.fighters as Array).size(), c, budget, str(data.info.get("money", "funds"))]
	if why.is_empty():
		t2 += "  [color=#%s]A legal gang.[/color]" % UI.hex(Looks.GOOD)
	else:
		t2 += "\n[color=#%s]%s[/color]" % [UI.hex(Looks.BAD), "\n".join(why.map(func(x): return "· " + str(x)))]
	_status.text = t2
	_use.disabled = not why.is_empty()

func _stat_words(st: Dictionary) -> String:
	return "Move %d  Aim %d+  Fight %d+  Body %d  Health %d  Nerve %d+" % [int(st.move), int(st.aim), int(st.fight), int(st.body), int(st.health), int(st.nerve)]

func _row(e: Dictionary) -> Control:
	var uid := str(e.uid)
	var t := TurfGang.type_of(roster, e, data)
	var p := PanelContainer.new()
	var sb := UI.panel_box(Color(0.14, 0.16, 0.2, 0.9) if uid == picked else Color(0.1, 0.11, 0.14, 0.8))
	p.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	p.add_child(v)
	var h := HBoxContainer.new()
	v.add_child(h)
	var nm := LineEdit.new()
	nm.text = str(e.get("name", ""))
	nm.custom_minimum_size.x = 140
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nm.text_changed.connect(func(tx): e["name"] = tx)
	h.add_child(nm)
	h.add_child(UI.label("%s · %d" % [str(t.get("name", e.type)), TurfGang.fighter_cost(roster, e, data)], 13, UI.DIM))
	var gear := UI.button("Gear", func(): picked = uid; _refresh())
	gear.add_theme_font_size_override("font_size", 12)
	h.add_child(gear)
	var x := UI.button("×", func(): _fire(uid))
	x.tooltip_text = "Let this fighter go"
	h.add_child(x)
	var items: Array = TurfGang.gear_of(roster, e, data).map(func(id): return str(data.item(id).get("name", id)))
	var st := TurfGang.stats_of(roster, e, data)
	var l := UI.label("%s\n%s" % [_stat_words(st), ", ".join(items) if not items.is_empty() else "Fists only"], 12, UI.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(l)
	return p

func _fill_gear() -> void:
	for c in _gear.get_children():
		c.queue_free()
	var e := _entry(picked)
	if e.is_empty():
		_gear.add_child(UI.label("Pick a fighter's Gear to buy weapons, armour and kit.", 14, UI.DIM))
		return
	var t := TurfGang.type_of(roster, e, data)
	_gear.add_child(UI.label(str(e.get("name", "")), 16, UI.TEXT))
	if str(t.get("role", "")) == "outsider":
		_gear.add_child(UI.label("An outsider brings their own kit.", 13, UI.DIM))
		return
	var have: Array = e.get("gear", [])
	var by_cat := {}
	for id in TurfGang.allowed(roster, t, data):
		var it := data.item(str(id))
		var cat := str(it.get("cat", ""))
		if not by_cat.has(cat):
			by_cat[cat] = []
		by_cat[cat].append(id)
	for cat in by_cat:
		_gear.add_child(UI.label(str(data.info.get("categories", {}).get(cat, cat)), 13, UI.ACCENT))
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		_gear.add_child(flow)
		for id in by_cat[cat]:
			var it := data.item(str(id))
			var iid := str(id)
			var b := UI.button("%s · %d" % [str(it.name), int(it.get("cost", 0))], func(): _toggle(str(e.uid), iid))
			b.toggle_mode = true
			b.set_pressed_no_signal(have.has(iid))
			b.add_theme_font_size_override("font_size", 12)
			b.tooltip_text = _item_words(it)
			flow.add_child(b)

func _item_words(it: Dictionary) -> String:
	if float(it.get("long", 0)) > 0 or str(it.get("cat", "")) == "melee":
		var bits: Array = []
		if float(it.get("long", 0)) > 0:
			bits.append("%s\"/%s\"" % [str(it.short), str(it.long)])
		bits.append("Punch %s%d" % ["B+" if bool(it.get("plus_body", false)) else "", int(it.punch)])
		bits.append("Pierce %d, Damage %d" % [int(it.pierce), int(it.damage)])
		var tr: Array = []
		for k in (it.get("traits", {}) as Dictionary):
			tr.append(str(data.get_entry("traits", k).get("name", k)))
		if not tr.is_empty():
			bits.append(", ".join(tr))
		return " · ".join(bits)
	return str(it.get("text", ""))
