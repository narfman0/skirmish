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
| `tools/turf_tables.py [--show]` | Writes the six tables (mirrored through the centre); `--show` prints maps. |
| `tools/turf_check_scripts.gd` | Compiles every engine and Turf script, to find warnings that are errors. |

## What is implemented

Everything in the rulebook, sections 3 to 14, with these exceptions and readings:

- **Doors** are not in the tables or the rules (the brief lists them as an objective; Work
  covers crates and caches; doors need a terrain piece that opens, which the engine lacks).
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
  within 2" of the foot of the edge.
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
and avoiding jumps; it also considers raised spots within reach. Questions: it Hits the dirt
when the hits could put the fighter Down (or two or more hit), and always Snap shoots.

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
surface must be reachable (`tests/test_turf_match.gd` checks).

### Rosters

`{"gang", "name", "fighters": [{"uid", "type", "name", "gear": [ids], "skills": [learned],
"adv": {stat: steps better}, "harm": {stat: steps worse}, "xp", "xp_total", "advances",
"laid_up", "captive"}]}` (`TurfGang` header).

### Commands and setup

`TurfCommand` lists every command: `activate` (one action; params as `TurfRules` takes them,
units as ids, points as `[x, y]`, a level as `<key>_z`, `answers` once answered), `deploy`
(`at`, `z`), `set_aside`, `begin`, `withdraw`, `note`; `TurfMatch.submit` adds `answer`.
`b.state.setup` is `{"seed", "rosters", "scenario", "attacker", "crews", "table", "packs",
"humans", "perks"}`; with the command log (`meta "commands"`) it replays the battle.

### Questions

`{"key", "side", "kind": "duck", "unit", "unit_name", "attacker", "attacker_name", "weapon",
"hits"}` answered `true`/`false`; `{"key", "side", "kind": "snap_shot", "unit", "unit_name",
"attacker", "attacker_name", "weapons": [ids]}` answered with a weapon id or `""`.

### Events

Every event has `type` and `round`. Types: `roll_off`, `deploy`, `set_aside`, `round`,
`priority`, `move` (`kind`, `from`, `from_z`, `to`, `to_z`, `path`, `heights`, `inches`),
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
| `pack.gd` (`TurfPack`) | setup options (six gangs, the budget, six scenarios, six tables), `setup_match` from the setup screen's config (random legal gangs from the seed, or built rosters, checked by `setup_problem`), `submit` (the door's commands turned into Turf's own, `native`), `check`, `suggest` (the computer's choice in the door's shape, its dice put back), saves, replays, the public snapshot, the record, its screens |
| `turf_orders.gd` (`TurfOrders`) | the order bar: every action the fighter could take now (`TurfRules.gate` says why not), its size, what it needs (a spot within its reach, a target, a weapon, friends to Call); targets with their tips; previews: a move's way with each climb, drop and jump and what it needs, an attack's chain of chances (from `TurfRules.shot_need`, `fight_need`, `hurt_need`, `armour_need`, the numbers the rules roll against), a charge with its Snap shot warning |
| `turf_view.gd` (`TurfView`) | the HUD's view: each fighter's pose (stand, cower when Pinned, down), outline (Rattled, Battered, burning), tag and panel in words, its look (a kind and what it holds), objectives, the score, the scenario panel, the deployment step with its zones, questions in words with their buttons, the result |
| `turf_text.gd` (`TurfText`) | every event in words with its dice, and its playback cue (a walk along its path, a shot, a clash, a fall or shove, a pose, a fighter removed, a banner) |
| `client/gang_screen.gd` (`TurfGangScreen`) | the gang builder (`screen("builder")`) |
| `client/campaign_screen.gd` (`TurfCampaignScreen`) | the campaign (`screen("campaign")`) |

The commands as the door sends them: `{"type": "activate", "unit", "action", "dest": [x, y,
z], "target", "weapon", "targets": {weapon: id}, "picks": [ids]}` (`picks` become a Call's
`fighters`, a dest's z its `dest_z`, Enter's dest its `at`), `{"type": "deploy", "unit",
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
