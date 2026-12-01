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
  computer player, scenarios, campaign. Still open: the setting.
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
  Objectives are set on the ground (section 12, owner confirmed). Lurkers set up only where
  a fighter could walk to from the ground (section 12, owner's call; `TTSpace.from_ground`).
- [x] **Walls and doors** (owner's call). The walls of a building stop feet (today a hollow
  piece stops sight from outside but is walked through), and its ways in are doors. A
  fighter opens or closes a door as part of a move, for 2" of it. A closed door stops feet
  and sight; an open one is a gap in the wall. Doors open or shut are part of the battle's
  state (snapshots, saves, replays, online), shown on the table, offered in the order bar
  and the move preview, used by the computer player, and placed by hand-made tables and the
  generator. Windows stay as they are (sight, not feet). Done: `docs/turf_rules.md`
  section 5, "Doors and walls"; the format in `docs/layouts.md`. Merged with the storeys:
  every outside stair top and bridge end that meets a storey has a door; inside ladders that
  stood against a wall and so reached the roof from the street (Highrise, Twin towers,
  Market streets, The stacks) stand 1.5" in, and no ladder on any table, hand-made or
  generated, reaches through a wall (`TurfTableGen.ladders_through_walls`).
- [ ] **Left from the storeys and the doors:**
  - [ ] The computer player plans a way up over two activations (walk to a ladder or
    stairs, then climb); today it climbs about half as often as before the
    stairs-and-ladders change (0.7 climbs a battle against 1.4 on the hand-made tables).
  - [ ] The computer never opens a door just to see or shoot through it, and does not look
    for doors to shut except on the move it has picked.
  - [ ] Doors as objectives (a locked door to Work open) and locks are not built.
  - [ ] Nobody stands in a doorway, so "a doorway" as a piece of cover (section 6) is not a
    place to stand; no table marks doorway cover.
  - [ ] The generator's flat ruins ("shell", no floors) are not hollow, so not walled: still
    walked through as a sight screen.
  - [ ] Records made before these changes replay differently on every hand-made table (no
    face is climbed; Docks and The stacks have new stairs and ladders; Foundry, Highrise,
    Market streets, The stacks and Twin towers have doors and moved ladders). Saves and
    generated tables keep their own table and are unaffected.
- [ ] **The default camera on a tall table** looks across from the player's edge and the
  towers hide much of the far half; the cut-away, the silhouettes and the level control
  are how it is read.
- [ ] **The generator's sight check covers the deployment zones (late fighters come on in
  theirs), not Lurkers**, who set up anywhere 10" from enemies that a fighter could walk to.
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
