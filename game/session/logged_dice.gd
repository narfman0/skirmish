## TTDice that also keeps every d6 it hands out, so the screen can show the dice behind each
## event. Same seed, same stream: it takes over the generator's state from the dice it
## replaces, and rolls exactly as TTDice does.
class_name LoggedDice
extends TTDice

var rolls: Array[int] = []

static func taking_over(d: TTDice) -> LoggedDice:
	var ld := LoggedDice.new(0)
	ld.rng.seed = d.rng.seed
	ld.rng.state = d.rng.state
	ld.forced = d.forced.duplicate()
	ld.rolled = d.rolled
	return ld

func d6() -> int:
	var r := super.d6()
	rolls.append(r)
	return r

## The rolls since the last call.
func take() -> Array:
	var out: Array = Array(rolls)
	rolls.clear()
	return out
