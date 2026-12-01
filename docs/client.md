# The client

The game on screen: a whole battle of the default ruleset (Turf) on a 3D table with levels,
you against the computer, people at one screen (hot-seat), two to four gangs, over the
network (`docs/online.md`), or the computer against itself; and a campaign. It runs on the
desktop (Forward+), in a browser and on Android (Compatibility renderer), with a mouse and
keys or by touch alone. Everything is in `game/`; the battle itself is a ruleset pack's
(`rulesets/<pack>/`, reached only through `TTPack`) on the engine's table space
(`addons/tabletop/`).

## Run it

```bash
tools/client_godot.sh --headless --import   # once per clone, and after adding a class_name script
godot --path .                           # the game: menu, setup, battle, campaign, online
godot --path . -- battle=1 a=bruisers b=swifts budget=800 seed=3 map=towers scenario=grab humans=10
```

The last line skips the menu: `humans` is a digit per side (`1` a person, `0` the
computer); `sides=3` and `c=`, `d=` give more gangs; `pack=` picks a ruleset other than the
default. Teams are the gang ids of `rulesets/turf/packs/base/gangs.json`, tables the names
in `rulesets/turf/tables/` (`docks`, `foundry`, `highrise`, `market`, `rooftops`, `scrapyard`,
`stacks`, `towers`), or `gen:<code>` for a table made for the battle (`map=gen:streets-tall-dense-36-7`),
scenarios `scrap`, `grab`, `hold`, `raid`, `night_run`, `ambush` (or `random`).

`godot` is a Flatpak wrapper on the dev machine, and Flatpak replaces `XDG_DATA_HOME`.
`tools/client_godot.sh` runs the same Godot with a private one (`SKIRMISH_XDG` picks it)
and links the export templates into it. Use it for every headless run on a shared machine.
Flatpak also has its own `/tmp`: keep anything Godot must read under your home.

## Playing

**Setup** (`SetupScreen`, from the ruleset's `setup_options`): the ruleset when there is more
than one, how many gangs (two to four), the budget, the scenario (or one drawn by the seed),
the table (or one drawn), the seed; for each gang who plays it (you or the computer; online
also the other player) and its roster: a random legal gang drawn from the seed exactly as
the battle will draw it (the crew is listed), or one from the gang builder.

The table may be **made for this battle** (the ruleset's generator, `TTPack.generator`):
a pick for each of its choices (Turf: place, height, crowd, size), the **code** that holds
them and the seed (read it, type or paste one and press Enter, share it: whoever types it
gets the same table), and **Another** for a new seed. Beside the settings the table is
drawn from above (`TablePreview`, from `TTPack.preview_table`): every piece shaded by how
high it stands, buildings with their storeys counted, stairs and ladders, the deployment
zones of the scenario in each side's colour; under it, its name and how many tries it took.
Online the server makes the table from the code (for the scenario it draws when it is
random); both players get the same one.

**The gang builder** (Turf's `TurfGangScreen`, opened from setup): hire fighters of the
gang's types and outsiders, name them, buy each one's weapons, armour and kit from the
armoury, and see the cost and every rule the gang breaks with its reason as it changes; a
random legal gang; save and load (`user://gangs/`).

**Deployment** as the scenario says: gangs place one fighter at a time in seat order; the
zones are outlined (yours bright, the others dim), the ring under the pointer is green when
the spot will do and red with the reason when not; Lurkers may be held back and placed
later at least 10" from every enemy, where a fighter could walk to from the ground (not on
a container or anything else with no way up). Late arrivals come on later with Enter: they are
listed on the order bar as "off the table" until then.

**An activation** is two actions. Pick a fighter (ringed when it may act; Tab or Next for
the next one); the order bar lists what it may do now, each order with its size (quick,
big, free) and greyed with the reason when it can't be given; the bar's first line says
what is left and what must come first (Steady when Pinned, Rally when Rattled, Locked in a
fight). A click on the table picks the shorter move that gets there (Move, else Run); a
click on an enemy picks the first attack that reaches it (Finish, Fight, Shoot, Aim, Open
fire, Charge, Close in); a click on a friend picks Tend or Shout; or pick an order and then
what it needs. Orders that need nothing (End, Steady, Rally, Tonic, Pull together) are
given as soon as they are picked. After the first action the fighter stays picked for its
second.

**Previews.** Picking a fighter shades where it can go on every level: green within a Move,
amber within a Run. The pointer over the table draws the way it would go, up stairs and
ladders and down drops, with its length and its height at the end; each ladder, drop,
jump and door on the way is labelled with what it costs or needs ("up a ladder 3" (costs
3.2")", "jump down 4" (needs 3+)", "jump a 2.0" gap (needs 3+)", "open the door (2")"); a
ring and a line down show which level the pointer is on. Nothing is climbed by its sides
(Turf, section 5), so the shading and the way drawn never go up a container's or a wall's
face: a raised place with no stairs or ladder stays unshaded unless a jump down or across
reaches it. Once the spot is picked, the bar offers **Shut door** for each door the move
could also shut (one it goes through or one the fighter stands at, 2" more each, a toggle
by mouse or by touch); picked, the move is measured again with the 2" off and the door is
labelled "shut the door (2")" on the way. With an attack, the targets in reach are ringed green and the others grey;
the pointer over one shows, and picking it lists in the bar, the chance at each step of the
attack chain: the dice, the hit roll with every modifier (range, aim, high ground, cover,
battered, ganging up), the hurt roll, the armour roll, the damage, the chance at least one
die gets through and what that does to the target's Health; whether it may Hit the dirt;
the jam risk. A charge shows its path round the terrain, any jump on the way, and whether
the target may Snap shot first. Call rings the friends that may come (violet).

**Questions** for the side not acting (Hit the dirt when shot, Snap shot when charged) are
asked of a person on their own buttons (Y / N on a keyboard) and answered by the computer
for its own sides, in local, hot-seat and online games; the camera goes to the fighter
asked about.

**On the figures and in the panel.** Each fighter's state reads on its figure and its tag:
Down fighters lie on the ground, Pinned ones cower, Rattled ones have an amber outline,
Battered ones a red one, burning ones smoke and glow, fighters that have activated go grey;
the tag gives health and the states in capitals (PINNED, DOWN, BATTERED, RATTLED, BURNING,
LOCKED, CARRYING). The unit panel has the stat line, health and armour, every state, the
actions left, each weapon with its profile (jammed, uses left), gear and skills.

**Playback** walks fighters along their paths (up and down levels), falls and shoves them,
draws tracers, makes figures aim and fire or swing and flinch, lays them down or takes them
off, shows each event's dice in a strip under the top bar and its words in the log.

| Mouse and keys | |
|---|---|
| WASD or arrow keys | pan |
| Q / E, or drag with the middle button | turn the camera |
| mouse wheel, `+` / `-`, PgUp / PgDn | zoom (the view tips towards top-down as it pulls out) |
| `[` / `]` | the level control: one level lower / higher |
| Home | back to the table's centre |
| left click | pick a fighter; the table to move; an enemy to attack; a friend for Tend, Shout or Call |
| Shift + click on a second enemy | Open fire: weapons with nothing aimed yet fire at it |
| 1 - 9 | the order bar's orders, in order |
| Space or Enter | Go: carry out the order |
| Esc or right click | step back (target, spot, order, selection) |
| Tab | next fighter that can act |
| Y / N | answer a question |
| F | playback speed ×1, ×2, ×4 |
| L | hide or show the battle log |

The tool column at the right edge has a button for each thing only a key did: Next unit,
Centre, Speed, Log, Levels with Lower and Higher (on a table with levels), Scenario, Save,
Leave (and Result after the end).

| By touch | |
|---|---|
| tap | what a left click does |
| drag one finger | pan (the table follows the finger) |
| pinch / spread two fingers | zoom |
| turn two fingers round each other | turn the view |
| hold a finger still | what hovering shows: a fighter's details, the chances against it |
| the order bar's buttons | every order, Go and Back; a weapon's "switch" moves it to another target |

Touch mode is on when the device has a touch screen (or with `touch=1` on the command
line). Mouse and keys keep working beside it.

**Screen sizes.** The 2D canvas is scaled by the screen's physical size (`UI.fit`): its short
side holds 110 units an inch, between 400 (a phone) and 720 (a monitor). A small canvas is
"compact": the unit panel is one line (name, health, state) that opens with More; the orders
are one band along the bottom whose buttons scroll sideways, with Go and Back always in
reach; the scenario panel opens from the tool column; the log starts hidden; the help line
goes. On a phone the panels leave most of the table in view while ordering
(`tools/reach_touch_smoke.gd` measures how much they cover). Name tags are never drawn over
or behind a panel. The menu, setup, builder and campaign screens fold up and scroll. A phone
held upright is asked to turn sideways (the Android build is locked to landscape).

**Levels.** Floors, roofs and decks over the fighter being ordered, over what it aims at, or
between them and the camera are cut away, so it is seen and the pointer picks through to
it. The level control cuts the whole table down to a height: **Levels** steps down a level
at a time and back to everything; **Lower** and **Higher** (keys `[` and `]`) go one level
down or up and stop at the ground and at everything. The levels are the heights people
stand at 2" up or more, those within an inch of each other taken as one, so on a building
of five storeys each storey is one tap from the next, by mouse or by touch. Move shading on
levels cut away is not drawn.

**Doors.** A building's walls are drawn with their doorways open in them; a door stands in
its doorway, a plank leaf on a steel frame, shut or swung open into the building (an
opening is just the gap). The view carries every door's state (`doors`); a `door` cue in
playback swings the door as the fighter gets there, and a view brought up to date sets them
at once. A door is cut away with the wall it is in. The owner's look keeps the open look's
buildings and doors.

**Which storey.** A fighter off the ground has its height on its tag ("9" up"). A fighter
hidden behind a wall, a floor or a roof shows through it as a silhouette in its side's
colour, so fighters inside buildings are seen at the default camera without cutting
anything away. A move's way up through a building labels each ladder up and down.

**Campaign** (Turf's `TurfCampaignScreen`): start one with two to six gangs (you or the
computer for each) and a number of cycles; each cycle the challenges (who fights whom, for
which holding, in which scenario, on which table), your battles on the table and the
computer's played out, what follows them (lasting harm, captives, pay, experience,
standing), downtime (a task for each of your fighters), and between cycles your gang's
advances and the market (buy, sell, recruit, let go). Every gang's roster and holdings can
be opened. Saved after every step under `user://`, which the browser build keeps.

**Saving.** Save (tool column) writes the battle under `user://saves/`; Continue from the
menu goes on with it exactly.

## How it is built

**The battle is synchronous, the screen is not.** The rules resolve a command at once. The
screen never reads the battle: it plays back what the session sends, one step at a time
(`PlayScreen.queue`), and takes input only when the queue is empty and a person here is to
act.

**One door to the battle: `game/session/`, and to the ruleset: `TTPack`.**
- `GameSession` is the interface the screens use; everything crossing it is JSON-shaped, so
  a remote session stands in for it. Its header gives the packets; `TTPack`'s header gives
  the orders, previews, questions, the view and the words.
- `LocalSession` runs a battle through its pack: it builds it on the 3D table's space, paces
  the computer to the screen (one step per `ack()`), asks a person the questions the rules
  leave to the side not acting, and sends packets (events, the pack's words and cue for each,
  the paths moves took, the dice, the view). It names no ruleset.
- `LoggedDice` keeps every d6 handed out, for a pack whose events don't carry their dice.

**The table: one terrain, one space.** The layout is the pack's data (`docs/layouts.md`),
parsed once by `TTTerrain` into stacked surfaces, a graph of their cells and sight volumes.
`TableSpace` extends `TTFlatSpace` and overrides nothing the rules read; it adds the move
log (the path and heights each move took) and formations. `TableMap` is the screen's view of
the same terrain with each piece's look; `TableView` builds the 3D table from it and picks
points from the terrain data (`pick_surface`), not by physics. `TableCamera` orbits a focus
that follows height.

**The screen: `game/play/`.** `PlayScreen` (playback by cue, the order bar's logic from the
pack's orders, deployment, levels, marks on the table), `PlayHUD` (top bar, log, unit panel,
order bar, scenario panel, questions, dice strip, result, tool column), `UnitView` (figures
at their height, poses, outlines, rings), `UnitTags` (2D name tags that stack and keep out
of panels, rising words), `OrderBot` (plays a person's side through the screen's own code,
from the pack's suggestion; the smoke, pictures and browser checks use it).

**Menus: `game/ui/`.** `MenuScreen`, `SetupScreen`, `OnlineScreen`, `UI` (theme, builders,
the canvas scale, touch mode, the ruleset's colour names), `WebBridge` (the browser driver's
window). `game/main.gd` switches screens and plays a pack's battles for its own screens
(`play_for`).

## Adding a ruleset pack

A pack is a directory `rulesets/<id>/` with a `pack.gd` whose script extends `TTPack`;
`TTPacks` finds it there. It implements the door (its header lists every method and shape):
setup options and `setup_match`, `submit` with questions, the computer's commands, saves and
replays, the public snapshot, the HUD's view, the deployment state, orders, previews,
targets, move ranges, the words and cue for each event, and its own screens
(`screen("builder")`, `screen("campaign")`). Its tests go in `rulesets/<id>/tests/` (the test
runner finds them), its tools in `rulesets/<id>/tools/`. A file named `PRIVATE` in its
directory keeps it out of every build. `rulesets/turf/` is the full example.

## Adding a look

`game/looks/` builds every figure and piece by key, in two looks: the open look (made in
code from the repository) and the owner's look (model files of his own, not in the repository).
A pack says how each model looks (`{"kind", "gear"}` in the view); see `docs/looks.md` for
where materials, shaders and lights live, how to register an override (`Looks.overrides`,
a scene or a builder), and how to take the pictures.

## Android

```bash
tools/android_build.sh      # export/android/skirmish-debug.apk (arm64 and x86_64, debug-signed)
```

It sets up what it needs under `~/.cache/skirmish-tracks/reach/android/` (or
`SKIRMISH_ANDROID`) without touching system packages or the shared Godot settings: the JDK
is the Godot Flatpak's OpenJDK 17 extension, the SDK `~/Android/Sdk`, a debug keystore made
on first use, and editor settings naming them in a private config dir. It exports from a
copy of the project (its own import with ETC2/ASTC textures, which `project.godot` asks
for), leaving out packs marked `PRIVATE`. Install it on your own device with
`adb install -r export/android/skirmish-debug.apk`.

## The web build

```bash
tools/web_build.sh          # export/web/ (git-ignored); --debug, --owner-look, --private-packs
tools/web_serve.sh          # http://localhost:8060/
```

The Web preset uses the Compatibility renderer and the no-threads template; the game uses
no native plugins, no threads, and files only under `res://` and `user://`. A default build
has Turf's data packs and tables (JSON, packed explicitly by the include filter) and the
open look; it leaves out `data/`, `assets/`, tests, tools and packs marked `PRIVATE`.

Opened as `index.html?probe=1`, the build plays a computer-against-computer battle by itself
and reports to the serving `tools/web_serve.sh`, which writes `export/web-probe.log`. Opened
as `index.html?driver=1`, it publishes what is on screen for a browser driver
(`game/ui/web_bridge.gd`); `tools/reach_web_check.sh` uses that to play it in Chromium and
Firefox with real mouse, keyboard and touch input.

## Checking it

```bash
tools/client_godot.sh --headless -s res://tools/run_tests.gd        # every test, ALL PASS
tools/client_godot.sh --headless -s res://tools/client_smoke.gd     # whole battles through the screens
tools/client_shots.sh <dir>                                         # pictures: both renderers, three sizes
```

- `tests/test_client_session.gd`: packs found by directory, battles through the session with
  the computer, a person's side by the door's commands, hot-seat questions, saves, three
  gangs, the order bar's orders and the chances it shows.
- `tests/test_client_net.gd`: online battles over real sockets, refusals, drops, two games,
  questions across the wire, the server's record replaying.
- `tests/test_client_looks.gd`, `tests/test_client_touch.gd`: the look and touch input.
- `tools/client_smoke.gd`: every pack on every table through the real main scene; a person's
  side, hot-seat, three and four gangs; the gang builder (random, save, load, use); a
  campaign through its screen with its battles on the table; two online games whose server
  records replay; screen picks against the table's surfaces.
- `tools/reach_touch_smoke.gd`: a battle by touch alone with layout checks (no panel over
  another, nothing off the screen, no tag over a panel, how much of the screen the panels
  cover); `tools/reach_shots.sh` runs it at phone and desktop sizes in both renderers.
- `tools/reach_net_play.sh`: a server and two windows play online; `tools/reach_web_check.sh`:
  the web build in Chromium and Firefox (mouse, keys, touch, save and reload, online).
- `tools/shot_client.gd`, `tools/looks_shots.gd`: the pictures; `tools/storey_shots.gd`
  (fighters on every storey of a building, the cut-away at each level, a move through
  floors) and `tools/table_shots.gd` (generated tables, the setup screen's generator);
  `tools/door_shots.sh <dir>` runs `tools/door_shots.gd` on both renderers at 1920x1080 and
  a phone's size by touch (each hand-made table with buildings at a door, shut and open; a
  move preview through a shut door, the order bar's Shut door, the door the move opened, after it).

## Known gaps

- No sound.
- The open look's terrain is code-built boxes under textures; figures are code-built.
