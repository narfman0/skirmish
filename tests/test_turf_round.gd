## The Turf round (docs/turf_rules.md, section 3): the priority roll with its bonuses and
## re-rolls, turns in seat order for any number of gangs, and the end of the battle.
extends TurfTestKit

func test_priority_fewest_up_and_ties() -> void:
	var b := battle()
	fighter(b, 0, Vector2(10, 30))
	fighter(b, 1, Vector2(10, 4))
	fighter(b, 1, Vector2(20, 4))
	b.dice.force([3, 4, 5, 2])
	b.begin()
	var p := last(b, "priority")
	eq(p.bonus, {"0": 1, "1": 0}, "+1 for the gang with fewer fighters Up")
	eq(p.rolls, {"0": [3, 5], "1": [4, 2]}, "3 + 1 ties 4: both roll again")
	eq(p.first, 0, "then 5 + 1 beats 2")
	eq(b.active_side, 0, "side 0 goes first")
	used_exactly(b, 0, 4)

func test_planner_and_lookout() -> void:
	var b := battle()
	fighter(b, 0, Vector2(10, 30), {"skills": ["planner"]})
	fighter(b, 1, Vector2(10, 4))
	b.state["priority_once"] = {"1": 1}
	b.dice.force([2, 2, 6, 1])
	b.begin()
	var p := last(b, "priority")
	eq(p.bonus, {"0": 1, "1": 1}, "Planner +1; Lookout +1 in the first round")
	eq(p.rolls, {"0": [2, 6], "1": [2, 1]}, "3 and 3 tie, then 7 beats 2")
	eq(p.first, 0, "side 0")
	used_exactly(b, 0, 4)

func test_three_gangs_take_turns_in_seat_order() -> void:
	var b := battle([], 3)
	var a := fighter(b, 0, Vector2(4, 30))
	var c := fighter(b, 1, Vector2(30, 4))
	var d := fighter(b, 2, Vector2(4, 4))
	var a2 := fighter(b, 0, Vector2(6, 32))
	b.dice.force([2, 6, 4])
	b.begin()
	eq(b.active_side, 1, "side 1 rolled the 6")
	act(b, c, "end")
	eq(b.active_side, 2, "then side 2")
	act(b, d, "end")
	eq(b.active_side, 0, "then side 0, round from the first")
	act(b, a, "end")
	eq(b.active_side, 0, "sides 1 and 2 are done: side 0 goes on")
	act(b, a2, "end")
	eq(b.round_no, 2, "everyone has gone: round 2")

func test_the_last_gang_standing_wins_at_the_end_step() -> void:
	var b := battle()
	var a := fighter(b, 0, Vector2(18, 30))
	var e := fighter(b, 1, Vector2(18, 4))
	go(b)
	rules(b).go_out(b, e, a)
	ok(not b.over, "the battle goes on to the end step")
	act(b, a, "end")
	ok(b.over, "over at the end step")
	eq(b.rules.winner(b), 0, "side 0 wins")

func test_scrap_after_the_last_round_counts_enemies_taken_out() -> void:
	var b := battle()
	var a := fighter(b, 0, Vector2(18, 30))
	fighter(b, 0, Vector2(10, 30))
	var e := fighter(b, 1, Vector2(18, 4))
	var e2 := fighter(b, 1, Vector2(10, 4))
	fighter(b, 1, Vector2(20, 4))
	fighter(b, 1, Vector2(30, 4))
	go(b)
	b.round_no = 8
	a.outs_caused.append(e.id)
	e2.outs_caused = []
	rules(b).round_ended(b)
	ok(b.state.over, "eight rounds: over")
	eq(b.state.winner, 0, "side 0 took more enemies Out")
	eq(b.state.final_score, [1, 0], "1 to 0")
