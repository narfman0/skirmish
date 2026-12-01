## Six-sided dice with a seed, so a battle replays, and a forced queue, so a test can say
## exactly what gets rolled.
class_name TTDice
extends RefCounted

var rng := RandomNumberGenerator.new()
## Results handed out before any random roll, first in first out.
var forced: Array[int] = []
var rolled := 0

func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()

func force(values: Array) -> void:
	for v in values:
		forced.append(int(v))

func d6() -> int:
	rolled += 1
	if not forced.is_empty():
		return forced.pop_front()
	return rng.randi_range(1, 6)

func d3() -> int:
	return ceili(d6() / 2.0)

func roll(n: int) -> Array[int]:
	var out: Array[int] = []
	for i in n:
		out.append(d6())
	return out

## A random element. Uses the seed but not the forced queue.
func pick(items: Array) -> Variant:
	if items.is_empty():
		return null
	return items[rng.randi_range(0, items.size() - 1)]

func randf_range(from: float, to: float) -> float:
	return rng.randf_range(from, to)

## Where the dice stand (the generator, the forced queue, the count), to come back to.
func save_state() -> Dictionary:
	return {"seed": rng.seed, "state": rng.state, "forced": forced.duplicate(), "rolled": rolled}

func load_state(s: Dictionary) -> void:
	rng.seed = s.seed
	rng.state = s.state
	forced = (s.forced as Array[int]).duplicate()
	rolled = s.rolled
