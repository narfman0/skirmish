extends TTTest

func test_forced_rolls_come_first() -> void:
	var d := TTDice.new(5)
	d.force([6, 1])
	eq(d.d6(), 6, "first forced")
	eq(d.d6(), 1, "second forced")
	var r := d.d6()
	ok(r >= 1 and r <= 6, "then a real roll")
	eq(d.rolled, 3, "rolls counted")

func test_same_seed_same_rolls() -> void:
	var a := TTDice.new(42)
	var b := TTDice.new(42)
	eq(a.roll(20), b.roll(20), "20 rolls")
	var c := TTDice.new(43)
	ok(TTDice.new(42).roll(20) != c.roll(20), "another seed differs")

func test_d3_halves_a_d6() -> void:
	var d := TTDice.new(1)
	d.force([1, 2, 3, 4, 5, 6])
	var got: Array = []
	for i in 6:
		got.append(d.d3())
	eq(got, [1, 1, 2, 2, 3, 3], "d3")
