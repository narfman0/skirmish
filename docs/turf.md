# Turf in code

Turf (in full, No Man's Turf) is the owner's own gang-skirmish ruleset: `docs/turf_rules.md` is the
rulebook, `rulesets/turf/` the code, `rulesets/turf/packs/` the data, `rulesets/turf/tables/`
the tables. It runs headless on the shared engine (`addons/tabletop/`) and does not use the
other ruleset pack in any way.

## Where things are

| File | What |
|---|---|
| `turf_data.gd` (`TurfData`) | Loads data packs (the base pack, then setting packs over it). |
| `turf_fighter.gd` (`TurfFighter`) | One fighter on the table: a `TTUnit` with a stat line, gear, skills, state and conditions. |
| `turf_gang.gd` (`TurfGang`) | Rosters: costs, stat lines, every gang-building rule with its reason, random legal gangs, fighters from roster entries. |
| `turf_rules.gd` (`TurfRules`) | The battle: the round, every action, movement over levels, shooting, Fights, trauma, nerve, reactions. |
| `turf_scenario.gd` (`TurfScenario`) | Crews, objectives, Work, scoring, late arrivals, instant wins, the final result. |
| `turf_deploy.gd` (`TurfDeploy`) | Deployment zones, the placement order, Lurkers, coming on at an edge. |
| `turf_ai.gd` (`TurfAI`) | The computer player and its answers to questions. |
| `turf_command.gd` (`TurfCommand`) | Commands as plain data. |
| `turf_match.gd` (`TurfMatch`) | Set up, submit, questions, the computer's moves, replay. |
| `turf_snapshot.gd` (`TurfSnapshot`) | A battle as JSON and back. |
| `turf_campaign.gd` (`TurfCampaign`) | The campaign in steps, as JSON. |
| `turf_pack.gd` (`TurfPack`) | Turf through the engine's ruleset-neutral door, `TTPack`. |
| `turf_book.gd` (`TurfBook`) | Writes the rulebook's appendix from the data. |
| `turf_tablegen.gd` (`TurfTableGen`) | Random tables for one-off battles: made from a seed and a few choices, checked, thrown away and made again until every check passes. |

## Playing a battle from code

```gdscript
var b := TurfMatch.setup_match(["bruisers", "swifts"], 800, 7, {"table": "towers", "scenario": "grab"})
TurfMatch.play(b)                      # the computer on every side, to the end
print(b.rules.winner(b))               # a side, or -1 for a draw
var again := TurfMatch.replay(b.state.setup, b.get_meta("commands"))   # the same battle
var saved := TurfSnapshot.to_json(b)   # and TurfSnapshot.from_json(saved)
```

With a person on a side, give `"humans": [false, true]`: commands come from the person, and a
command that needs an answer from side 1 returns `{"ask": question}`; submit
`{"type": "answer", "value": ...}` and it goes on. `TurfMatch.ai_command(b)` gives what the
computer would do next for whoever is to act, `TurfMatch.ai_step(b)` does it.

Tools (all through `tools/client_godot.sh`, under `timeout`):

| Tool | |
|---|---|
| `tools/turf_battle.gd -- gangs=a,b[,c] seed= games= table= scenario= swap=1` | One battle with its events, or a tally. |
| `tools/turf_sim.gd -- a= b= games= scenario= budget=` | One pairing on every table, seats alternating; a `RESULT` line. |
| `tools/turf_sim_all.sh [games] [scenario] [budget] [jobs]` | Every pairing in parallel; checks errors, refusals, unfinished battles, seat balance and the 35-65 band. |
| `tools/turf_campaign.gd -- gangs= cycles= seed=` | A campaign saved and loaded after every step, checked against one never saved. |
| `tools/turf_book.gd` | Writes the base pack's tables into the rulebook. |
| `tools/turf_tables.py [--show]` | Writes the hand-made tables (mirrored through the centre, or turned four ways); `--show` prints maps. |
| `tools/turf_tablegen_sweep.sh [seeds=500] [jobs=20]` | Every combination of the generator's choices over many seeds, in parallel: no table may fail; tries, time and a hash of each table. |
| `tools/turf_sim_gen.gd -- sides=2..4 games= seed=` | Battles on generated tables with two to four gangs: seats, gangs, refusals, time by table height. |
| `tools/turf_table_make.gd -- code= [zones=] [name=] [title=]` | Makes a table with the generator and keeps it as a hand-made one (`rulesets/turf/tables/<name>.json`). |
| `tools/turf_check_scripts.gd` | Compiles every engine and Turf script, to find warnings that are errors. |

## What is implemented

Everything in the rulebook, sections 3 to 14, with these exceptions and readings:

- **Doors and walls** (section 5) are the engine's walls and doorways (`docs/layouts.md`):
  no base's centre within 0.6" of a wall, so "nobody stands against one so close that their
  base would be in it" is exactly that; a doorway joins the places in front of it (centres
  0.6" to 1.35" from it) on its storey. Every door's state is `b.state.doors` ({id: open}),
  set from the table at the start (`TurfRules.init_doors`) and handed to the space
  (`sync_doors`) after a load, a restore and a rewind for a question. A move's plan lists the
  shut doors it opens (`plan.doors`, in path order with jumps, so a fall stops the doors
  after it shut); `follow` opens them (a `door` event each). `move`/`run` take `"close"`:
  [door ids] (`close_check` says why not); the move is planned 2" a door shorter and the
  doors are shut after it, if the fighter did not fall or go Down. "Their base within 1" of
  its doorway" is `TTSpace.at_door(..., AT_DOOR)`. Doors as an objective (Work) are not
  built.
- **A Lurker's set-up** (section 12): "where a fighter could walk to from the ground" is
  `TTSpace.from_ground` under the Lurker's own move options with no jump (`move_opts(u,
  {"no_jumps": true})`: stairs, ramps, ladders, doors opened on the way, steps down to 2",
  gaps to 1"), from anywhere on the ground, however far, with nobody in the way
  (`TurfDeploy.check`). The computer's spots go through the same check.
- **Shooting at a target in base contact with an enemy of another gang** (three-way battles)
  is allowed; only a target Locked with one of the shooter's own friends is refused.
- **Lines of sight, cover and distances** are the engine's (`TTFlatSpace`): nine rays from an
  eye an inch over the base; "in cover" is standing in a `cover` piece or five of the nine
  rays stopped. The book's words ("mostly hidden") mean exactly that.
- **"Within N inches"** is edge of base to edge of base in three dimensions; base contact is
  0.05" or less.
- **Moves end clear of other fighters by 1"** (the engine's clearance), except a Charge or
  Close in that ends in contact with its target. A Break away must end out of contact.
- **Free strikes in a Break away** come from every enemy Locked with the fighter, Pinned or
  not.
- **Spread** hits fighters within N" of the target edge to edge, friend or foe, Down ones too.
- **Flee** goes straight away from the nearest enemy the fighter can see (or who is in contact),
  else toward the gang's own deployment zone.
- **A falling fighter** lands where the engine's `landing` puts them: the first surface below,
  within 2" of the foot of the edge. The fall's Damage is 1, 2 past 6", 3 past 12"
  (`TurfRules.fall_damage`).
- **Up is by stairs, ramps and ladders only.** Every move Turf makes passes
  `"climb_faces": false` (`TurfRules.move_opts`), so the engine's face climbs (a solid block
  an inch or more tall, or a piece marked `"climb": true`) are switched off for previews,
  the reach shading, the computer player and the rules alike; a rise of the engine's step
  (0.6") or less is walked. A climb the search made by a ladder is drawn and paid on the
  ladder, never on the face beside it.
- **Ladders** reach from their foot to their top; one inside a building joins each floor to
  the next. Down a ladder is climbed (it costs its height, no jump test); off any other edge
  it is a step down or a jump.
- **Priority** rerolls only among the gangs tied for the top.
- **Hold tests** count the whole crew (late fighters too) and come in seat order; two gangs
  may quit at the same end step (then neither wins).
- **The campaign's challenges** pair only two gangs per battle; a three-gang campaign battle
  is not built.

The computer player is a heuristic, not a search: it picks the fighter with the most to do,
then one action at a time (Call first for a leader with friends near; finish a Down enemy;
fight or break away when Locked; Work an objective; tend a Down friend; the best expected
shot or charge; close in; reload; move). Moves are scored by progress to the scenario's goal,
cover from the two nearest enemies, height for shooters, staying out of enemy charge reach,
and avoiding jumps; it also considers the raised spots it can get to this move by the ways
the rules allow (stairs, ramps and ladders up, doors opened on the way; `TTFlatSpace.reach`).
Doors: its moves open shut doors on the way like anyone's (2" each, counted in the path it
is offered); after picking a move it shuts one door the move goes through or the fighter
stands at when shutting it leaves fewer lines of sight from enemies who shoot to the fighter
where it ends or to a friend, and the move still gets there with 2" less
(`TurfAI._doors_to_shut`). It never opens a door just to look through it. Questions: it Hits
the dirt when the hits could put the fighter Down (or two or more hit), and always Snap shoots.

## Data formats

### A pack (`rulesets/turf/packs/<id>/`)

Any of these files; a setting pack gives only what it changes.

**pack.json** `{"id", "name", "text", "money": name of the money, "roles": {role: name},
"stats": {stat: name}, "categories": {category: name}, "conditions": {condition: name},
"remove": {kind: [ids]}}`. Roles: `boss`, `second`, `specialist`, `crew`, `greenhorn`,
`outsider`. Stats: `move`, `aim`, `fight`, `body`, `health`, `nerve`. Categories: `melee`,
`pistol`, `basic`, `special`, `heavy`, `thrown`, `armour`, `kit`.

**weapons.json** `{"weapons": [{"id", "name", "cat", "short", "short_acc", "long", "long_acc",
"punch", "plus_body" (Punch is Body + punch), "pierce", "damage", "rel" (0: never jams),
"traits": {trait id: true or a number}, "cost", "rarity"}]}`. A hand weapon has no `short` or
`long`. Trait ids the code knows: `rate`, `close`, `cumbersome`, `spread`, `ignite`, `shove`,
`keen`, `guard`, `quiet`, `few`, `two_handed`, `stun`.

**traits.json** `{"traits": [{"id", "name", "text"}]}`: names and texts of the trait ids.

**gear.json** `{"gear": [{"id", "name", "cat", "armour" (armour number), "move" (change),
"effect", "cost", "rarity", "text"}]}`. Effects the code knows (by the item id): `shield`,
`scope`, `grip_boots`, `goggles`, `tonic`, `medkit`, `ammo_belt`; armour is any item with
`armour`.

**skills.json** `{"families": [{"id", "name", "text", "learned": false for a gang-only
family}], "skills": [{"id", "name", "family", "text"}]}`. The rules know skills by id:
`heavy_hands`, `battering_charge`, `vice_grip`, `wild_swings`, `steady_aim`, `second_shot`,
`through_the_gap`, `gun_care`, `long_legs`, `sure_feet`, `slip_free`, `quick_start`,
`born_leader`, `cool_head`, `spot_weakness`, `planner`, `hard_to_kill`, `thick_skin`,
`stubborn`, `second_wind`, `unseen`, `lurker`, `blindside`, `fade`, `safety_in_numbers`,
`shield_wall`. A new id does nothing until code knows it; a renamed one keeps its rule.

**gangs.json** `{"gangs": [{"id", "name", "style", "text", "traits": [skill ids every fighter
has], "armoury": [item ids the gang can get], "types": [{"id", "name", "role", "cost",
"stats": {...}, "gear": [categories], "primary": [families], "secondary": [families],
"skills": [skills it starts with]}]}]}`.

**outsiders.json** `{"outsiders": [{"id", "name", "role": "outsider", "cost", "upkeep",
"stats", "kit": [item ids, fixed], "skills", "text"}]}`. The `doc` id gives the lasting-harm
bonus.

**holdings.json** `{"holdings": [{"id", "name", "income": {"dice", "times", "plus"}
(dice D6 x times + plus), "perk", "text"}]}`. Perks: `trade`, `clinic`, `priority`, `tunnels`,
`recruit`, `train`, or "".

**scenarios.json** `{"scenarios": [{"id", "name", "kind", "sides": 2 or "any", "rounds",
"crew": {"all" | "attacker" | "defender": {"choose": n, "chance": {"dice", "sides" (3 for
D3), "plus"}, "late": bool}}, "deploy": "edges" | "raid" | "ambush", "dark", "late_on",
"loot", "radius", "from_round", "targets", "work", "escape", "text"}]}`. Kinds: `scrap`,
`grab`, `hold`, `raid`, `night_run`, `ambush`.

Merging: an entry whose id is known is merged key by key (lists of entries with ids by id, so
a setting can rename one fighter type of a gang); a new id is added; `remove` drops.

### Adding a setting pack

1. Make `rulesets/turf/packs/<setting>/`.
2. Rename: `{"id": "rifle", "name": "Longbow"}` in `weapons.json`, `{"id": "mob", "name":
   "Peasants", "types": [{"id": "mobber", "name": "Peasant"}]}` in `gangs.json`, `roles`,
   `money` and `categories` in `pack.json`.
3. Add: new weapons and gear from the existing traits and effects, new gangs and fighter types,
   new holdings with existing perks, scenarios of existing kinds.
4. Remove what does not fit: `"remove": {"weapons": ["launcher"]}` in `pack.json`.
5. Load it: `TurfData.load_packs(["<setting>"])`, or pass `"packs": ["<setting>"]` to
   `TurfMatch.setup_match`, `prepare` or `TurfCampaign.start` (it is kept in the setup, so
   replays and saves use it).
6. Run `tests/test_turf_data.gd` (it builds a setting pack and plays it) and
   `tools/turf_sim_all.sh` for balance; regenerate a rulebook appendix with
   `TurfBook.tables(TurfData.load_packs(["<setting>"]))`.

### Tables (`rulesets/turf/tables/*.json`)

The engine's layout format (`TTTerrain`; `docs/layouts.md` describes it), 36" square,
loaded by the neutral `TTLayouts`. Traits Turf reads: `cover`, `blocks_sight`, `impassable`,
`elevated`, `ladder`, and `hazard` (a fighter ending a move in it takes a Punch 3 hit). Pieces
keep a `look` from the client's list. `tools/turf_tables.py` writes them; every raised
surface is reached from the ground by walking, stairs and ladders, or is marked
`cover_only` (containers at work, crates, stalls) and reached by nobody that way, and every
objective lands within reach (`tests/test_turf_match.gd` checks; `tools/turf_reach.gd`
prints each piece's share). Two are built round height,
the same from every corner for two to four gangs: **Highrise** (towers of five storeys,
terraces of three, bridges at 9" and 12") and **The stacks** (scaffold towers of four
storeys, gantries at 6", container stacks). A building of storeys is a hollow piece with
`floors` every 3", `cover` (inside is cover; its walls have windows, as every walled piece
that blocks sight has unless the table says not), a ladder inside, and doors: on the ground
floor, and where its outside stairs, a gantry or a bridge meets a storey (Highrise also has
a door from each tower onto its terrace's roof; Foundry's hall one each side). The tables'
doors are written by `tools/turf_tables.py` (`door(...)`, next to their building) and start
shut. `tests/test_turf_doors.gd` checks that every surface of every table is reached from a
deployment zone's ground with doors opened on the way.

### Generated tables (`TurfTableGen`)

A table made for one battle, in the same format, from **choices** and a **seed**:

| Choice | Values |
|---|---|
| place (`kind`) | `yard` (containers and stacks, crane towers with gantries, wrecks), `streets` (houses of one to five storeys, bridges between them, stalls, sheds), `works` (pipes, catwalks on legs with stairs and ladders, halls with floors inside, pits), `ruins` (broken walls, roofless shells, gutted towers, rubble, craters) |
| `height` | `flat` (nothing to stand on over 1.5", and nothing to climb: walls and crates are cover), `low` (one or two storeys, nothing over 6.5"), `tall` (at least one structure of three to five storeys) |
| `crowd` | `sparse`, `normal`, `dense` (how much of the table is built on, and the cover range checked) |
| `size` | 30, 36 or 48 inches square |
| `seed` | any number |

A **code** holds them, readable and typeable: `streets-tall-dense-36-4821`
(`TurfTableGen.code_of`, `parse`; a bare number is a seed with the defaults). The **zones**
are not a choice: they follow the scenario and the number of gangs (`zones_for`): `edges`
for two gangs, `corners` for three or four, `raid` and `ambush` for those scenarios. The
same code gives the same table for the same zones.

The table is played from `"table": "gen:<code>"` (`TurfMatch.setup_match`, the door's
`"layout"`). The battle keeps the whole layout in its setup (`setup.layout`), so a replay, a
save and the server's record never make it again: a later change to the generator can't
break them.

**How it is made** (`TurfTableGen._Gen`, one try): structures of the place and height, each
with its own way up (a ladder inside joins every floor; outside stairs, deck ladders; no
face is climbed) or cover by design, marked `cover_only` (docs/layouts.md): containers and
container stacks in a yard or works get no ladder, nor do crates and stalls; in the streets
a shed gets a ladder up one face two times in five and is cover otherwise; bridges between
buildings facing each other 2" to 6" apart at a floor both have; screens (walls, containers, blocks, pipes, or tarps and thickets that stop sight
but not feet) until no line of sight joins two sides' zones; cover to the crowd; a hazard
or two. A building's ways in are doors (a ruin's are openings): up to three on its ground
floor (its back, its left and its right; one with no ground in front of it, past the
table's edge or into something solid, is taken off when the table is done), one at the top
of its outside stairs, one where its deck (a tower's at 6") or a bridge meets a storey; a
doorway is placed with its building (the building's room is what is checked), and a
building's walls count as blocking the ground when a piece is checked for cutting ground
off. The reach check goes through doors (a shut one can be
opened); the sight check takes every door shut, as they start. Every piece is placed with its images under the table's symmetry (a half turn for
edges and ambush, quarter turns for corners, a left-right mirror for a raid, whose
attacker's edge and defender's half keep their roles), so the table is the same from every
seat: fair by symmetry, not by simulation. A piece is not placed where it would cut ground
off from the first zone. Its draws are integers from its own `RandomNumberGenerator`
(seeded from the code, the zones and the try's number), every length is on a quarter-inch
grid; the battle's dice are never touched.

**The checks** (`TurfTableGen.check`; a try that fails any is thrown away and the next
made, up to 60; `make` reports the tries; from the 30th try a building may stand where a
Grab crate can fall, its ground floor taking the crate):

- every piece on the table; no two overlap (a ladder may stand in or against what it
  climbs; a container may stand on another); the table is its own image;
- height as chosen, no structure over 15", no ladder climb over 6"; a low or tall table has
  somewhere 2" up or more reached from the ground (the first structure of a low yard or
  works is a deck with its ladder, of low streets a house);
- each deployment zone clear (only rubble; a raid's half and an ambush's centre may hold
  walls and thickets but nothing to stand on, no hazard), open (85%, 60% for the big ones,
  of where a fighter's centre may be set up), its table edge open to late fighters (60%);
- every place to stand reached from the ground without a jump test (walking, stairs and
  ramps, ladders up to 6", steps down up to 2", gaps up to 1" taken either way, doorways; no
  face climbed), except on pieces marked `cover_only`; and the ground reached back from every
  place, those too (drops up to 6" allowed);
- every zone joined to the others on the ground;
- every door and opening leads somewhere: places on both sides of it (or a ladder up to it);
- no ladder reaches through a building's wall (`TurfTableGen.ladders_through_walls`: a
  ladder inside that stands too near a wall reaches over it at the roof, which has no
  walls; the generator's inside ladders stand 1" in from the walls, the hand-made ones 1.5");
- (objectives, below) a spot within a wall's reach is passed over, as `TurfScenario.stand_spot`
  passes it over: there only a roof has room, and a crate does not land on a roof by a wall;
- every spot a scenario puts an objective at (the centre marker, every place a Grab crate
  can fall, the raid's caches) lands, by `TurfScenario.stand_spot` (on the ground, rulebook
  section 12), within 3" on ground reached from the first zone and out of hazards;
- no line of sight from any zone to another side's zone (zones hold only ground, so the
  question is flat and exact: eyes every quarter inch along each zone's edge, blockers
  merged where they touch and shrunk by more than half that spacing, so a line missed
  between two eyes is missed by neither; Lurkers, who set up anywhere 10" from enemies,
  are not covered);
- the share of open ground within 1" of cover in the crowd's range (sparse 22-50%, normal
  32-65%, dense 35-80%).

**Adding a place:** a name in `KINDS`, `KIND_NAMES`, `KIND_TEXT`; a branch in `_structures`
(what stands tall, low and flat), `_screen_piece` (what closes a line of sight), `_place_small`
(its cover) and `_hazards`; pieces with looks the open look draws (`docs/layouts.md`). Then
`tools/turf_tablegen_sweep.sh kind=<new>` must make every combination, and
`tools/turf_sim_gen.gd kinds=<new>` show no gang or seat favoured.

### Rosters

`{"gang", "name", "fighters": [{"uid", "type", "name", "gear": [ids], "skills": [learned],
"adv": {stat: steps better}, "harm": {stat: steps worse}, "xp", "xp_total", "advances",
"laid_up", "captive"}]}` (`TurfGang` header).

### Commands and setup

`TurfCommand` lists every command: `activate` (one action; params as `TurfRules` takes them,
units as ids, points as `[x, y]`, a level as `<key>_z`, `answers` once answered), `deploy`
(`at`, `z`), `set_aside`, `begin`, `withdraw`, `note`; `TurfMatch.submit` adds `answer`.
`b.state.setup` is `{"seed", "rosters", "scenario", "attacker", "crews", "table", "packs",
"humans", "perks"}`, plus `"layout"` (the table itself) when it was generated; with the
command log (`meta "commands"`) it replays the battle.

### Questions

`{"key", "side", "kind": "duck", "unit", "unit_name", "attacker", "attacker_name", "weapon",
"hits"}` answered `true`/`false`; `{"key", "side", "kind": "snap_shot", "unit", "unit_name",
"attacker", "attacker_name", "weapons": [ids]}` answered with a weapon id or `""`.

### Events

Every event has `type` and `round`. Types: `roll_off`, `deploy`, `set_aside`, `round`,
`priority`, `move` (`kind`, `from`, `from_z`, `to`, `to_z`, `path`, `heights`, `inches`),
`door` (`door`, `open`, and `unit`, `name` of who opened or shut it),
`jump`, `fall`, `hazard`, `shoot` (`weapon`, `need`, `mods`, `cover`, `rolls`, `hits`,
`duck_rolls`, `results`, `spread`, `ignite`, `jam_roll`, `jammed`), `duck`, `charge`,
`snap_shot`, `charge_failed`, `fight` (`weapons`, `need`, `mods`, `rolls`, `hits`, `guarded`,
`results`), `shove`, `break_away`, `break_roll`, `damage`, `trauma`, `down`, `out`, `crack`,
`steady`, `rally`, `flee`, `shout`, `tonic`, `call`, `enter`, `reload`, `work`, `drop`,
`escape`, `tend`, `finish`, `pull_together`, `burn`, `activation_end`, `bleed`, `hold_test`,
`quit`, `score`, `arrival`, `round_end`, `battle_end`, `refused`. A hurt's result:
`{"hurt_roll", "hurt_need", "hurt", "armour_roll", "armour_need", "saved", "damage",
"trauma"}`.

### Snapshots and campaigns

`TurfSnapshot.save` is `{"version", "pack": "turf", "round_no", "active_side", "over",
"sides", "dice", "ai_dice", "state", "space": {"size", "terrain"}, "units", "events",
"commands", "pending"}`. `TurfCampaign` is plain data throughout (its header), saved with
`TurfCampaign.save` and `load_text`; its own dice are inside it.

## Through the door

`rulesets/turf/pack.gd` (`TurfPack`) is Turf's whole face to the client, the server and the
tools (`TTPack`, whose header gives the shapes):

| File | What it gives the door |
|---|---|
| `pack.gd` (`TurfPack`) | setup options (six gangs, the budget, six scenarios, the tables, the generator), `setup_match` from the setup screen's config (random legal gangs from the seed, or built rosters, checked by `setup_problem`), `submit` (the door's commands turned into Turf's own, `native`), `check`, `suggest` (the computer's choice in the door's shape, its dice put back), saves, replays, the public snapshot, the record, its screens, the generator's choices and codes, `preview_table` (the table a config gets, with its zones) |
| `turf_orders.gd` (`TurfOrders`) | the order bar: every action the fighter could take now (`TurfRules.gate` says why not), its size, what it needs (a spot within its reach, a target, a weapon, friends to Call); targets with their tips; previews: a move's way with each climb, drop and jump and what it needs, an attack's chain of chances (from `TurfRules.shot_need`, `fight_need`, `hurt_need`, `armour_need`, the numbers the rules roll against), a charge with its Snap shot warning |
| `turf_view.gd` (`TurfView`) | the HUD's view: each fighter's pose (stand, cower when Pinned, down), outline (Rattled, Battered, burning), tag and panel in words, its look (a kind and what it holds), objectives, the score, the scenario panel, the deployment step with its zones, questions in words with their buttons, the result |
| `turf_text.gd` (`TurfText`) | every event in words with its dice, and its playback cue (a walk along its path, a shot, a clash, a fall or shove, a pose, a fighter removed, a banner) |
| `client/gang_screen.gd` (`TurfGangScreen`) | the gang builder (`screen("builder")`) |
| `client/campaign_screen.gd` (`TurfCampaignScreen`) | the campaign (`screen("campaign")`) |

The commands as the door sends them: `{"type": "activate", "unit", "action", "dest": [x, y,
z], "target", "weapon", "targets": {weapon: id}, "picks": [ids], "close": [door ids]}`
(`picks` become a Call's `fighters`, a dest's z its `dest_z`, Enter's dest its `at`, `close`
the doors a Move or a Run shuts), `{"type": "deploy", "unit",
"at": [x, y, z]}`, `{"type": "set_aside", "unit"}`, `{"type": "answer", "value"}`.

Differences from the engine's defaults worth knowing:

- One `activate` command is **one action**, not a whole activation; the activation ends when
  its actions are spent or with the `end` action, and the fighter's side keeps the turn.
- `submit` may return `{"ask": question}`; the command waits (`pending_question`) until
  `{"type": "answer", "value"}`. Logged commands carry their `answers`.
- Objectives are placed by the scenario's dice, the zones fixed by seat; `withdraw` quits.
- `submit_ai` falls back to `end`.
- Positions in events are `Vector2` in the battle and `[x, y]` in `events_json`; units in
  events are ids with names alongside.
