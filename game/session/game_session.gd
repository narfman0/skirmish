## The one door between the screens and a battle. The screen sends commands as plain data
## and gets back packets of what happened; it never touches TTBattle, and it knows no
## ruleset: every order, preview, question and word comes from the ruleset pack through
## its door (TTPack, whose header gives the shapes). LocalSession runs the battle in this
## process; RemoteSession plays one on a server, so everything crossing this door is
## JSON-shaped: numbers, strings, arrays, dictionaries; positions are [x, y] or [x, y, z]
## in table inches.
##
## Commands (submit): as TTPack's header ("activate", "deploy", the deployment state's
## buttons' commands, "answer" with "value").
## Packets (signal packet): {"events": [...], "shows": [what to show for each event:
##   TTPack.describe], "moves": [{"unit", "kind", "path"}], "dice": [[d6s per event]],
##   "notes": [strings], "state": the view (TTPack.view)}.
## Questions (signal question), asked of a person: TTPack's shape {"id", "side", "kind",
##   "text", "options": [{"label", "value", "key"}]}; answered with {"type": "answer",
##   "id", "value"}.
##
## A session over the network (RemoteSession) answers submit() before the server has: it
## returns {"ok": true, "sent": true}, is busy() until the answer comes, and reports a
## refusal later as a notice. Notices (signal notice), all optional for a screen:
##   {"kind": "refused", "error": why}         the server refused the last command
##   {"kind": "waiting", "text"}               the other player is being asked something
##   {"kind": "presence", "away": [bool per side], "text"}   a player left or came back
##   {"kind": "connection", "state": "lost" | "back" | "gone", "text"}
class_name GameSession
extends RefCounted

signal packet(p: Dictionary)
signal question(q: Dictionary)
signal notice(n: Dictionary)

## {"names": [per side], "humans": [bool per side], "sides", "map", "budget", "seed",
## "pack": ruleset id, "title": its name}
var info: Dictionary = {}

func start() -> void:
	pass

func submit(_cmd: Dictionary) -> Dictionary:
	return {"error": "not connected"}

## The screen has finished showing the last packet and is ready for more (the local
## session runs the next computer step then).
func ack() -> void:
	pass

## The current view: round, whose turn, the scenario, every unit (TTPack.view).
func state() -> Dictionary:
	return {}

## The table the battle is on (the layout).
func map_data() -> Dictionary:
	return {}

## How many sides play.
func sides() -> int:
	return int(info.get("sides", (info.get("names", ["A", "B"]) as Array).size()))

## Does a person at this screen decide for this side?
func is_human(side: int) -> bool:
	var h: Array = info.get("humans", [])
	return bool(h[side]) if side >= 0 and side < h.size() else false

## Who decides for a side, as the screen names it: "you", "computer", or "player" (another
## person, over the network).
func controller(side: int) -> String:
	return "you" if is_human(side) else "computer"

## Called every frame by the screen: a network session reads its socket here.
func poll() -> void:
	pass

## True while the session can take no command: one is on its way to the server, or the
## other player is answering a question.
func busy() -> bool:
	return false

## What busy() is waiting for, in a few words for the top bar.
func busy_reason() -> String:
	return ""

## Why the command would be refused now, or "" (asked before sending one over the network).
func check(_cmd: Dictionary) -> String:
	return ""

## Can the battle be saved to a file here?
func can_save() -> bool:
	return false

## The screen is done with the session (a network session says goodbye and closes).
func close() -> void:
	pass

func pending_question() -> Dictionary:
	return {}

# ── Asking before committing (TTPack's shapes) ───────────────────────────────

## The orders a unit may give now: {"unit", "text", "orders": [...], "prefer"}.
func orders(_unit: int) -> Dictionary:
	return {}

## What a command not yet complete would do.
func preview(_cmd: Dictionary) -> Dictionary:
	return {}

## The candidates for an order's target.
func targets(_cmd: Dictionary) -> Array:
	return []

## Where a unit could get to with an order: {"reach", "spots": [[x, y, z, inches]]}.
func move_range(_unit: int, _action: String) -> Dictionary:
	return {}

## Why a unit can't be placed there now, or "".
func deploy_check(_unit: int, _at: Array) -> String:
	return "not connected"

## What the computer would do now in the door's command shape (the smoke and the
## screenshot tools play a person's side by it), or {}.
func suggest() -> Dictionary:
	return {}
