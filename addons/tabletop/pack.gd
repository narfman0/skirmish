## The door a ruleset pack opens to a client, a server or a tool, so they can pick a
## ruleset without knowing its classes. Everything crossing it is plain data (JSON-shaped),
## except the battle itself, which only the pack reads. A pack lives in its own directory
## under res://rulesets/ and is found there by TTPacks (no other code names it).
##
## A battle goes: setup_match -> deployment commands -> activation commands, each through
## submit. A command that needs an answer from a side that is not acting comes back as
## {"ask": question}; the answer is submitted as {"type": "answer", "value": ...} and the
## command goes on. ai_command gives what the computer would do next for whoever is to act.
##
## What a screen needs is here too, in a shape every pack shares (the client's screens are
## written against it and against nothing else):
##
## Setup (setup_options): {"sides": [min, max], "team_word", "teams": [{"id", "name",
##   "text"}], "budget": {"word", "default", "min", "max", "step"}, "scenarios": [{"id",
##   "name", "text", "sides": [min, max]}], "layouts": [{"id", "name"}], "builder": bool
##   (the pack has a screen to build a team: screen("builder"))}.
## setup_match config (every pack): {"teams": [team id per side], "rosters": [roster or null
##   per side], "budget", "seed", "layout" (name, "random", or "gen:<code>" for a table the
##   pack's generator makes), "scenario" (id or "random"), "humans": [bool per side]}, plus
##   keys of the pack's own.
## Generator (generator(), {} when the pack has none): {"choices": [{"id", "name",
##   "options": [{"id", "name", "text"}]}], "defaults": {choice: value, "seed"}, "code"}.
##   A code (generator_code) holds the choices and the seed in words a player can type.
##
## Commands a screen sends (submit), as plain data:
##   {"type": "activate", "unit": id, "action": order id, "dest": [x, y, z], "target": id,
##    "weapon": id, "targets": {weapon id: unit id}, "picks": [ids], "spells": [...],
##    "close": [door ids] (doors shut as part of a move)}
##   {"type": "deploy", "unit": id, "at": [x, y, z]}, and whatever the deployment state's
##   buttons carry; {"type": "answer", "value": v}.
##
## Orders (orders): {"unit", "text": bbcode (what the unit has left, what it must do),
##   "orders": [order]}, best first: a click on an enemy or the table takes the first order
##   that fits. An order: {"id", "name", "size": "quick" | "big" | "free" | "", "ok": bool,
##   "why": why not, "text": what it does, "pin": keep it in reach on a small screen (End),
##   and what it needs:
##     "dest": {"reach": inches, "kind": "move" | "spot"}   a point on the table
##     "target": {"among": [ids], "side": "enemy" | "friend", "optional": bool,
##                "per_weapon": [{"id", "name", "count"}], "max_targets": n}
##     "weapon": {"among": [{"id", "name", "ok", "why"}], "default": id}
##     "picks": {"among": [ids], "min", "max", "word"}
##     "extras": [{"id", "name", "cost", "ok", "text", "picks": {...}}]   (spells and such)
##   An order with no needs is carried out as soon as it is picked.
## Previews (preview): for a command not yet complete, what it would do: with a dest
##   {"path": [[x, y, z]...], "full", "inches", "reach", "reached", "steps", "end", "word",
##   "warn", "doors": [{"id", "at": [x, y, z], "word"}] (doors this move may also shut, by
##   adding their ids to "close")}; with a target {"ok", "why", "lines": [bbcode], "path"}. targets(): every
##   candidate for the order's target as [{"unit", "ok", "why", "tip": bbcode, "short",
##   "weapons": [ids that reach it]}].
## The view (view): {"round", "rounds", "active_side", "phase": "deploy" | "battle" |
##   "over", "over", "winner" (side or -1; -2 while it goes on), "sides", "score_text",
##   "objectives": [{"pos", "z", "owner", "label"}], "panel" (bbcode: the scenario),
##   "deploy": deployment state (deploy_state), "result" (bbcode, when over), "doors": {door
##   id: open} (the table's doors as they stand now), "units": [unit]}.
##   A unit: {"id", "name", "side", "pos", "z", "removed", "ready" (may be picked to act
##   now), "acting", "activated", "pose": "stand" | "cower" | "down", "outline" ("" or a
##   state), "formation": [[x, y, z]...], "models": [{"look": {"kind", "gear": [...]},
##   "hp", "hp_max"}], "tag" (bbcode after the name on its tag), "panel" (bbcode),
##   "tip" (bbcode), "cost"}.
## Words (describe): for each event {"line": bbcode for the log, "dice": bbcode, "cue":
##   {"kind": "walk" | "shot" | "clash" | "fall" | "remove" | "round" | "banner" |
##   "objectives" | "door" | "", "unit", "target", "hit", "move", "text", "door" (id), "open"},
##   "floats": [[unit, text,
##   colour name]], "hp": {unit id: [hp per model]}, "wait": seconds}.
## Questions: {"id", "side", "kind", "text": bbcode, "options": [{"label", "value",
##   "key"}]}.
class_name TTPack
extends RefCounted

## A short stable id ("turf").
func id() -> String:
	return ""

## A name to show.
func title() -> String:
	return ""

## A line about the pack, for the setup screen.
func blurb() -> String:
	return ""

## Comes first in the menu and setup when the player has not picked one.
func is_default() -> bool:
	return false

## Layout names this pack ships.
func layouts() -> Array:
	return []

## A layout by name (TTTerrain's format).
func layout(_layout_name: String) -> Dictionary:
	return {}

## What can be set up (see the header).
func setup_options() -> Dictionary:
	return {}

## The pack's table generator (see the header), or {} if it has none.
func generator() -> Dictionary:
	return {}

## The code for a set of generator choices ({choice: value, "seed"}), and the choices in a
## code ({} if it is not one).
func generator_code(_choices: Dictionary) -> String:
	return ""

func generator_choices(_code: String) -> Dictionary:
	return {}

## The table a setup config would be played on, for a screen to show before the battle:
## {"layout" ({} if none), "name", "code", "tries", "problems", "zones": [{"side", "rects":
## [[x, y, w, h]]}]}. Made the same way setup_match makes it.
func preview_table(_config: Dictionary) -> Dictionary:
	return {}

## A battle ready for deployment, from plain config (the header's keys, plus the pack's).
## "space" may hold the space to build it on.
func setup_match(_config: Dictionary) -> TTBattle:
	return null

## Why the config can't make a battle, or "" (a refused roster, a missing team).
func setup_problem(_config: Dictionary) -> String:
	return ""

## The sides' names to show.
func side_names(_b: TTBattle) -> Array:
	return []

## Carries out one command (plain data). Returns a plain result, {"error"} with nothing
## changed, or {"ask": question}.
func submit(_b: TTBattle, _cmd: Dictionary) -> Dictionary:
	return {"error": "this pack has no battles"}

## Why the command would be refused now, or "", without doing it.
func check(_b: TTBattle, _cmd: Dictionary) -> String:
	return ""

## The question waiting for an answer, or {}.
func pending_question(_b: TTBattle) -> Dictionary:
	return {}

## "deploy", "battle" or "over".
func phase(_b: TTBattle) -> String:
	return "over"

## The side whose decision is awaited now: a placement or an activation.
func acting_side(b: TTBattle) -> int:
	return b.active_side

## The command the computer would give next (deployment, begin, an action), or {}.
func ai_command(_b: TTBattle) -> Dictionary:
	return {}

## What the computer would do next, in the door's command shape (dest, target, weapon,
## targets, picks; deploy with at [x, y, z]), so a tool can carry it out through a screen.
func suggest(b: TTBattle) -> Dictionary:
	return ai_command(b)

## Does what ai_command says. {"refused": int, "done": bool}.
func ai_step(_b: TTBattle) -> Dictionary:
	return {"refused": 0, "done": true}

## Submits a computer's command: when the rules refuse it, the pack falls back to what
## always works. {"refused": bool, "result"}.
func submit_ai(b: TTBattle, cmd: Dictionary) -> Dictionary:
	var r := submit(b, cmd)
	return {"refused": r.has("error"), "result": r}

## What nobody decides (a battle that begins once deployment is done): carried out after
## every command. Returns true if it did something.
func advance(_b: TTBattle) -> bool:
	return false

## The battle again from its setup and command log.
func replay(_setup: Dictionary, _commands: Array, _opts: Dictionary = {}) -> TTBattle:
	return null

## The whole battle as plain data, and back (onto a given space if one is passed).
func save(_b: TTBattle) -> Dictionary:
	return {}

func restore(_data: Dictionary, _into: TTFlatSpace = null) -> TTBattle:
	return null

## The battle as any player may see it: no dice, no seed, no command log, nothing hidden.
## with_table: include the table (a client gets it once).
func public_snapshot(b: TTBattle, with_table: bool) -> Dictionary:
	var d := save(b)
	for k in ["dice", "ai_dice", "commands", "events", "pending"]:
		d.erase(k)
	if not with_table:
		d.erase("space")
	return d

## For a record that replays: {"setup", "commands", "events"}.
func record(_b: TTBattle) -> Dictionary:
	return {}

## Plain data about the battle for a screen (see the header).
func view(_b: TTBattle) -> Dictionary:
	return {}

## The deployment step for a screen, or {} when nothing is being placed: {"side",
## "step", "text", "units": [ids waiting], "zones": [{"side", "rects": [[x, y, w, h]],
## "circle": [cx, cy, r] or []}], "anywhere", "away_from": [ids], "away_in",
## "buttons": [{"label", "cmd"}] ("unit": -1 in a cmd means the unit picked)}.
func deploy_state(_b: TTBattle) -> Dictionary:
	return {}

## Why this unit can't be placed there now, or "".
func deploy_check(_b: TTBattle, _unit: int, _at: Array) -> String:
	return "nothing is placed in this ruleset"

## The orders a unit may give now (see the header); {} if it can't act.
func orders(_b: TTBattle, _unit: int) -> Dictionary:
	return {}

## What a command not yet complete would do (see the header).
func preview(_b: TTBattle, _cmd: Dictionary) -> Dictionary:
	return {}

## Candidates for an order's target (see the header).
func targets(_b: TTBattle, _cmd: Dictionary) -> Array:
	return []

## Where a unit could get to with this order: {"reach", "spots": [[x, y, z, inches]]}.
func move_range(_b: TTBattle, _unit: int, _action: String) -> Dictionary:
	return {}

## The words and the cue for one event (see the header). dice: the d6s rolled for it.
func describe(_b: TTBattle, _ev: Dictionary, _dice: Array) -> Dictionary:
	return {}

## A question in the shape every screen shows (see the header).
func question_view(q: Dictionary) -> Dictionary:
	return q

## A screen of the pack's own (a Control) for a kind: "builder" (build a team: emits
## done(roster) or cancelled), "campaign". host: the client's object that plays battles
## (see the campaign screen of a pack). Null if the pack has none.
func screen(_kind: String, _ctx: Dictionary = {}) -> Object:
	return null
