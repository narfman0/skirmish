## The rulebook's appendix (docs/turf_rules.md, between the turf-tables markers) written
## from the data, so the book and the game read the same numbers. tools/turf_book.gd puts it
## in the book; tests/test_turf_data.gd checks the book matches.
class_name TurfBook
extends RefCounted

const BOOK := "res://docs/turf_rules.md"
const BEGIN := "<!-- turf-tables:begin -->"
const END := "<!-- turf-tables:end -->"

static func _acc(a: int) -> String:
	return "+%d" % a if a > 0 else str(a)

static func _num(v: Variant) -> String:
	var f := float(v)
	return str(int(f)) if f == floorf(f) else str(f)

static func punch(w: Dictionary) -> String:
	if bool(w.get("plus_body", false)):
		var p := int(w.punch)
		return "B" if p == 0 else ("B+%d" % p if p > 0 else "B%d" % p)
	return str(int(w.punch))

static func traits(d: TurfData, w: Dictionary) -> String:
	var out: Array = []
	for k in w.get("traits", {}):
		var v: Variant = w.traits[k]
		var n := d.name_of("traits", k)
		out.append(n if v is bool else "%s %s" % [n, _num(v)])
	return ", ".join(out) if not out.is_empty() else "-"

static func _cat(d: TurfData, c: String) -> String:
	return str(d.info.get("categories", {}).get(c, c))

static func _names(d: TurfData, kind: String, ids: Array) -> String:
	var out: Array = []
	for i in ids:
		out.append(d.name_of(kind, i) if kind != "items" else str(d.item(i).get("name", i)))
	return ", ".join(out) if not out.is_empty() else "-"

static func _line(t: Dictionary) -> String:
	var s: Dictionary = t.stats
	return "%d | %d+ | %d+ | %d | %d | %d+" % [s.move, s.aim, s.fight, s.body, s.health, s.nerve]

static func _income(i: Dictionary) -> String:
	var parts: Array = []
	if int(i.dice) > 0:
		var dice := "%dD6" % int(i.dice) if int(i.dice) > 1 else "D6"
		parts.append(dice + (" x %d" % int(i.times) if int(i.times) != 1 else ""))
	if int(i.plus) != 0:
		parts.append(str(int(i.plus)))
	return " + ".join(parts) if not parts.is_empty() else "0"

## The appendix as markdown.
static func tables(data: TurfData = null) -> String:
	var d := data if data != null else TurfData.base()
	var o: Array = []
	o.append("### Weapons\n\n| Weapon | Kind | Short | Long | Punch | Pierce | Damage | Rel | Traits | Cost | Rarity |\n|---|---|---|---|---|---|---|---|---|---|---|")
	for w in d.list("weapons"):
		var sh := "%d\" (%s)" % [int(w.short), _acc(int(w.short_acc))] if float(w.get("short", 0)) > 0 else "-"
		var lo := "%d\" (%s)" % [int(w.long), _acc(int(w.long_acc))] if float(w.get("long", 0)) > 0 else "-"
		o.append("| %s | %s | %s | %s | %s | %d | %d | %s | %s | %d | %d |" % [w.name, _cat(d, w.cat), sh, lo, punch(w), int(w.pierce),
			int(w.damage), ("%d+" % int(w.rel)) if int(w.rel) > 0 else "-", traits(d, w), int(w.cost), int(w.rarity)])
	o.append("\n### Gear\n\n| Item | Kind | Rule | Cost | Rarity |\n|---|---|---|---|---|")
	for g in d.list("gear"):
		o.append("| %s | %s | %s | %d | %d |" % [g.name, _cat(d, g.cat), g.text, int(g.cost), int(g.rarity)])
	o.append("\n### Skills\n\n| Skill | Family | Rule |\n|---|---|---|")
	for s in d.list("skills"):
		o.append("| %s | %s | %s |" % [s.name, d.name_of("families", s.family), s.text])
	for g in d.list("gangs"):
		o.append("\n### %s (%s)\n\n%s\n" % [g.name, g.style, g.text])
		if not (g.get("traits", []) as Array).is_empty():
			o.append("Every fighter has: %s.\n" % _names(d, "skills", g.traits))
		o.append("Armoury: %s.\n" % _names(d, "items", g.armoury))
		o.append("| Type | Role | Cost | Move | Aim | Fight | Body | Health | Nerve | Gear | Primary | Secondary | Starts with |\n|---|---|---|---|---|---|---|---|---|---|---|---|---|")
		for t in g.types:
			var cats: Array = []
			for c in t.gear:
				cats.append(_cat(d, c))
			o.append("| %s | %s | %d | %s | %s | %s | %s | %s |" % [t.name, d.role_name(t.role), int(t.cost), _line(t), ", ".join(cats),
				_names(d, "families", t.primary), _names(d, "families", t.secondary), _names(d, "skills", t.skills)])
	o.append("\n### Outsiders\n\n| Type | Cost | Upkeep | Move | Aim | Fight | Body | Health | Nerve | Carries | Skills |\n|---|---|---|---|---|---|---|---|---|---|---|")
	for t in d.list("outsiders"):
		o.append("| %s | %d | %d | %s | %s | %s |" % [t.name, int(t.cost), int(t.upkeep), _line(t), _names(d, "items", t.kit), _names(d, "skills", t.skills)])
	o.append("\n### Holdings\n\n| Holding | Income | Perk |\n|---|---|---|")
	for h in d.list("holdings"):
		o.append("| %s | %s | %s |" % [h.name, _income(h.income), h.text])
	return "\n".join(o)

## The book's text with the appendix written in.
static func with_tables(book: String, data: TurfData = null) -> String:
	var a := book.find(BEGIN)
	var b := book.find(END)
	if a < 0 or b < a:
		return book
	return book.substr(0, a + BEGIN.length()) + "\n" + tables(data) + "\n" + book.substr(b)

## The appendix as the book has it now.
static func book_tables() -> String:
	var t := FileAccess.get_file_as_string(BOOK)
	var a := t.find(BEGIN)
	var b := t.find(END)
	if a < 0 or b < a:
		return ""
	return t.substr(a + BEGIN.length() + 1, b - a - BEGIN.length() - 2)
