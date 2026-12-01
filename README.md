# No Man's Turf

A turn-based 3D gang-skirmish game in Godot 4.7, faithful to its tabletop rules: single
fighters with two actions each, tables with levels (roofs, decks, floors, ramps, ladders,
gaps to jump), dice you can see, injuries and a campaign. It plays against the computer,
hot-seat, computer against computer, with two to four gangs on one table, online, on the
desktop, in a browser and on Android, with a mouse and keys or by touch alone. Battles are
fought on hand-made tables or on one made for the battle from a code you can share
(`streets-tall-dense-36-4821`), with buildings up to five storeys high.

The rules are the owner's own, written for this game, and share its name (**Turf** for
short; the engine underneath keeps its working name, Skirmish). The
rulebook is `docs/turf_rules.md`; the code is `rulesets/turf/` (see `docs/turf.md`).

Design: `docs/design.md`. The client: `docs/client.md`. Online play: `docs/online.md`. The
look: `docs/looks.md`. Tables: `docs/layouts.md`. Open work: `docs/todo.md`. Notes for agents
and contributors: `AGENTS.md`.

## Play it

```bash
tools/client_godot.sh --headless --import   # once per clone
godot --path .                     # the game: menu, setup, battle, campaign, online
tools/web_build.sh && tools/web_serve.sh   # the browser build, served locally
tools/server_run.sh                # a game server for online play
tools/android_build.sh             # a debug APK
```

Controls and the shortcut that skips the menu are in `docs/client.md`.

## Run it

```bash
tools/client_godot.sh --headless --import                        # builds the class cache
tools/client_godot.sh --headless -s res://tools/run_tests.gd     # prints ALL PASS
tools/client_godot.sh --headless -s res://tools/client_smoke.gd  # whole battles through the screens
tools/turf_sim_all.sh                                            # every pairing of gangs, computer against computer
tools/client_godot.sh --headless -s res://tools/turf_campaign.gd -- gangs=4 cycles=4
```

`tools/client_godot.sh` runs the Flatpak Godot with a private data dir (`SKIRMISH_XDG`); run
Godot scripts under `timeout`, since a script error in `_init` leaves Godot waiting.

Needs Godot 4.7.1 as `godot` and Python 3.10+ (stdlib only).

## What is here

| Path | What |
|---|---|
| `addons/tabletop/` | The engine, no rulebook in it: seeded dice, units, the battle (rounds, turns for any number of sides, questions for the side not acting), the table space with levels (`TTTerrain`, `TTFlatSpace`), and the door a ruleset opens to a client (`TTPack`, found by `TTPacks`) |
| `rulesets/turf/` | Turf: the rules, six gangs as data, scenarios, the computer player, commands, saves and replay, the campaign, eight hand-made tables (two of them five storeys tall), a random table generator, and its adapter for the screens |
| `game/` | The client: 3D table and camera, the session the screens talk to, HUD, playback, menus, online client, touch, the look |
| `server/` | The game server for online play |
| `tools/` | Test runner, smoke, simulators, pictures, builds |
| `tests/` | Headless tests with forced dice |

`rulesets/` may hold other packs: each registers itself when its directory is there, and a
pack whose directory holds a file named `PRIVATE` is left out of every build.

## Licence

MIT, see `LICENSE`.
