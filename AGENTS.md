# Notes for agents

Read `docs/design.md` and `docs/todo.md` first. `docs/turf_rules.md` is the owner's rulebook
and `docs/turf.md` its code; the book's appendix is generated (`tools/turf_book.gd`) and
tested against the data. `docs/client.md`, `docs/online.md` and `docs/looks.md` describe
the client, online play and the look. A ruleset pack other than Turf keeps its own docs in
its directory.

## Ground rules

- **The repository is public** (MIT). Everything committed is published: no rules text, data,
  names or art from another publisher's game, no licensed model files, nothing private.
  Agents working in a worktree never push.
- **No names from other publishers' games or settings** anywhere in this repo.
  `tests/test_guard.gd` fails on the owner's list when it is present (`private/banned_terms.txt`,
  git-ignored). Do not paste rules text from any game into code, docs or tests.
- **The owner's rules stay his own.** `docs/turf_rules.md` and `rulesets/turf/` were written
  from scratch: never borrow wording, tables, stat lines, names or lists from a published
  game. The rulebook and the code must agree; a rule changed in one changes in the other,
  with a forced-dice test.
- **Engine and ruleset stay apart.** `addons/tabletop/` knows nothing a rulebook says: no
  stats, no action names, no dice thresholds. A ruleset extends `TTRuleset` and `TTUnit`.
- **One door.** The screens, the session, the online mirror and the server reach a ruleset
  only through `TTPack` (and what it hands out); `TTPacks` finds packs by directory. Nothing
  outside `rulesets/<pack>/` names a pack's classes. A pack whose directory holds a file
  named `PRIVATE` is left out of every build.
- **The rules decide, the space measures.** Rules ask `TTSpace` for distances, line of
  sight, cover and moves and never read geometry themselves. One space answers for a
  table: `TTFlatSpace` on `TTTerrain`; the client's `TableSpace` extends it and must not
  override what the rules read.
- **Levels.** A unit is `pos` plus `elev`; a point's level travels as `z` (or `<key>_z` in
  params).
- **Paths may not depend on earlier questions.** The terrain graph is shared; a query
  switches nodes off and must switch every one back on.
- **Every roll goes through `TTDice`.** A seed plus the gangs plus the command log must
  replay a battle exactly. The computer's own choices go through its own dice (Turf:
  `TurfAI.dice`), never the battle's; a tool that peeks at its choice puts them back.
- **A rule the engine does not apply is reported, never silently dropped.**

## Verify

```bash
export SKIRMISH_XDG=~/.cache/skirmish-tracks/<you>/xdg
tools/client_godot.sh --headless --import            # after adding or renaming a class_name script
timeout 1500 tools/client_godot.sh --headless -s res://tools/run_tests.gd [-- filter]
timeout 1800 tools/client_godot.sh --headless -s res://tools/client_smoke.gd   # whole battles through the real client
timeout 1800 tools/turf_sim_all.sh                   # every pairing, 35 to 65
timeout 1500 tools/client_godot.sh --headless -s res://tools/turf_campaign.gd -- cycles=4
tools/web_build.sh                                   # the web export
tools/client_shots.sh <dir>                          # pictures: look at them
```

Run every Godot script under `timeout`: a script error in `_init` leaves Godot waiting, and
a server started through the wrapper outlives a killed script (stop what you start, by PID).
Flatpak gives Godot its own `/tmp`; keep files Godot reads under your home. Give each Xvfb
run its own display number.

`godot` here is a Flatpak wrapper and Flatpak replaces `XDG_DATA_HOME`, so setting it on the
command line does nothing. `tools/client_godot.sh` sets it inside the sandbox (`SKIRMISH_XDG`
picks the directory); use it for headless runs on a shared machine.

A run passes on its own output: exit 0, the line `ALL PASS`, and no `SCRIPT ERROR`. A new
rule gets a test with forced dice (`b.dice.force([...])`) that says exactly which rolls
happen; check that the test fails when the rule is broken.

## Style

GDScript with tabs and type hints. Comments say what the rule is, in plain words. Units are
inches on the table.
