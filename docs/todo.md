# To do

In order. `docs/design.md` has the layers; `docs/turf.md` has what the rules code covers.

## Next up

- [x] **Owner's calls.** The name: **No Man's Turf**, for the game and its rules (Turf for
  short in code and docs; the engine and the repository keep the working name Skirmish).
  The MIT licence, public on GitHub.
- [ ] **Before the name goes on a release**: a proper trademark search. A first look found
  no game of this name on Steam, itch.io or Google Play; BoardGameGeek and the trademark
  registers were not checked. Many games are called "No Man's Land", one of them a
  miniatures skirmish game.
- [x] **The owner's own rules**: rulebook, base pack, engine support, the
  computer player, scenarios, campaign. Still open: the setting, doors (terrain that opens).
- [x] **The client plays Turf**: one door (`TTPack`) for the screens,
  the session, the online mirror and the server; Turf the default; setup, the gang builder,
  deployment, two-action activations with previews and the chain of chances, Calls,
  questions to the side not acting, states on the figures, playback and log for every
  event, three and four gangs, the campaign on screen, online, touch.
- [ ] **The APK on a device.** It builds (`tools/android_build.sh`) and has never run: the
  emulator crashes on this machine, and nothing may be installed on the owner's phone
  without his word.
- [ ] **The phone in the hand.** Touch is proved with synthetic input at phone sizes
  (`tools/reach_touch_smoke.gd`), not on a real phone's screen or browser.
- [ ] **Picking in a crowd by touch.** The touch-only battle at phone size does not finish:
  a fighter standing behind a neighbour from the camera's angle can't be tapped. Let a tap
  prefer the nearest fighter that may act, or offer the ones under the finger.
- [ ] **Reading the screen** (seen in the pictures): name tags pile up and hide the table
  when many fighters stand close; the target tooltip draws over the battle log; on a phone
  the order buttons run off the right of the order bar; figures are small at the default
  camera height.
- [ ] **The battle log's order**: an attack's results (trauma dice, Down, Out) are listed
  above the attack that caused them.
- [x] **Tall tables**: buildings of three to five storeys that fighters climb, fight through
  and fall from: ladders reach only their own height and are climbed down as well as up,
  falls past 6" and 12" do more damage (`docs/turf_rules.md`, section 5), two hand-made
  tables built round height (Highrise, The stacks), heights on name tags, silhouettes
  through walls, the level control one level at a time (Lower, Higher, `[` `]`).
- [x] **A random table generator** for one-off battles (`TurfTableGen`, `docs/turf.md`):
  four kinds of place, three heights, three crowds, three sizes, every table checked and
  the same from every seat, a code to share, a preview on the setup screen, online made by
  the server, kept whole in saves, replays and records.
- [ ] **Bruisers against Mob** sits at the top of the 35-65 band: 0.63 over 1,200 games on the
  six older tables, the same before and after the tall tables, so a balance run of 10 or 20
  games a table fails on it now and then (0.70 seen). A gang question, left to the owner.
- [ ] **Stairs inside buildings.** Floors have no openings, so a building's storeys are
  joined by a ladder inside; stairs reach only the first floor from outside.
- [x] **Storeys joined only by stairs and ladders** (owner's call). No more climbing a face:
  a container, block, shed or deck is climbed only where a ladder or stairs reach it, and
  everything else is a wall to the feet. Kept as they are: stepping down up to 2", jumping
  down 2" to 6" and leaping gaps of 1" to 4" with jump tests, and every fall (failed jumps,
  Shoves over an edge); falling stays important. Containers don't need ladders: give one
  only where the place makes it sensible (in the streets, a container lived in may have a
  ladder up; at a working dock or yard, none), so most become cover and sight blockers.
  Done: the engine keeps face climbs apart (`TTTerrain.climbs`) and `plan_move` takes
  `"climb_faces": false`, which every Turf move passes (other rulesets unchanged); a climb
  by a ladder is drawn and paid on the ladder. Rulebook section 5 rewritten (the way up is
  stairs, ramps and ladders; anything over 0.6" is a wall to the feet). Pieces with no way
  up by design are marked `cover_only` (docs/layouts.md): containers, crates and stalls on
  the hand-made tables, containers at work and crates in the generator; Docks' stairs no
  longer lie under a container and its piers have stairs and a ladder; The stacks' container
  stacks have ladders (lived in). The generator's reach check climbs no face and takes gaps
  both ways; a street shed has a ladder two times in five. The computer looks for raised
  spots along the ways the rules allow (`TTFlatSpace.reach`).
- [ ] **Objectives on the ground** (found on the way, decided here, for the owner to confirm):
  a Grab crate could land on a container or a stack of crates nobody can now climb, so the
  rulebook (section 12, Objectives) now sets every objective on the ground, nudged to the
  nearest spot a fighter can stand. The alternative was moving pieces off every crate spot
  on Docks, Market, Scrapyard and Towers.
- [ ] **The computer climbs less** on tables whose height was mostly containers and roofs
  climbed by their faces (Rooftops, Foundry, Scrapyard, Towers, Docks): a ladder is out of
  its way more often than a face was. It still values height and still climbs the tall
  tables as often as before; planning a climb over two activations would help.
- [ ] **A Lurker on a container** (a question for the owner): a Lurker sets up "anywhere"
  10" from enemies, so the computer puts a shooter on top of a container or a stack nobody
  can now climb, where no enemy can charge it (only a leap from a level place or a jump down
  from a higher one gets there). Whether set-up should keep to places with a way up is the
  owner's call; nothing is changed yet.
- [ ] **Walls and doors, after the merge:** outside stairs (the generator's `_building`,
  Highrise's and The stacks' tower stairs, Market's `house2_stairs`) end against a wall at
  the first floor, and bridges end against walls: once walls stop feet, each needs a door
  there, or those floors are reached only by the ladder inside.
- [x] **Walls and doors** (owner's call). The walls of a building stop feet (today a hollow
  piece stops sight from outside but is walked through), and its ways in are doors. A
  fighter opens or closes a door as part of a move, for 2" of it. A closed door stops feet
  and sight; an open one is a gap in the wall. Doors open or shut are part of the battle's
  state (snapshots, saves, replays, online), shown on the table, offered in the order bar
  and the move preview, used by the computer player, and placed by hand-made tables and the
  generator. Windows stay as they are (sight, not feet). Done: `docs/turf_rules.md`
  section 5, "Doors and walls"; the format in `docs/layouts.md`.
  Found on the way:
  - [ ] Ladders that stand nearer a wall than 1.5" (Highrise's shafts at 0.75", the corner
    ladders on Twin towers and Market streets) still reach outside the wall: walls stop them
    at every storey, but not at the roof, so every roof on those three tables is climbed
    from the street (Highrise's towers 15", its terraces 9") and the building entered from
    the top. A matter for the ladders on the tables.
  - [ ] Doors as objectives (a locked door to Work open) and locks are not built.
  - [ ] Nobody stands in a doorway, so "a doorway" as a piece of cover (section 6) is not a
    place to stand; no table marks doorway cover.
  - [ ] Records made before walls and doors replay on today's Foundry, Highrise, Market
    streets, The stacks and Twin towers and so go differently (saves and generated tables
    keep their own table and are unaffected).
  - [ ] The generator's flat ruins ("shell", no floors) are not hollow, so not walled: still
    walked through as a sight screen.
  - [ ] The computer never opens a door just to see or shoot through it, and does not look
    for doors to shut except on the move it has picked.
- [ ] **The default camera on a tall table** looks across from the player's edge and the
  towers hide much of the far half; the cut-away, the silhouettes and the level control
  are how it is read.
- [ ] **The generator's sight check covers the deployment zones (late fighters come on in
  theirs), not Lurkers**, who set up anywhere 10" from enemies.
- [ ] **`test_client_net`'s "against the computer online" test fails now and then** under a
  loaded machine (seen on the untouched tree too) and passes when run again.

## Later

- [ ] **A setting for Turf**: the owner's world, factions and names, as a data pack over the
  base pack (`docs/turf.md`, "Adding a setting pack"); the client shows whatever names it
  gives.
- [ ] **A story campaign**: one story told several times, as a short campaign for each
  faction that shows the same events from that faction's side. A handful of linked battles
  each, with scripted set-ups and tables, briefings and aftermaths, fighters who carry over,
  and outcomes that change what the next battle looks like. Needs the setting first.
- [ ] **Doors** as objectives and terrain that opens (the engine has none).
- [ ] **Three-gang campaign battles** (the campaign pairs gangs two at a time).
- [ ] **The computer player** plans one action at a time; it does not plan an activation as
  a whole, and it never withdraws.
- [ ] **Packet size online**: every packet carries the whole public snapshot of the fighters;
  a delta would suit a phone's connection.
- [ ] **Hidden information**: none in Turf; a ruleset that hides anything needs per-side
  snapshots and packets.
- [ ] **Polish**: sound; sculpted figures and terrain models (`Looks.overrides`); the owner's
  fetched figures have no gun clips.
- [ ] Rarity in one-off battles (random gangs ignore it; it limits the campaign market).
