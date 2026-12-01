# Design

A turn-based 3D gang-skirmish game with a free camera over a tabletop, faithful to its own
tabletop rules (No Man's Turf, Turf for short, the owner's, `docs/turf_rules.md`), built as an open engine plus
ruleset packs. The owner publishes it under the MIT licence and sells it with Turf as the
game; a setting for it (his world, factions and names) comes later as a data pack on top.

## Layers

| Layer | Where | State |
|---|---|---|
| Engine core: dice, units, battle (any number of sides, questions for the side not acting), space interface, terrain with levels | `addons/tabletop/` | built, headless |
| The door between a ruleset and everything else | `TTPack`, `TTPacks` (`addons/tabletop/pack.gd`, `packs.gd`) | built |
| Ruleset: Turf (the owner's own) | `rulesets/turf/` | the whole rulebook, six gangs, the computer player, six scenarios, campaign, adapter for the screens; see `docs/turf.md` |
| Table: stacked levels, paths, 3D sight and cover | `addons/tabletop/terrain.gd`, `flat_space.gd`; Turf's tables in `rulesets/turf/tables/` | built; format in `docs/layouts.md` |
| Presentation: camera, HUD, playback, figures, menus, touch | `game/` | built for any pack; see `docs/client.md`, `docs/looks.md` |
| Online: server and remote session | `server/`, `game/net/` | built for any pack; see `docs/online.md` |

## Contracts

- **`TTBattle`** owns the round and whose turn it is: sides in seat order, one unit at a
  time, a side with nothing ready passed over. `activate(unit, action, params)` returns what
  happened or `{"error"}` with nothing changed. Everything that happens is appended to
  `events` and emitted as `event`, so a HUD, a log and a test read the same stream. A ruleset
  may ask the side that is not acting (`TTBattle.ask`); a computer side answers through its
  policy, a person's question rewinds the activation and the command waits for the answer.
- **`TTRuleset`** answers: who goes first, what an action does, what happens when an
  activation or round ends, when the battle is over and who won.
- **`TTSpace`** answers positional questions in inches, edge to edge: distance, line of
  sight, cover, and moves. A unit stands at `pos` on a surface `elev` inches up; methods
  that take a point take its level. `TTFlatSpace` answers from `TTTerrain` (a layout parsed
  once: stacked surfaces, a graph over their cells, sight volumes) and previews moves and
  reach for a screen. The client's `TableSpace` extends it and overrides nothing the rules
  read, so a server, a test and the screen measure one table the same way. No navmesh and
  no physics: paths and sight come from data, so a battle computes the same headless, in a
  browser and on a server.
- **`TTPack` is the one door.** The screens, the session, the mirror a remote client keeps
  and the server reach a ruleset only through it: what can be set up, the orders a unit may
  give now and what each needs, previews and odds, questions in words with their buttons,
  the HUD's view of every unit, the deployment step, the words and playback cue for every
  event, saves, replays, the public snapshot. Its header gives every shape. `TTPacks` finds
  packs by directory (`rulesets/<id>/pack.gd`); nothing outside a pack names its classes.
- **Commands and replay.** Everything a player or the computer does is a plain-data command
  through the pack's `submit`; the computer decides with dice of its own. A seed, the gangs
  and the command log replay a battle exactly; a battle saved mid-way continues identically;
  an online match replays from the server's record.
- **`TTDice`** is the only source of randomness: seeded, with a forced queue for tests.
- **Units** are `TTUnit` plus whatever the ruleset adds (Turf's `TurfFighter`: one model with
  its stat line, gear, skills, state and conditions).

## Known limits of the core

- One position per unit (with its level). Turf's fighters are single models, so this is
  exact for it; a ruleset with units of several models draws them in a formation round
  that one position.
- Hidden information: the public snapshot and the packets are the same for every player;
  a ruleset that hides anything needs them filtered per side.
