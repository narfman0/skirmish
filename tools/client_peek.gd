## Plays one AI match on a map through LocalSession and prints what happened (a dev aid).
##   tools/client_godot.sh --headless -s res://tools/client_peek.gd -- map=crossroads seed=1 a=<book path> b=<book path> points=400
extends SceneTree

func _init() -> void:
	var opt := {"map": "towers", "seed": "1", "budget": "800", "a": "bruisers", "b": "swifts"}
	for arg in OS.get_cmdline_user_args():
		var kv := arg.split("=", true, 1)
		if kv.size() == 2:
			opt[kv[0]] = kv[1]
	var s := LocalSession.new({"teams": [opt.a, opt.b], "budget": int(opt.budget), "seed": int(opt.seed),
		"layout": opt.map, "humans": [false, false]})
	var err := s.open()
	if err != "":
		print(err)
		quit(1)
		return
	var counts := {}
	s.packet.connect(func(p):
		for n in p.notes:
			print("  note: ", n)
		for e in p.events:
			counts[e.type] = counts.get(e.type, 0) + 1
			if e.type in ["shoot", "charge", "melee", "morale", "destroyed", "objective", "refused", "round"]:
				print("  r%d %s" % [e.round, JSON.stringify(e)]))
	for u in s.battle.units:
		print("side %d %s at %s" % [u.side, u.describe(), u.pos])
	s.start()
	var guard := 0
	while not s.battle.over and guard < 500:
		guard += 1
		s.ack()
	print(counts)
	print("score ", s.rules.score(s.battle), " winner ", s.rules.winner(s.battle), " refused ", s.refused)
	quit(0)
