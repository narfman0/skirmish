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
- [ ] **Storeys joined only by stairs and ladders** (owner's call). No more climbing a face:
  a container, block, shed or deck is climbed only where a ladder or stairs reach it, and
  everything else is a wall to the feet. Kept as they are: stepping down up to 2", jumping
  down 2" to 6" and leaping gaps of 1" to 4" with jump tests, and every fall (failed jumps,
  Shoves over an edge); falling stays important. Containers don't need ladders: give one
  only where the place makes it sensible (in the streets, a container lived in may have a
  ladder up; at a working dock or yard, none), so most become cover and sight blockers.
  Measured on the tree as it stands (faces made unclimbable, nothing else changed): raised
  places no longer reached from the ground: Docks 100%, Scrapyard 81%, Foundry 29%, Towers
  20%, Stacks 10%, Market, Rooftops and Highrise 5% or less (crates and stalls); generated
  ruins 0%, low yards and works 35% to 100%, streets mostly under 30%. The work: the engine
  keeps the face climbs apart (as it does drops and gaps) and `plan_move` takes an option
  to switch them off, which Turf does (other rulesets unchanged); the tables and the
  generator are reworked to match, with ladders only where the place calls for them and
  places nobody can reach either given a way up or not made standable; section 5 of the
  rulebook, the climbing tests and the generator's text for flat tables ("nothing to climb
  but crates") follow; balance rerun against `main` on the same seeds.
  Found on the way, to fix whatever happens: on Docks both stair flights are buried under
  the mirrored containers (`box2_b` on `pier_stairs`, `box2` on `pier_stairs_b`); and the
  generator's reach check (`TurfTableGen._adjacency`) takes a gap one way only (the engine
  records each gap once, but it joins both ways), so it undercounts reach across gaps.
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
