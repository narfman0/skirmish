## The client's session over the default ruleset (Turf) through the neutral door: packs
## found by directory, whole battles with the computer on every side, a person's side
## played by the door's commands (deployment, every action, questions), plain-data
## packets with words for every event, replay from the session's own record, save and
## continue, three gangs, and the order bar's orders and previews.
extends TTTest

func _cfg(extra: Dictionary = {}) -> Dictionary:
	var c := {"pack": "turf", "teams": ["bruisers", "swifts"], "budget": 800, "seed": 5, "layout": "towers", "scenario": "scrap", "humans": [false, false]}
	c.merge(extra, true)
	return c

func _open(cfg: Dictionary) -> LocalSession:
	var s := LocalSession.new(cfg)
	var why := s.open()
	eq(why, "", "the session opens")
	return s

## Plays to the end: the computer's steps by ack(), a person's by the door's suggestion,
## questions answered with their first option. Returns {"packets", "asked", "orders"}.
func _drive(s: LocalSession, packets: Array, cap: int = 6000) -> Dictionary:
	var asked: Array = []
	var orders := 0
	s.question.connect(func(q): asked.append(q))
	s.packet.connect(func(p): packets.append(p))
	s.start()
	var guard := 0
	while not s.battle.over and guard < cap:
		guard += 1
		if not s.pending_question().is_empty():
			var q := s.pending_question()
			var r := s.submit({"type": "answer", "id": q.id, "value": q.options[0].value})
			if r.has("error"):
				fail("answer refused: %s" % r.error)
				break
			continue
		var side := s.acting_side()
		if s.is_human(side):
			var c := s.suggest()
			if c.is_empty():
				fail("nothing suggested for a person's turn")
				break
			var r := s.submit(c)
			if r.has("error"):
				fail("a person's command refused: %s (%s)" % [r.error, str(c)])
				break
			orders += 1
		else:
			if not s.ai_step():
				fail("the computer had nothing to do with the battle going on")
				break
	return {"asked": asked, "orders": orders}

func fail(what: String) -> void:
	ok(false, what)

func test_the_packs_are_found_by_directory_and_turf_is_the_default() -> void:
	ok(TTPacks.ids().has("turf"), "Turf is found under rulesets/")
	eq(TTPacks.default_pack().id(), "turf", "and is the default")
	var o := TTPacks.get_pack("turf").setup_options()
	eq((o.teams as Array).size(), 6, "six gangs to pick")
	ok((o.layouts as Array).size() >= 6, "its tables")
	eq(o.sides, [2, 4], "two to four gangs")

func test_a_computer_battle_through_the_session_replays_from_its_record() -> void:
	var s := _open(_cfg())
	var packets: Array = []
	_drive(s, packets)
	ok(s.battle.over, "the battle ended")
	eq(s.refused, 0, "no refused computer steps")
	var events := 0
	for p in packets:
		eq((p.events as Array).size(), (p.shows as Array).size(), "words for every event")
		events += (p.events as Array).size()
		var again: Variant = JSON.parse_string(JSON.stringify(p))
		ok(again is Dictionary, "a packet is JSON")
	eq(events, s.battle.events.size(), "every event went out once")
	var rec := s.pack.record(s.battle)
	var b := s.pack.replay(rec.setup, rec.commands, {"table": rec.setup.table})
	eq(TurfSnapshot.events_json(b), TurfSnapshot.events_json(s.battle), "the record replays the battle")
	ok(str(s.state().get("result", "")).contains("after"), "a result in words")

func test_a_person_plays_every_step_through_the_door() -> void:
	var s := _open(_cfg({"humans": [true, false], "seed": 21}))
	var packets: Array = []
	var r := _drive(s, packets)
	ok(s.battle.over, "the battle ended")
	ok(int(r.orders) > 20, "the person gave %d commands (placements and actions)" % int(r.orders))
	eq(s.refused, 0, "no refused computer steps")
	var rec := s.pack.record(s.battle)
	var b := s.pack.replay(rec.setup, rec.commands, {"table": rec.setup.table})
	eq(TurfSnapshot.events_json(b), TurfSnapshot.events_json(s.battle), "the person's battle replays, answers and all")

func test_questions_go_to_the_person_and_the_computer_answers_its_own() -> void:
	var seen := 0
	for seed_value in [3, 8, 13]:
		var s := _open(_cfg({"humans": [true, true], "seed": seed_value, "teams": ["gunhands", "swifts"]}))
		var packets: Array = []
		var r := _drive(s, packets)
		ok(s.battle.over, "hot-seat battle %d ends" % seed_value)
		for q in r.asked:
			seen += 1
			ok(str(q.get("text", "")) != "", "a question in words")
			ok((q.get("options", []) as Array).size() >= 2, "with buttons")
			ok(str(q.kind) in ["duck", "snap_shot"], "Hit the dirt or Snap shot (%s)" % str(q.kind))
	ok(seen > 0, "people were asked (%d questions over three battles)" % seen)

func test_a_saved_battle_goes_on_identically() -> void:
	var a := _open(_cfg({"seed": 9}))
	a.start()
	var guard := 0
	while a.battle.round_no < 2 and guard < 3000:
		guard += 1
		a.ai_step()
	var data := a.save_data()
	ok(not data.is_empty(), "saved mid-battle in round %d" % a.battle.round_no)
	var text := JSON.stringify(data)
	var b := LocalSession.from_save(JSON.parse_string(text))
	ok(b != null, "and loaded")
	guard = 0
	while not a.battle.over and guard < 6000:
		guard += 1
		a.ai_step()
	guard = 0
	while not b.battle.over and guard < 6000:
		guard += 1
		b.ai_step()
	eq(TurfSnapshot.events_json(b.battle), TurfSnapshot.events_json(a.battle), "both go on to the same end")

func test_three_gangs_on_one_table() -> void:
	var s := _open(_cfg({"teams": ["mob", "shades", "bulwarks"], "scenario": "grab", "layout": "market", "seed": 4}))
	eq(s.info.sides, 3, "three sides")
	eq((s.info.names as Array).size(), 3, "three names")
	var packets: Array = []
	_drive(s, packets)
	ok(s.battle.over, "the battle ended")
	eq(s.refused, 0, "no refused steps")
	var zones: int = (packets[0].state.deploy.zones as Array).size()
	eq(zones, 3, "three deployment zones in the view")

func test_the_order_bar_offers_what_a_fighter_may_do_now() -> void:
	var s := _open(_cfg({"humans": [true, true], "seed": 2, "teams": ["swifts", "gunhands"], "deploy": "auto"}))
	s.start()
	var side := s.acting_side()
	var st := s.state()
	eq(st.phase, "battle", "the battle has begun")
	var u: Dictionary = {}
	for x in st.units:
		if int(x.side) == side and bool(x.ready):
			u = x
			break
	ok(not u.is_empty(), "a fighter ready to act")
	var o := s.orders(int(u.id))
	var by := {}
	for x in o.orders:
		by[x.id] = x
	for need in ["move", "run", "end"]:
		ok(by.has(need), "%s is offered" % need)
	eq(by.move.size, "quick", "Move is quick")
	eq(by.run.size, "big", "Run is big")
	ok(by.move.has("dest") and float(by.move.dest.reach) > 0, "Move needs a spot within its reach")
	# A move, previewed and then made: Run is closed after it, with the reason.
	var here := Vector2(float(u.pos[0]), float(u.pos[1]))
	var to := here.lerp(Vector2(18, 18), 0.2)
	var pre := s.preview({"unit": u.id, "action": "move", "dest": [to.x, to.y, -1.0]})
	ok((pre.get("path", []) as Array).size() >= 2, "the move's way is previewed")
	ok(str(pre.get("word", "")).begins_with("Move"), "with its length in words")
	var res := s.submit({"type": "activate", "unit": u.id, "action": "move", "dest": [to.x, to.y]})
	ok(not res.has("error"), "the move is taken (%s)" % str(res.get("error", "")))
	var o2 := s.orders(int(u.id))
	var run: Dictionary = {}
	for x in o2.orders:
		if x.id == "run":
			run = x
	ok(not run.is_empty() and not bool(run.ok), "Run is closed after a quick action")
	ok(str(run.get("why", "")).contains("big"), "because a big action must come first (%s)" % str(run.get("why", "")))
	ok(str(o2.text).contains("one action left"), "the bar says what is left")
	var others: int = 0
	for x in s.state().units:
		if int(x.side) == side and bool(x.ready) and int(x.id) != int(u.id):
			others += 1
	eq(others, 0, "nobody else of the gang may act in the middle of an activation")

func test_shots_and_charges_show_the_chain_of_chances() -> void:
	var s := _open(_cfg({"humans": [true, true], "seed": 6, "teams": ["gunhands", "bruisers"], "deploy": "auto", "layout": "scrapyard"}))
	s.start()
	var found := false
	var guard := 0
	while not found and not s.battle.over and guard < 400:
		guard += 1
		var side := s.acting_side()
		for x in s.state().units:
			if int(x.side) != side or not bool(x.ready):
				continue
			var o := s.orders(int(x.id))
			for od in o.orders:
				if od.id == "shoot" and bool(od.ok):
					var w := str(od.weapon.default)
					var cands := s.targets({"unit": x.id, "action": "shoot", "weapon": w})
					for c in cands:
						if bool(c.ok):
							found = true
							var tip := str(c.tip)
							ok(tip.contains("hit") and tip.contains("hurt"), "a shot's tip gives hit and hurt: %s" % tip)
							ok(tip.contains("gets through"), "and the chance a die gets through")
							var pv := s.preview({"unit": x.id, "action": "shoot", "weapon": w, "target": c.unit})
							ok(bool(pv.ok) and not (pv.lines as Array).is_empty(), "the preview says the same")
							break
				if found:
					break
			if found:
				break
		if not found:
			var c := s.suggest()
			s.submit(c)
			while not s.pending_question().is_empty():
				s.submit({"type": "answer", "value": s.pending_question().options[0].value})
	ok(found, "a shot was offered with its chances")
