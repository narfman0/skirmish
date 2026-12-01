## What a ruleset answers for a battle. The battle keeps the round and whose activation it
## is; everything a rulebook decides goes through these hooks.
class_name TTRuleset
extends RefCounted

func setup(_b: TTBattle) -> void:
	pass

func round_started(_b: TTBattle) -> void:
	pass

## The side that activates first this round.
func first_side(_b: TTBattle) -> int:
	return 0

## Carry out one activation. Returns what happened, or {"error": "..."} with nothing changed.
func perform(_b: TTBattle, _u: TTUnit, _action: String, _params: Dictionary) -> Dictionary:
	return {"error": "this ruleset has no actions"}

## Does this activation use the unit up for the round? A ruleset may let a unit pass and
## activate later in the same round, or carry one activation over several commands.
func activation_counts(_b: TTBattle, _u: TTUnit, _res: Dictionary) -> bool:
	return true

## After this unit's activation, does its side activate again (when it has units ready)
## instead of passing to the next side?
func keeps_turn(_b: TTBattle, _u: TTUnit) -> bool:
	return false

func activation_ended(_b: TTBattle, _u: TTUnit) -> void:
	pass

func round_ended(_b: TTBattle) -> void:
	pass

func is_over(_b: TTBattle) -> bool:
	return false

## The side that won, or -1 for a draw.
func winner(_b: TTBattle) -> int:
	return -1

## Can this unit activate now? By default: on the table, not removed, not yet activated
## this round. A ruleset may let a unit waiting off the table activate (to come on).
func is_ready(_b: TTBattle, u: TTUnit) -> bool:
	return not u.removed and u.deployed and not u.activated

## Everything of the ruleset's that an activation may change (its units' own fields, the
## battle state), as a value load_state can put back. null: this ruleset can't be rewound,
## so it never waits for a person's answer (TTBattle.ask).
func save_state(_b: TTBattle) -> Variant:
	return null

## Puts back what save_state returned, onto the same unit objects.
func load_state(_b: TTBattle, _data: Variant) -> void:
	pass
