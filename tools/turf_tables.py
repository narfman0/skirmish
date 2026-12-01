#!/usr/bin/env python3
"""Writes the Turf table layouts (rulesets/turf/tables/*.json) from the half-tables below,
each mirrored through the table's centre so both seats see the same table.
   tools/turf_tables.py          write them
   tools/turf_tables.py --show   also print a map of each (# solid, = deck, H ladder, / stairs,
                                 c cover, ! hazard, . open)
The layout format is TTTerrain's (docs/turf.md)."""
import json, math, os, sys

W = H = 36.0
OUT = os.path.join(os.path.dirname(__file__), "..", "rulesets", "turf", "tables")

def rect(id, kind, look, traits, h, x, y, w, d, **extra):
    p = {"id": id, "kind": kind, "look": look, "traits": traits, "height": h, "shape": "rect", "at": [x, y], "size": [w, d]}
    p.update(extra)
    return p

def circle(id, kind, look, traits, h, x, y, r):
    return {"id": id, "kind": kind, "look": look, "traits": traits, "height": h, "shape": "circle", "at": [x, y], "radius": r}

SOLID = ["elevated", "blocks_sight"]
# Containers and crates have no way up (nothing is climbed by its sides, rulebook section 5):
# they are cover and sight blockers, marked "cover_only" so the checks know it is meant. One
# that is lived in may be given a ladder instead (cover=False).
def container(id, x, y, rot=0, h=2.5, cover=True):
    p = rect(id, "container", "container", SOLID, h, x, y, 5, 2.5, rotation=rot)
    if cover: p["cover_only"] = True
    return p
def crates(id, x, y, h=1.2, w=2, d=2): return rect(id, "crates", "crates", SOLID, h, x, y, w, d, cover_only=True)
def wall(id, x, y, w, d, h=0.8): return rect(id, "barricade", "barricade", ["impassable", "blocks_sight"], h, x, y, w, d)
def high_wall(id, x, y, w, d, h=3.5): return rect(id, "ruin wall", "ruin_wall", ["impassable", "blocks_sight"], h, x, y, w, d)
def rubble(id, x, y, r=1.5): return circle(id, "rubble", "rubble", ["cover"], 0.5, x, y, r)
def hazard(id, x, y, r=1.2): return circle(id, "hazard", "hazard", ["hazard"], 0.1, x, y, r)
def deck(id, x, y, w, d, h=3.0, look="gantry"): return rect(id, look, look, ["elevated"], h, x, y, w, d, base=h - 0.25)
def ladder(id, x, y, h, w=1.0, d=0.5, **extra): return rect(id, "ladder", "ladder", ["ladder"], h, x, y, w, d, **extra)
def stairs(id, x, y, w, d, h, rot): return rect(id, "stairs", "stairs", [], h, x, y, w, d, slope=[0, h], rotation=rot)
def tower(id, x, y, w, d, floors, h, look="storey_tower"): return rect(id, "tower", look, SOLID, h, x, y, w, d, floors=floors)
def block(id, x, y, w, d, h, look="building"): return rect(id, "block", look, SOLID, h, x, y, w, d)
def pipes(id, x, y, w, d, h=1.0): return rect(id, "pipes", "pipes", ["impassable", "blocks_sight"], h, x, y, w, d)
def door(id, wall, x, y, rot, z=0.0, top=2.75, w=2.0):
    """A door in a building's wall: at (x, y) on its outline, on the storey at z (top: the
    doorway's top); rot 0 in a wall along x, 90 along y. Shut at the start."""
    return rect(id, "door", "door", ["door"], top, x, y, w, 0.25, rotation=rot, wall=wall, base=z)

def mirror(p):
    q = json.loads(json.dumps(p))
    q["id"] = p["id"] + "_b"
    if "wall" in p:
        q["wall"] = p["wall"] + "_b"
    q["at"] = [W - p["at"][0], H - p["at"][1]]
    if q["shape"] == "rect":
        q["rotation"] = (p.get("rotation", 0) + 180) % 360
    return q

def rot90(p, k):
    """The piece turned k quarter turns about the table's centre (x, y) -> (W - y, x)."""
    q = json.loads(json.dumps(p))
    if k == 0:
        return q
    q["id"] = "%s_r%d" % (p["id"], k)
    if "wall" in p:
        q["wall"] = "%s_r%d" % (p["wall"], k)
    x, y = p["at"]
    for _ in range(k):
        x, y = W - y, x
    q["at"] = [x, y]
    if q["shape"] == "rect":
        q["rotation"] = (p.get("rotation", 0) + 90 * k) % 360
    return q

def table4(name, title, quarter, centre=()):
    """A table the same from every corner: the quarter turned four times about the centre,
    so two, three or four gangs all see the same table."""
    pieces = [rot90(p, k) for k in range(4) for p in quarter] + list(centre)
    return {"id": name, "name": title, "size": [W, H], "pieces": pieces}

def storeys(id, x, y, w, d, n, look="storey_tower", storey=3.0, roof=True):
    """A building of n storeys, storey inches each: hollow, a floor at every storey, a roof
    on top (or none for a ruin); inside it is cover (walls with windows)."""
    floors = [storey * i for i in range(1, n)]
    traits = (["elevated"] if roof else []) + ["blocks_sight", "cover"]
    return rect(id, "building", look, traits, storey * n, x, y, w, d, floors=floors)

def table(name, title, half, centre=()):
    pieces = list(half) + [mirror(p) for p in half] + list(centre)
    return {"id": name, "name": title, "size": [W, H], "pieces": pieces}

TABLES = [
  table("scrapyard", "Scrapyard", [
      container("box1", 8, 12), container("box2", 26, 13, 90),
      crates("crates1", 4, 19), crates("crates2", 14, 23, 1.2, 2, 1.5),
      wall("wall1", 18, 9.5, 5, 0.5), wall("wall2", 31, 20, 0.5, 4),
      rubble("rubble1", 13, 16.5), hazard("pool1", 8, 25.5),
      ladder("deck_ladder", 18, 13.25, 3),
  ], [deck("deck", 18, 18, 2, 9)]),
  table("towers", "Twin towers", [
      tower("tower", 9, 12, 5, 5, [3], 6), ladder("tower_ladder", 7, 10, 6, 1, 1),
      door("tower_door", "tower", 9, 14.5, 0), door("tower_deck_door", "tower", 11.5, 12, 90, 3.0, 5.75, 1.5),
      deck("gantry", 15, 12, 7, 1.5), ladder("gantry_ladder", 15, 10.9, 3, 1, 0.7),
      container("box", 27, 9), crates("crates", 22, 16, 1.2), wall("wall", 4, 22, 4, 0.5),
      rubble("rubble", 12, 20, 1.4), wall("wall2", 29, 15, 0.5, 4),
  ], [rect("bridge", "bridge", "bridge", ["elevated"], 3, 18, 18, 1.5, 11.5, base=2.75)]),
  table("market", "Market streets", [
      tower("house1", 7, 13, 6, 5, [2.5], 5, "building"), ladder("house1_ladder", 4.5, 11, 5, 1, 1),
      door("house1_door", "house1", 8, 15.5, 0, 0.0, 2.25),
      tower("house2", 25, 11, 6, 4, [2.5], 5, "building"), stairs("house2_stairs", 25, 14, 6, 1.5, 2.5, 180), ladder("house2_ladder", 22.6, 9.6, 5, 1, 1),
      door("house2_door", "house2", 28, 11, 90, 0.0, 2.25), door("house2_stairs_door", "house2", 23.25, 13, 0, 2.5, 4.75),
      high_wall("ruin1", 15, 15, 4, 0.6), high_wall("ruin2", 13, 17.5, 0.6, 4),
      crates("stall1", 19, 12, 1.1, 3, 1.2), crates("stall2", 31, 18, 1.1, 1.2, 3),
      rubble("rubble1", 9, 21), wall("wall1", 18, 8, 6, 0.5),
  ]),
  table("docks", "Docks", [
      deck("pier", 9, 15, 10, 3, 2.0, "deck"), stairs("pier_stairs", 6, 11.5, 4, 2, 2.0, 90),
      ladder("pier_ladder", 12.5, 16.75, 2.0),
      container("box1", 20, 10, 0, 3.0), container("box2", 28, 16, 90, 3.0),
      crates("crates1", 15, 20, 1.2), crates("crates2", 4, 23, 1.2, 1.5, 3),
      hazard("water", 18, 15, 1.5), wall("wall", 30, 9, 5, 0.5), rubble("nets", 23, 21, 1.3),
  ]),
  table("rooftops", "Rooftops", [
      block("roof1", 7, 12, 6, 6, 4), ladder("roof1_ladder", 7, 8.7, 4, 1, 0.6),
      block("roof2", 15, 14, 5, 4, 4), block("roof3", 27, 10, 6, 5, 3), ladder("roof3_ladder", 27, 13.3, 3, 1, 0.6),
      crates("crates", 21, 19, 1.2), wall("wall", 5, 22, 5, 0.5), rubble("rubble", 13, 21),
      rect("plank", "bridge", "bridge", ["elevated"], 4, 11, 13, 2.2, 1, base=3.75),
  ]),
  table("foundry", "Foundry", [
      pipes("pipes1", 12, 11, 8, 1), pipes("pipes2", 6, 19, 1, 6),
      deck("catwalk", 22, 14, 10, 1.5, 3.0), stairs("catwalk_stairs", 14.5, 14, 5, 1.5, 3.0, 0),
      hazard("pit1", 16, 21, 1.4), hazard("pit2", 28, 8, 1.2),
      container("furnace", 7, 12, 0, 3.0), crates("crates", 30, 20, 1.2), rubble("slag", 21, 9, 1.4),
  ], [tower("hall", 18, 18, 4, 4, [3], 6), door("hall_door", "hall", 18, 20, 0), door("hall_door_b", "hall", 18, 16, 180),
      ladder("hall_ladder", 18, 18, 6, 1, 1)]),
  # Four towers of five storeys round a small square, a terrace of three storeys against
  # each, bridges across the alleys at the third and fourth floors.
  table4("highrise", "Highrise", [
      storeys("tower", 13, 13, 6, 6, 5), ladder("tower_shaft", 10.75, 10.75, 15, 1, 1),
      door("tower_door", "tower", 13, 16, 0), door("tower_stairs_door", "tower", 14.5, 10, 0, 3.0, 5.75),
      door("tower_door9", "tower", 16, 12.5, 90, 9.0, 11.75, 1.5), door("tower_door9s", "tower", 12.5, 16, 0, 9.0, 11.75, 1.5),
      door("tower_door12", "tower", 16, 15, 90, 12.0, 14.75, 1.5), door("tower_door12s", "tower", 15, 16, 0, 12.0, 14.75, 1.5),
      door("tower_terrace_door", "tower", 10, 14, 90, 9.0, 11.75),
      storeys("terrace", 8, 14, 4, 4, 3, "building"), ladder("terrace_shaft", 6.75, 15.25, 9, 1, 1),
      door("terrace_door", "terrace", 8, 16, 0),
      stairs("tower_stairs", 13.5, 9.25, 4, 1.5, 3.0, 0),
      rect("bridge9", "bridge", "bridge", ["elevated"], 9, 18, 12.5, 4, 1.5, base=8.75),
      rect("bridge12", "bridge", "bridge", ["elevated"], 12, 18, 15.0, 4, 1.2, base=11.75),
      crates("crates", 16.5, 7.5, 1.2, 2, 1.5), wall("wall", 12, 3.5, 4, 0.5), rubble("rubble", 4, 8, 1.3),
      rubble("square", 17, 17, 1.0),
  ]),
  # Scaffold towers of four storeys joined by gantries at 6", container stacks lived in, with
# ladders up them.
  table4("stacks", "The stacks", [
      storeys("scaffold", 12, 12, 4, 4, 4), ladder("scaffold_shaft", 10.75, 10.75, 12, 1, 1),
      door("scaffold_door", "scaffold", 10, 12, 90), door("scaffold_stairs_door", "scaffold", 13, 14, 0, 3.0, 5.75),
      door("scaffold_door6", "scaffold", 14, 12, 90, 6.0, 8.75, 1.5), door("scaffold_door6s", "scaffold", 12, 14, 0, 6.0, 8.75, 1.5),
      rect("gantry", "gantry", "gantry", ["elevated"], 6, 18, 12, 8, 1.5, base=5.75),
      ladder("gantry_ladder", 18, 13.1, 6, 1, 0.5),
      stairs("scaffold_stairs", 12, 14.75, 4, 1.5, 3.0, 0),
      container("box", 14, 7.75, 0, 2.5, cover=False), ladder("box_ladder", 11.25, 7.75, 2.5, 0.5, 1.0),
      rect("box_top", "container", "container", SOLID, 5.0, 15.25, 7.75, 2.5, 2.5, base=2.5),
      ladder("box_top_ladder", 13.75, 7.75, 5.0, 0.5, 1.0, base=2.5),
      crates("crates", 7.5, 15, 1.2, 1.5, 2), wall("wall", 3.5, 13, 0.5, 4), rubble("rubble", 16, 16.5, 1.2),
      hazard("oil", 8, 20.5, 1.0),
  ]),
]

def show(t):
    import itertools
    rows = []
    for yy in range(0, 36):
        row = ""
        for xx in range(0, 36):
            x, y = xx + 0.5, yy + 0.5
            ch = "."
            for p in t["pieces"]:
                if inside(p, x, y):
                    tr = p["traits"]
                    c = "#" if "blocks_sight" in tr or "impassable" in tr else ("=" if "elevated" in tr else ("H" if "ladder" in tr else ("/" if "slope" in p else ("!" if "hazard" in tr else "c"))))
                    if c in "H/" or ch == ".":
                        ch = c
            row += ch
        rows.append(row)
    print(t["name"]); print("\n".join(rows)); print()

def inside(p, x, y):
    if p["shape"] == "circle":
        return math.hypot(x - p["at"][0], y - p["at"][1]) <= p["radius"]
    cx, cy = p["at"]; w, d = p["size"]; a = math.radians(p.get("rotation", 0))
    dx, dy = x - cx, y - cy
    lx = dx * math.cos(-a) - dy * math.sin(-a); ly = dx * math.sin(-a) + dy * math.cos(-a)
    return abs(lx) <= w / 2 and abs(ly) <= d / 2

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for t in TABLES:
        with open(os.path.join(OUT, t["id"] + ".json"), "w") as f:
            json.dump(t, f, indent=1)
            f.write("\n")
        if "--show" in sys.argv:
            show(t)
