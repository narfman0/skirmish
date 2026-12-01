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
