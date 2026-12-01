## What the server needs from a ruleset to host a game, in plain data only. PackAdapter is
## the one subclass: it hosts any ruleset pack (TTPack); the rooms, the sockets and the
## client's RemoteSession know only this. Everything it emits and returns is plain data.
##
## Signals: packet(p) as GameSession's packets; question(q) as GameSession's questions.
class_name GameAdapter
extends RefCounted

signal packet(p: Dictionary)
signal question(q: Dictionary)

## {"names": [per side], "humans": [bool per side], "sides", "map", "budget"} (no seed).
var info: Dictionary = {}

## The ruleset pack's id: the client mirrors the battle with the same pack.
func ruleset() -> String:
	return ""

## Builds the game from a setup with the server's own seed. Returns "" or why not.
func open(_setup: Dictionary, _seed: int) -> String:
	return "no ruleset"

## Sends the opening packet; the game waits for its people after that.
func start() -> void:
	pass

## A person's command, already checked to be theirs to give: the session's result.
func submit(_cmd: Dictionary) -> Dictionary:
	return {"error": "no ruleset"}

## One step of the computer's sides; false when it has nothing to do.
func computer_step() -> bool:
	return false

## The side whose decision is awaited (a placement or an activation).
func acting_side() -> int:
	return 0

func pending_question() -> Dictionary:
	return {}

func is_over() -> bool:
	return false

func state() -> Dictionary:
	return {}

func map_data() -> Dictionary:
	return {}

## The battle as a client may see it, to mirror it for previews: no dice, no seed, no
## hidden cards, no command log. with_table: include the table (sent once, at the start).
func public_snapshot(_with_table: bool) -> Dictionary:
	return {}

## The seed, told to the players only once the battle is over.
func seed_value() -> int:
	return 0

## For the server's own record (tests replay it): {"seed", "setup", "commands"}.
func record() -> Dictionary:
	return {}
