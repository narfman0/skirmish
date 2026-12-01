# Table layouts

The engine's table format: a ruleset pack ships its tables in it, `TTTerrain` parses a layout
once into stacked surfaces, a graph of their cells and sight volumes, and `TTFlatSpace`
answers every question the rules ask from it (distances, sight, cover, moves over levels). The
client's `TableMap` and `TableView` draw the same data. A pack lists its tables through
`TTPack.layouts()` and hands one out with `TTPack.layout(name)`.

A layout is plain JSON, shipped by a ruleset pack (Turf's are `rulesets/turf/tables/*.json`)
and read once by `TTTerrain` (the engine) for the rules and the client alike:

```json
{"name": "A yard", "size": [36, 36], "pieces": [
  {"id": "box1", "kind": "container", "traits": ["elevated", "blocks_sight"], "height": 3,
   "shape": "rect", "at": [10, 17], "size": [6, 2.5], "rotation": 0},
  {"id": "acid1", "kind": "acid pool", "traits": ["dangerous"], "height": 0,
   "shape": "circle", "at": [24, 24], "radius": 2},
  {"id": "deck", "kind": "gantry", "look": "gantry", "traits": ["elevated"], "height": 3,
   "base": 2.75, "shape": "rect", "at": [19.5, 19.5], "size": [9, 2]},
  {"id": "tower", "kind": "tower", "look": "storey_tower", "traits": ["elevated", "blocks_sight"],
   "height": 6, "floors": [3], "shape": "rect", "at": [12, 21], "size": [6, 6]},
  {"id": "stairs", "kind": "stairs", "traits": [], "height": 3, "slope": [0, 3],
   "shape": "rect", "at": [18, 22.75], "size": [6, 2], "rotation": 180},
  {"id": "ladder", "kind": "ladder", "traits": ["ladder"], "height": 6,
   "shape": "rect", "at": [9.75, 23.25], "size": [1, 1]}]}
```

Inches, seen from above, origin at side 0's edge. `rect` is centred on `at`, `rotation`
in degrees. `kind` and `look` are for looks only (`look` picks the client's stand-in;
without it the kind decides). Traits the engine reads (what each means is the ruleset's business; these are the
geometric ones and the common ones): `cover` (standing in it is cover),
`blocks_sight` (stops lines of sight from its base to its height; also gives cover
"behind"), `difficult`, `dangerous`, `impassable` (no walking through or standing in it),
`elevated` (its top is a surface `height` inches up), `ladder` (joins the surfaces in its
footprint by climbing, from its `base` up to its `height` and no higher; the way down a
ladder is a climb too, never a jump). Keys for levels:

- `base`: the bottom of the piece (default 0). An `elevated` piece is solid from its base to
  its height, so one with a base of 1.5" or more is a deck on legs with open ground beneath.
- `floors`: storeys inside the piece, in inches; such a piece is hollow: its ground floor,
  each floor and (if `elevated`) its roof can be stood on, and its floors stop sight.
- `slope`: `[from, to]`, a ramp or stairs: the surface rises along the rect's own x axis
  from `from` at one end to `to` at the other; solid beneath.
- `climb`: whether the top may be climbed by its sides (default: yes for a solid block an
  inch or more tall, no for decks and storeys). A ruleset may allow no face climbs at all:
  `plan_move`'s option `"climb_faces": false` switches every one off, and then only stairs,
  ramps and ladders go up. Turf does (its rulebook, section 5), so on Turf's tables this key
  changes nothing and none of them uses it.
- `cover_only`: the piece's top has no way up by design (a container at a working dock, a
  stack of crates, a shed with no ladder): it is cover and a sight blocker, not a place to
  fight from. The engine ignores the key; the checks read it: a raised place on a piece not
  so marked must be reached from the ground, and one so marked must not be (a fighter may
  still land on it by a jump or a fall, and gets off it by a drop).

A surface needs 1.5" of free height over it to stand on; a rise or drop of 0.6" or less is
walked like level ground.

A building of several storeys: a hollow piece (`floors` every 3", `elevated` for a roof), a
`ladder` inside it as tall as its top and an inch and a half in from its walls (nearer, its
reach spills outside and it also climbs the outside wall), outside stairs (`slope`) against a
wall up to the first floor, bridges (`elevated` with a `base` a quarter inch under their
top) between buildings at a floor both have, their ends against the walls. Its walls are
drawn but walked through: a hollow piece stops sight from outside, not feet. Turf can make
whole tables of these (`docs/turf.md`, "Generated tables").

## Adding a table

Write `rulesets/<pack>/tables/<name>.json` (or wherever the pack keeps them) in this format.
Give every raised place meant to be fought over a way up (stairs, a ramp, a ladder) and
mark the rest `cover_only`. Give pieces a `look` for the open look, or let the kind pick one: `container`, `crates`,
`barricade`, `ruin_wall`, `ruin`, `building`, `storey_tower`, `tower`, `watch_post`, `gantry`,
`deck`, `bridge`, `stairs`, `rock_ramp`, `ladder`, `rock`, `ridge`, `mesa`, `hill`, `tents`,
`fence`, `woods`, `scrub`, `rubble`, `field`, `crater`, `hazard`, `wires`, `geyser`, `mud`,
`wreck`, `pipes`, `dome`, `hedge`; anything else draws a plain block. Keep the deployment
zones mostly open, mirror the table through its centre, and give every upper level a way up
(Turf's `tests/test_turf_match.gd` checks that every raised surface of its tables not
marked `cover_only` is reached from the ground by walking, stairs and ladders, and that no
objective lands out of reach; `tools/turf_reach.gd` prints what each table's pieces reach;
`tools/turf_tables.py` writes Turf's eight). `tests/test_client_looks.gd` checks that
every piece of every table is drawn inside its footprint.
