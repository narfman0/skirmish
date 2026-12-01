## The base pack's data: every reference resolves, the rulebook's appendix matches it, and a
## setting pack renames, adds and removes without code.
extends TTTest

func test_every_reference_in_the_base_pack_resolves() -> void:
	var d := TurfData.base()
	for kind in ["weapons", "gear", "skills", "gangs", "outsiders", "holdings", "scenarios", "traits", "families"]:
		ok(not d.list(kind).is_empty(), "%s present" % kind)
	eq(d.list("gangs").size(), 6, "six gangs")
	ok(d.list("scenarios").size() >= 6, "six scenarios")
	for w in d.list("weapons"):
		ok(d.info.categories.has(w.cat), "%s: category %s" % [w.id, w.cat])
		for t in w.traits:
			ok(not d.get_entry("traits", t).is_empty(), "%s: trait %s" % [w.id, t])
	for s in d.list("skills"):
		ok(not d.get_entry("families", s.family).is_empty(), "%s: family" % s.id)
	for g in d.list("gangs"):
		for id in g.armoury:
			ok(not d.item(id).is_empty(), "%s armoury: %s" % [g.id, id])
		for sk in g.get("traits", []):
			ok(not d.skill(sk).is_empty(), "%s gives %s" % [g.id, sk])
		var roles := {}
		for t in g.types:
			roles[t.role] = true
			for c in t.gear:
				ok(d.info.categories.has(c), "%s: category %s" % [t.id, c])
			for f in t.primary + t.secondary:
				ok(not d.get_entry("families", f).is_empty() and d.family_learned(f), "%s: family %s" % [t.id, f])
			for sk in t.skills:
				ok(not d.skill(sk).is_empty(), "%s starts with %s" % [t.id, sk])
			for k in TurfData.STATS:
				ok(t.stats.has(k), "%s: %s" % [t.id, k])
		for r in ["boss", "second", "specialist", "crew", "greenhorn"]:
			ok(roles.has(r), "%s has a %s" % [g.id, r])
	for t in d.list("outsiders"):
		for id in t.kit:
			ok(not d.item(id).is_empty(), "%s carries %s" % [t.id, id])
	for s in d.list("scenarios"):
		ok(TurfScenario.KINDS.has(s.kind), "%s: a kind the code knows" % s.id)

func test_the_rulebook_appendix_matches_the_data() -> void:
	var want := TurfBook.tables()
	var have := TurfBook.book_tables()
	ok(have != "", "the book has the markers")
	if have != want:
		var a := have.split("\n")
		var b := want.split("\n")
		for i in mini(a.size(), b.size()):
			if a[i] != b[i]:
				failures.append("%s: line %d differs: book '%s', data '%s' (run tools/turf_book.gd)" % [current, i + 1, a[i], b[i]])
				break
	checks += 1

func test_a_setting_pack_renames_adds_and_removes() -> void:
	var dir := "user://turf_test_setting"
	DirAccess.make_dir_recursive_absolute(dir)
	_write(dir + "/pack.json", {"id": "test_setting", "money": "crowns", "roles": {"boss": "Captain"}, "remove": {"weapons": ["flail"]}})
	_write(dir + "/weapons.json", {"weapons": [{"id": "rifle", "name": "Longbow", "traits": {"quiet": true}},
		{"id": "sling", "name": "Sling", "cat": "basic", "short": 8, "short_acc": 0, "long": 16, "long_acc": -1, "punch": 2, "pierce": 0, "damage": 1, "rel": 0, "traits": {}, "cost": 5, "rarity": 0}]})
	_write(dir + "/gangs.json", {"gangs": [{"id": "mob", "name": "Peasants", "armoury": ["knife", "club", "sling", "padded_coat"]}]})
	var d := TurfData.load_packs([dir])
	eq(d.weapon("rifle").name, "Longbow", "renamed")
	eq(int(d.weapon("rifle").punch), 3, "the rest kept")
	ok(bool(d.weapon("rifle").traits.get("quiet", false)), "a trait added")
	ok(d.weapon("flail").is_empty(), "removed")
	eq(d.weapon("sling").name, "Sling", "added")
	eq(d.info.money, "crowns", "money renamed")
	eq(d.role_name("boss"), "Captain", "a role renamed")
	eq(d.role_name("second"), "Second", "others kept")
	eq(d.gang("mob").name, "Peasants", "a gang renamed")
	eq((d.gang("mob").types as Array).size(), 5, "its fighter types kept")
	eq(TurfData.base().weapon("rifle").name, "Rifle", "the base pack untouched")
	var r := TurfGang.random("mob", 600, TTDice.new(3), d)
	eq(TurfGang.check(r, 600, d), [], "a legal gang from the setting")
	for e in r.fighters:
		for g in e.gear:
			ok(g in ["knife", "club", "sling", "padded_coat"], "from the new armoury: %s" % g)

func _write(path: String, v: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(v))
	f.close()
