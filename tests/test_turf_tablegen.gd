## The random table generator (TurfTableGen): codes, the same table from the same seed, the
## checks it makes catching tables broken on purpose, and battles on generated tables that
## replay and continue from a save exactly. The long run over many seeds is
## tools/turf_tablegen_sweep.gd.
extends TTTest

const SOME := [
	{"kind": "streets", "height": "tall", "crowd": "normal", "size": 36, "zones": "edges", "seed": 3},
	{"kind": "yard", "height": "low", "crowd": "dense", "size": 36, "zones": "corners", "seed": 4},
	{"kind": "works", "height": "flat", "crowd": "sparse", "size": 30, "zones": "ambush", "seed": 5},
	{"kind": "ruins", "height": "tall", "crowd": "normal", "size": 48, "zones": "raid", "seed": 6},
]

func test_codes() -> void:
	var ch := {"kind": "works", "height": "tall", "crowd": "dense", "size": 48, "seed": 4821}
	var code := TurfTableGen.code_of(ch)
	eq(code, "works-tall-dense-48-4821", "the code")
	var back := TurfTableGen.parse(code)
	for k in ch:
		eq(back[k], ch[k], "back from the code: " + k)
	eq(TurfTableGen.parse(" Works Tall Dense 48 4821 ").get("kind"), "works", "spaces and case forgiven")
	eq(int(TurfTableGen.parse("77").get("seed", 0)), 77, "a bare number is a seed")
	ok(TurfTableGen.parse("works-tall-dense-50-1").is_empty(), "no such size")
	ok(TurfTableGen.parse("castle-tall-dense-36-1").is_empty(), "no such place")
	ok(TurfTableGen.parse("works-tall").is_empty(), "too short")

func test_zones_follow_the_scenario() -> void:
	eq(TurfTableGen.zones_for("edges", 2), "edges", "two gangs at the edges")
	eq(TurfTableGen.zones_for("edges", 3), "corners", "three in corners")
	eq(TurfTableGen.zones_for("raid", 2), "raid", "a raid")
	eq(TurfTableGen.zones_for("ambush", 2), "ambush", "an ambush")
	eq(TurfTableGen.symmetry("edges"), "rot2", "half turn for two")
	eq(TurfTableGen.symmetry("corners"), "rot4", "quarter turns for corners")
	eq(TurfTableGen.symmetry("raid"), "mirror", "a mirror for a raid")

func test_tables_are_made_and_pass_every_check() -> void:
	for ch in SOME:
		var r := TurfTableGen.make(ch)
		ok(not (r.layout as Dictionary).is_empty(), "%s made (problems %s)" % [TurfTableGen.code_of(ch), str(r.problems)])
		if (r.layout as Dictionary).is_empty():
			continue
		eq(TurfTableGen.check(r.layout, ch), [], "%s passes its checks again" % TurfTableGen.code_of(ch))
		eq(int(r.layout.size[0]), int(ch.size), "its size")
		eq(str(r.layout.generated.code), TurfTableGen.code_of(ch), "it says what made it")

func test_the_same_seed_gives_the_same_table() -> void:
	for ch in SOME.slice(0, 2):
		var a := JSON.stringify(TurfTableGen.make_fresh(ch).layout)
		var b := JSON.stringify(TurfTableGen.make_fresh(ch).layout)
		eq(a.md5_text(), b.md5_text(), "%s twice, byte for byte" % TurfTableGen.code_of(ch))
		var other: Dictionary = ch.duplicate()
		other.seed = int(ch.seed) + 1
		ok(JSON.stringify(TurfTableGen.layout(other)) != a, "another seed, another table")

func test_the_checks_catch_broken_tables() -> void:
	var ch: Dictionary = SOME[0]
	var good: Dictionary = TurfTableGen.layout(ch)
	ok(not good.is_empty(), "a table to break")
	if good.is_empty():
		return
	# A deck 9" up with no way onto it.
	var lone := good.duplicate(true)
	(lone.pieces as Array).append({"id": "lone", "kind": "deck", "look": "deck", "traits": ["elevated"], "height": 9.0, "base": 8.75,
		"shape": "rect", "at": [14.0, 16.0], "size": [2.0, 2.0], "rotation": 0.0})
	ok(_any(TurfTableGen.check(lone, ch), "levels:"), "a place nobody can reach")
	ok(_any(TurfTableGen.check(lone, ch), "symmetry:"), "and it has no twin")
	# A container in a deployment zone.
	var crowded := good.duplicate(true)
	(crowded.pieces as Array).append({"id": "box", "kind": "container", "look": "container", "traits": ["elevated", "blocks_sight"], "height": 2.5,
		"shape": "rect", "at": [18.0, 33.0], "size": [5.0, 2.5], "rotation": 0.0})
	ok(_any(TurfTableGen.check(crowded, ch), "zones:"), "something to stand on in a zone")
	# Nothing in the way: the zones see each other.
	var bare := {"size": good.size, "pieces": []}
	ok(_any(TurfTableGen.check(bare, ch), "sight:"), "an open table: the zones see each other")
	ok(_any(TurfTableGen.check(bare, ch), "height:"), "and nothing tall on a tall table")
	ok(_any(TurfTableGen.check(bare, ch), "cover:"), "and no cover")
	# Two pieces on top of each other.
	var piled := good.duplicate(true)
	var first: Dictionary = (piled.pieces as Array)[0].duplicate(true)
	first.id = "again"
	(piled.pieces as Array).append(first)
	ok(_any(TurfTableGen.check(piled, ch), "overlap:"), "two pieces in one place")

func test_the_reach_check_climbs_no_face_and_takes_gaps_both_ways() -> void:
	var ch := {"kind": "yard", "height": "low", "crowd": "normal", "size": 36, "zones": "edges", "seed": 1}
	# A 3" container: no face is climbed, so with no ladder nobody gets on it.
	var box := {"id": "box", "kind": "container", "look": "container", "traits": ["elevated", "blocks_sight"], "height": 3.0,
		"shape": "rect", "at": [10.0, 18.0], "size": [5.0, 2.5], "rotation": 0.0}
	var bare := {"size": [36, 36], "pieces": [box]}
	eq(int(TurfTableGen.reach_report(bare).box.reached), 0, "a container is not climbed by its sides")
	ok(_any(TurfTableGen.check(bare, ch), "levels:"), "so a table with one fails the levels check")
	var marked: Dictionary = box.duplicate(true)
	marked["cover_only"] = true
	ok(not _any(TurfTableGen.check({"size": [36, 36], "pieces": [marked]}, ch), "levels:"), "marked cover only, it passes")
	ok(_any(TurfTableGen.check({"size": [36, 36], "pieces": [marked]}, ch), "height: nowhere"), "but a low table needs somewhere up to fight for")
	var ladder := {"id": "ladder", "kind": "ladder", "look": "ladder", "traits": ["ladder"], "height": 3.0,
		"shape": "rect", "at": [10.0, 16.45], "size": [1.0, 0.6], "rotation": 0.0}
	var laddered := {"size": [36, 36], "pieces": [box, ladder]}
	ok(not _any(TurfTableGen.check(laddered, ch), "levels:"), "with a ladder it is reached")
	ok(not _any(TurfTableGen.check(laddered, ch), "height: nowhere"), "and it is somewhere up")
	eq(int(TurfTableGen.reach_report(laddered).box.reached), int(TurfTableGen.reach_report(laddered).box.places), "all of it")
	# Two decks at 3" half an inch apart, a ladder to the east one only: the west one is reached
	# across the gap, which the terrain records once, from its west end.
	var west := {"id": "west", "kind": "deck", "look": "deck", "traits": ["elevated"], "height": 3.0, "base": 2.75,
		"shape": "rect", "at": [14.0, 18.0], "size": [4.0, 2.0], "rotation": 0.0}
	var east := {"id": "east", "kind": "deck", "look": "deck", "traits": ["elevated"], "height": 3.0, "base": 2.75,
		"shape": "rect", "at": [18.75, 18.0], "size": [4.0, 2.0], "rotation": 0.0}
	var up := {"id": "up", "kind": "ladder", "look": "ladder", "traits": ["ladder"], "height": 3.0,
		"shape": "rect", "at": [21.0, 18.0], "size": [0.5, 1.0], "rotation": 0.0}
	var decks := {"size": [36, 36], "pieces": [west, east, up]}
	var t := TTTerrain.of(decks)
	var from_west := false
	for id in t.links:
		var l: Dictionary = t.links[id]
		if str(l.kind) == "gap" and t.node_xy[int(l.from)].x < 16.5 and t.node_xy[int(l.to)].x > 16.5:
			from_west = true
	ok(from_west, "the gap is recorded from the west deck")
	var rep := TurfTableGen.reach_report(decks)
	eq(int(rep.east.reached), int(rep.east.places), "the east deck up its ladder")
	eq(int(rep.west.reached), int(rep.west.places), "the west deck across the gap from the east")
	# Every short gap joins both its ends, whichever end the terrain recorded it from.
	var adj := TurfTableGen._adjacency(t, false)
	var both := 0
	var one := 0
	for id in t.links:
		var l: Dictionary = t.links[id]
		if str(l.kind) != "gap" or float(l.g) > TurfRules.FREE_GAP:
			continue
		if (adj.get(int(l.from), []) as Array).has(int(l.to)) and (adj.get(int(l.to), []) as Array).has(int(l.from)):
			both += 1
		else:
			one += 1
	ok(both > 0, "short gaps between the decks (%d)" % both)
	eq(one, 0, "none taken one way only")

func _any(probs: Array, prefix: String) -> bool:
	for p in probs:
		if str(p).begins_with(prefix):
			return true
	return false

func test_a_battle_on_a_generated_table_replays() -> void:
	var b := TurfMatch.setup_match(["bruisers", "swifts"], 800, 21, {"table": "gen:streets-tall-normal-36-9", "scenario": "grab"})
	var setup: Dictionary = b.state.setup
	ok(setup.get("layout") is Dictionary and not (setup.layout as Dictionary).is_empty(), "the setup keeps the table itself")
	ok(str(setup.table).begins_with("gen-"), "its name says it was made")
	eq(TurfMatch.play(b), 0, "nothing refused")
	ok(b.over, "the battle ends")
	var again := TurfMatch.replay(setup, b.get_meta("commands"))
	eq(TurfSnapshot.events_json(again), TurfSnapshot.events_json(b), "the replay is the same battle")
	# Replayed from the kept table even if the generator changed: the layout is used as is.
	var changed := (setup.duplicate(true) as Dictionary)
	(changed.layout as Dictionary)["name"] = "Kept"
	var kept := TurfMatch.replay(changed, b.get_meta("commands"))
	eq(str((kept.space as TTFlatSpace).layout.get("name", "")), "Kept", "the kept layout is what is played")

func test_a_battle_saved_midway_on_a_generated_table_goes_on_the_same() -> void:
	var b := TurfMatch.setup_match(["gunhands", "mob"], 800, 8, {"table": "gen:works-tall-dense-36-2", "scenario": "scrap"})
	for i in 80:
		TurfMatch.ai_step(b)
	var saved := TurfSnapshot.to_json(b)
	var c := TurfSnapshot.from_json(saved)
	TurfMatch.play(b)
	TurfMatch.play(c)
	eq(TurfSnapshot.events_json(c), TurfSnapshot.events_json(b), "the restored battle goes on as the original")

func test_three_gangs_get_corners_and_four_way_symmetry() -> void:
	var b := TurfMatch.setup_match(["bruisers", "swifts", "mob"], 800, 3, {"table": "gen:yard-tall-normal-36-12", "scenario": "scrap"})
	var lay: Dictionary = b.state.setup.layout
	eq(str(lay.generated.zones), "corners", "corners")
	eq(TurfTableGen.check(lay, TurfTableGen.parse("yard-tall-normal-36-12").merged({"zones": "corners"}, true)), [], "it passes for corners")

func test_the_pack_previews_the_table_the_battle_gets() -> void:
	var pack := TurfPack.new()
	var cfg := {"teams": ["bruisers", "swifts"], "budget": 800, "seed": 5, "layout": "gen:ruins-low-normal-36-3", "scenario": "random"}
	var pre := pack.preview_table(cfg)
	ok(not (pre.layout as Dictionary).is_empty(), "a preview")
	var b := pack.setup_match(cfg)
	eq(JSON.stringify(pre.layout), JSON.stringify(b.state.setup.layout), "the battle is on the table previewed")
	eq(str(pre.scenario), str(b.state.setup.scenario), "with the scenario drawn the same way")
	ok(pack.setup_problem({"teams": ["bruisers", "swifts"], "layout": "gen:nonsense"}) != "", "a bad code is refused")
	eq(pack.generator_code(pack.generator_choices("streets-flat-sparse-30-7")), "streets-flat-sparse-30-7", "codes through the door")
