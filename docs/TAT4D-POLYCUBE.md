# t@4D: worlds made of giant cubes

Status: a design, a working core with checks, a demo behind `?tat4d=poly`, and worlds you can walk and ride in behind
`?tat4d=walk` (section 13, branch `tat4d-worlds`). Nothing here is in the game or released. The proof (what was run,
what was seen) is in `REPORT-TAT4D-04.md` for sections 1 to 12, and at the end of section 13 for the rest.

Three things were decided by the owner after sections 1 to 12 were written, and section 13 goes by them: a cube is
**32 m**; a piece is only ever **turned about the vertical axis**, never tumbled; the player **both walks and rides**
the rails, and gets on at **stations**. Sections 1 to 12 describe the 16 m demo as it was built and are left as they are.

The authority is the owner's runbook, *t@4D Master Engineering Runbook*, revision 0.1 (2026-12-27). Section titles
from it are quoted in this document as **"..."**. Where this document and the runbook disagree, the runbook is right
and this document says so.

## 1. The idea, and how it was read

The owner's words (2026-12-29):

> its like giant map boxes that are voxels, the rails are the paths and the exits and starts to each voxel sube are
> addressable parts of the voxel cube, the thing about the voxels is a "whole world" can be a tetris block type shape
> long, t shaped, l corner etc, the reason for this is so they can fit together but create different maps to enter and
> leave with world portals and cameras between each one and stream the voxels in from another source

This is **a reading** of those words, not something the owner has confirmed:

1. The unit is a **giant cube**: a box of world you can walk about in, not a small block.
2. A **world** is several giant cubes joined face to face in a shape like a Tetris piece.
3. Each cube has **addressable parts**: its faces, and on them the **starts** and **exits** (ports).
4. **Rails** are the paths: inside a cube from port to port, and on through a shared face into the next cube.
5. Worlds **fit together** like puzzle pieces. The same pieces placed differently give a different map.
6. Between worlds there are **world portals**, each with a **camera**: you see the next world before you are in it.
7. Cubes are **streamed in** from somewhere else, when they are needed.

### Where the reading and the runbook differ

| # | The reading | The runbook | What this design does |
|---|---|---|---|
| 1 | "World" is one Tetris-shaped piece. | **"0.2 Meaning of "4D""**: `world_id` is the whole graph; a piece is a *habitat* (a definition, placed as an instance). | The runbook's meaning is kept in the data (`world_id`, `definition_id`). The owner's newer word is used for the piece in addresses and in talk: `world` there is the runbook's habitat instance. The runbook's world is called the *universe* when both are needed. Open question 1. |
| 2 | "Voxel" cubes. | **"3.2 Lattice and Tetris volumes"**: a polycube is "not a voxel terrain mandate". Pitch starts at 16 m. | A cube is a lattice cell, 16 m by default. Nothing is built from small blocks. |
| 3 | Every face of a cube can have starts and exits. | 3.2: "Socket can exist only on an exposed face; interior face seams belong to the same habitat." | Ports only on outer faces. A face between two cubes of one world has **seams**: addressable, on rails, not ports. |
| 4 | The rails are the paths. | **"3.4 Rails"**: "not mandatory movement on tracks"; "never equate a player's location with a scalar rail position". | Rails are a graph that pets, cameras, routing and fetching-ahead use. A player is never locked to one. |
| 5 | Fitting decides what connects. | **"3.5 Graph and edges"**: the graph is the authority; "Enforce source/target aperture and traversal compatibility, not opposing world faces"; an atlas is optional. | Fitting is a way of *making* graph edges. The result is an ordinary list of one-way edges. A join that space could not hold can still be written by hand (a link). |
| 6 | Pieces may be turned and mirrored. | **"3.3 Socket frame and geometry"**: "proper rotations, not reflected coordinate systems in v1". | 24 turns, no mirror. The mirror image of a piece is a different piece (S and Z). |
| 7 | A portal between every pair of worlds, each with a camera. | **"5.5 Recursion and visibility"**: one hop, "one active near live portal on low tier"; **"5.1 Rendering tiers"**: cached cubemaps for the rest. | One live view at a time, at the port ahead. Other ports show a plain surface. Cubemaps are not built. |
| 8 | Cubes are streamed, a file per cube. | **"7.3 Immutable content and versioning"**: the publishable unit is the habitat; blobs are named by hash; the head is signed. | A manifest per world and two files per cube, each checked against the size and SHA-256 in its parent. Files are named by path, not by hash, and the head is not signed. Open question 5. |
| 9 | Keep the current cube and the first cube beyond each portal. | **"6.2 Interest sets"**: one active habitat, at most two prepared neighbours. | The rule is counted in cubes, not habitats: 2 in full, 2 as previews. This is finer than the runbook, because the owner asked for cubes to be streamed. |
| 10 | The camera hands over as you pass. | **"4.2 Final crossing and motion"**: an eleven-step transaction for a physics body. | Built for something on a rail (one map applied once, never into a cube that is not there). The physics-body transaction is the two-room fixture's, unchanged. |

### Where the owner's words go further than the runbook

- **Fitting as the way maps are made.** The runbook lets habitats "snap by address" (Phase C) but has no rule for it.
  Section 6 here is that rule.
- **Addresses for parts of a cube.** The runbook gives a debug URI (3.1). Section 4 gives a compact form with a
  grammar, names for seams and junctions, and the rule for turned worlds.
- **Starts and exits.** The runbook has one-way *edges*. Here a *port* says which way it may be used; the edges follow.
- **Rails as a graph inside each cube**, with seams, so one route runs through cubes and worlds.
- **Streaming by the cube**, not by the habitat.

## 2. The cube

- A cube is one cell of a lattice. Its side is the **pitch**: 16 m by default (**"3.2 Lattice and Tetris volumes"**:
  "Start with a cubic pitch of 16 Godot units"), any value from 4 to 1024 m, the same for every world in a map.
- A cube is named by three whole numbers `x,y,z` in **its world's own lattice**. It fills from `(x, y, z) * pitch` to
  `(x+1, y+1, z+1) * pitch` in the world's own space. +Y is up.
- Its six faces are `px nx py ny pz nz` (plus or minus each axis).
- A face is ruled into **lanes**: an odd number each way (3 by default, so 9 places, 5.33 m apart at 16 m). A lane is
  `u,v`: whole steps right and up from the middle of the face. `0,0` is the middle; the runbook's "lane 0".
- Right and up on a face are the runbook's (**"3.3 Socket frame and geometry"**): out is +Z of the frame, up is world
  +Y on a wall and +Z on a floor or ceiling, right = up x out. `T4DFrame.of_face` is this and is unchanged.

```
            a cube, 16 m                       its px face, seen from outside, 3 lanes each way
              +--------+
             /   py   /|                       +--------+--------+--------+
            /        / |                       | -1,1   |  0,1   |  1,1   |
           +--------+  |   y                   +--------+--------+--------+
           |        |px|   |                   | -1,0   |  0,0   |  1,0   |    v up (+Y)
           |   pz   |  +   +-- x               +--------+--------+--------+    |
           |        | /   /                    | -1,-1  |  0,-1  |  1,-1  |    +-- u right
           +--------+    z                     +--------+--------+--------+
        (nx behind left, ny below, nz at the back)      a low door is lane 0,-1
```

## 3. The world: a polycube

A world is declared as a list of cubes and what is on them (the runbook's habitat manifest, 3.2, with two additions:
`flow` on a socket and the `rail` block):

```json
{"schema_version": 1, "definition_id": "piece_l", "revision": "r1", "lattice_pitch_m": 16, "lanes": 3,
 "occupied_cells": [[0,0,0],[0,0,1],[0,0,2],[1,0,2]],
 "sockets": [{"id": "n", "cell": [0,0,0], "face": "nz", "lane": [0,-1], "aperture": [4,4], "class": "walk", "flow": "both"}],
 "rail": {"nodes": [{"id": "c0", "cell": [0,0,0], "at": [8, 2.75, 8]},
                    {"id": "s01", "cell": [0,0,0], "face": "pz", "lane": [0,-1]}],
          "edges": [{"id": "r_c0_n", "a": "c0", "b": "n", "tags": ["walk"]}]},
 "cells": [{"cell": [0,0,0], "full": {"path": "defs/piece_l/cells/0_0_0.json", "sha256": "4fa9...", "bytes": 650},
            "preview": {"path": "defs/piece_l/cells/0_0_0.preview.json", "sha256": "2561...", "bytes": 196}}]}
```

Rules (`T4DPolyDef`; G01 and G02 of the runbook's **"15.1 Automated pure and headless checks"** are among them):

- At least one cube, at most 64, none listed twice, all joined face to face.
- Any shape that obeys that is allowed: the five tetrominoes, pieces on several levels, bigger ones.
- A world is authored once, in its own frame, and may be **placed** in a map turned any of the 24 ways a cube can be
  turned. It may not be mirrored (runbook 3.3). A turn is written as where +x and +y go: `pxpy` is no turn, `nzpy` a
  quarter turn about up.
- Turning a world so that its up is no longer up is allowed by the arithmetic and checked, but nothing yet says what
  that does to gravity (**"4.3 Gravity and skyfall"** leaves it to the edge). The fixtures only turn about up.

The fixture pieces (seen from above; each letter is one 16 m cube):

```
 piece_i   IIII        piece_l   L         piece_t   TTT       piece_s    SS       piece_o   OO
                                 L                    T                  SS                  OO
                                 LL

 piece_k   KK          (two levels: a fourth cube sits on top of the lower-right K. It has a shaft in its
            K           ceiling that is a START only; piece_o has one in a floor that is an EXIT only.)
```

## 4. Addresses

Every part of a world has a name. The compact form:

```
address  = [ universe "/" ] world [ ":" cube [ ":" face ":" port ] ]
cube     = int "," int "," int
face     = "px" | "nx" | "py" | "ny" | "pz" | "nz" | "in"
port     = int "," int          a lane, on a face ("0" is read as "0,0")
         | name                 a junction, when face is "in"
universe, world, name = one to 64 of  a-z 0-9 _ -
```

| Address | Names |
|---|---|
| `l1` | the world `l1` |
| `l1:0,0,2` | one cube of it |
| `l1:1,0,2:px:0,-1` | the spot low in the middle of that cube's +x face: here, port `e` |
| `l1:0,0,0:pz:0,-1` | a seam: the same spot is also `l1:0,0,1:nz:0,-1` (the +side name is the one written) |
| `l1:0,0,1:in:c1` | the junction `c1` inside a cube |
| `polydemo/l1:1,0,2:px:0,-1` | the same port, with its universe |

The long form is the runbook's (**"3.1 Logical address versus placement"**), for debug tools:
`tat4d://polydemo/instance/l1/cell/1,0,2/face/px/lane/0,-1`. As the runbook says, an address is for reading and
routing; nothing parses one in a hot path. A place inside a cube that is not on a rail is still the Phase A address
(`T4DAddress`: world, habitat, pose), unchanged.

### An address when its world is turned

**An address never changes when its world is turned or moved.** It is in the world's own frame, and the runbook is
firm on this (3.1: "placement: ephemeral"; 3.2: "Graph labels and placement are distinct"). A map says where a world
stands with a placement, `{"rot": "nzpy", "at": [4,0,0]}`, and that is the only thing that changes.

When the fit needs to know where a port has landed on the map, it works it out and throws the answer away:

```
placed(address, rot, at)     ->  the cube, face and lane on the map's lattice
unplaced(spot, rot, at)      ->  the address in that world
```

`l1:1,0,0:px:0,-1` placed with `nzpy` at `4,0,0` is at the map's `4,0,-2 : nz : 0,-1`. The lane is carried by the
same turn as the cube (whole-number arithmetic, exact), so a port that is low and left stays low and left of itself.
The check turns 192 addresses all 24 ways and brings every one back unchanged, and checks that 1152 turned ports land
exactly where turning the world's geometry puts them.

## 5. Ports and rails

### Ports

A port is an opening in an **outer** face of a cube. It has:

- an address (cube, face, lane), and a short id unique in its world (`e`, `up`);
- an **aperture**, width and height in metres, which must fit inside the face;
- a **class** (`walk`, `shaft`, or the host's own): both ends of a join must be the same class;
- a **flow**: `in` (a **start**: things may arrive here), `out` (an **exit**: things may leave here), or `both`.

A port's direction is its face's outward normal. Leaving is along it, arriving is against it.
This is the runbook's socket (3.3) with `flow` added. The rest of the runbook's socket contract (approach depth,
clearance, capacity, barrier and preview policy, collar) is not built.

### Rails

Inside a world the rails are a graph (`T4DPolyDef`):

- **Nodes** are of three kinds: a **port** (on an outer face), a **seam** (on a face between two cubes of the world,
  at a lane), and a **junction** (inside a cube, at a place in metres from the cube's corner).
- **Edges** are rails. A rail joins two nodes **of the same cube** and never leaves it. It may be one way (`a` to `b`
  only) and carries tags for the game (`walk`, `fall`).
- A rail's **curve** is a cubic Bezier that leaves a face square on and leaves a junction straight toward its other
  end. Nothing is authored but the two ends. It is paced by metres (a table of 64 samples).
- **Crossing a shared face**: the rail in one cube ends at a seam, the rail in the next begins at the same seam,
  both square to the face, so the path does not bend there. A seam is one node with two addresses.
- **Crossing between worlds**: a rail ends at a port. If the map has an edge out of that port, the route goes on from
  the port it leads to in the next world, and a pose is carried across by the edge's map (section 6).

```
   piece_t, from above. Each cube has a junction (o), seams (|, -) where cubes touch, doors (D) in outer walls.

        nz                                 rails:  w === c0 === s01 === c1 === s12 === c2 === e
     +--D--+                                                            ||  \\
  nx D  o--|--o--|--o  D px      t1:0,0,0:nx:0,-1  = port w             n   s13
     +-----+--+--+-----+         t1:0,0,0:px:0,-1  = seam s01                 \\
           |  o  |               t1:1,0,0:in:c1    = junction c1               c3 === s
           +--D--+               t1:1,0,1:pz:0,-1  = port s
              pz
```

### What something following a rail needs

`T4DRailRider` is a pet with somewhere to go, a camera on a ride, or a far-off creature that is only a place on a
rail until someone can see it (**"9.4 Entity pathfinding"**: "Distant NPCs can store a graph route/progress state").
It keeps:

- the **route**: a list of steps, each a rail and a direction, or a crossing;
- **which step** it is on and **how many metres** along.

From that it gives its world, cube, place and heading in the world's own space. Before it enters another cube it asks
a **gate**; if the cube is not there in full it waits on the seam or port, in the cube it is in. At a crossing it
hands back the edge's map, and the host carries its camera or body across with it. Routes are found by Dijkstra over
rail lengths and edges (3.5: "use BFS ... or Dijkstra", no straight-line guesses).

## 6. Fitting worlds together

A **map** places worlds on one shared lattice:

```json
{"schema_version": 1, "map_id": "chain", "graph_revision": "polydemo-000001",
 "placements": [{"world": "i1", "definition": "piece_i", "rot": "pxpy", "at": [0,0,0]},
                {"world": "t1", "definition": "piece_t", "rot": "pxpy", "at": [4,0,0]}],
 "links": [], "entry_points": [{"world": "i1", "port": "w"}], "edges": ["i1/e>t1/w", "t1/w>i1/e"]}
```

The rule (`T4DFit`):

1. All worlds must be of the same pitch and lanes. No two may fill the same cube of the map.
2. Two outer faces **mate** when they are the two sides of one face of the map's lattice.
3. On mated faces, two ports **connect** when they are at the same spot (the same lane, seen from the two sides), of
   the same class and the same aperture. (An aperture that ends up a quarter turn round must be square.)
4. Each direction is an edge of its own (3.5: "a bidirectional path is two explicitly related directed edges"). From
   A to B there is an edge if A's port is `out` or `both` and B's is `in` or `both`.
5. A port that is not connected is **capped**, with the reason: nothing is placed against it; a cube is against it
   with no port at that spot; the classes differ; the sizes differ; neither end lets anything through that way round.
   A capped port is a shut gate (the runbook's P0), never a hole (**"0.1 Non-negotiables"**: "No crossing into absent
   collision geometry").
6. **Links**: a join may also be written by hand between two ports the fit left with nothing against them. This is
   the runbook's arbitrary edge, for places ordinary space could not hold.
7. A map must name at least one **entry point**.
8. A published map lists the edges it should have. A reader works them out again and refuses the map if they differ
   (3.5: "Preview, prefetch and traversal must resolve the same edge and revision").

Walking through a fitted join is the same as walking across the map: the edge carries a **turn** (quarter turns
about the port's own axis) worked out so that the runbook's mapping (**"4.1 Transform mapping"**, `B * H * inverse(A)`)
lands a traveller exactly where the two placements say the far side is. For walls turned about up the turn is 0 and
this is Phase A's `T4DFrame.between` unchanged. It only matters for floors, ceilings and tumbled pieces.

Three maps of the same six pieces (the fixtures; from above, one letter per cube, `=` a join, `.` empty):

```
 chain: a line with two branches      ring: three pieces turned to fit      tower: three levels (ground level shown)

   K K . . . . . . . .                  . S . . . . .                         T T T K K . .
   . K . . . . . . . .                  . S S . . . .                         . T . . K . .
   I I I I T T T O O .                  . . S . . . .                         . . . . L . .
   . . . . . T . O O .                  . O O . . . .                         . . . . L . .
   . . . . . L . . . .                  . O O I I I I                         . . . . L L .
   . . . . . L . . S S                  . T . . . L .
   . . . . . L L S S .                  T T T L L L .                         one level up: I I I I, east of K's top cube
                                                                              two up: O O O O over it, S beside that
   joins: I=T  T=O  T=L  L=S  I=K       joins: S=O  O=I  O=T  T=L  L=I        O falls into K (one way, down a shaft);
   (K's fourth cube is above its        (I, O, T and L close a loop;          I's far end is joined BY HAND to T's west
   lower-right one)                     S hangs off O)                        door: a join space could not hold
```

## 7. World portals and cameras

What exists between two worlds is an **edge**. What you see of it is a **portal**: the port's opening, showing the
world beyond. The runbook's rules (**"5. World portals: rendering someone's forest through a hole"**) are kept:

- Worlds are **not** stood next to each other to be seen. Each is built around its own origin, far from the others
  (**"1. A world that is secretly a hamster enclosure"**: "keep the current scene stationary and transfer between
  local coordinate systems at seams"). The view through a port is drawn by a second camera in the world beyond,
  placed where the main camera would be if the two worlds really touched: the main camera's pose carried by the
  edge's map (**"5.2 Godot implementation options"**: "uses mapped actual render camera"). This is `T4DPortalView`
  from the first pass, unchanged.
- **What is drawn through a portal**: the world beyond as it is resident: its cubes' outlines, rails and port frames
  (known from its manifest), and the *preview* contents of its first cube. No labels. No portals of its own: a port
  seen through a portal is a plain surface (**"5.5 Recursion and visibility"**: "one-hop live render only").
- **The handover**: the camera rides to the port. On the frame it passes through, its place and its smoothed heading
  are carried by the edge's map, the world beyond becomes the world it is in, and the world behind is let go. What the
  portal showed is what is now around the camera, from the same eye point, so nothing jumps.
- **The gate**: if the cube beyond is not there in full, the port stays shut and the rider waits at it.

The **budget rule**, so that a weak machine survives (**"12.1 Provisional budgets"**, low tier):

| What | Kept |
|---|---|
| Worlds built | 2: the one you are in, and the one beyond the next port on your route |
| Cubes in full | 2: the one you are in and the next along your route |
| Cubes as previews | 2: the first cube beyond the ports of your cube, then cubes further along |
| Live portal views | 1, at the port ahead, at half the screen's resolution, only within 56 m of rail |
| Other ports that lead somewhere | a plain surface (no second camera) |
| Labels | the cube you are in only |

Not built: cached cubemap previews (P1), views whose rate drops with distance, a pool of more than one view, clip
planes for geometry that crosses a port (**"5.3 Perspective, clipping and seams"**), and portals for a free camera
looking back the way it came.

## 8. Streaming

Worlds are data fetched while the game runs. Nothing of them is in the build, and a pack holds **no code**
(**"7.1 Assets are not arbitrary scripts"**; this is the runbook's strategy B, 7.2: "Data-only streaming format").

### The cube pack

```
<pack>/catalog.json                          the head: universe, revision, and every definition and map with size and hash
<pack>/defs/<definition>/habitat.json        a world's skeleton: cubes, ports, rails, and each cube's two files
<pack>/defs/<definition>/cells/x_y_z.json           one cube in full
<pack>/defs/<definition>/cells/x_y_z.preview.json   the same cube, a few big things only
<pack>/maps/<map>.json                       placements, links, entry points, edges
```

`catalog.json` (the fields are the runbook's, 7.3, where it has them):

```json
{"schema_version": 1, "world_id": "polydemo", "graph_revision": "polydemo-000001", "min_tat4d_version": "0.2.0",
 "definitions": [{"definition_id": "piece_i", "revision": "r1", "path": "defs/piece_i/habitat.json", "sha256": "f3fc...", "bytes": 2699}],
 "maps": [{"map_id": "chain", "path": "maps/chain.json", "sha256": "d248...", "bytes": 645}]}
```

A cube file is a list of **items of registered kinds** (`box`, `pillar`, `ball` in this prototype), each with a
place, a size and a colour, none reaching outside its cube, at most 96:

```json
{"schema_version": 1, "cell": [0,0,0], "items": [{"type": "pillar", "at": [12.0, 2.25, 4.0], "size": [1.5, 4.5, 1.5], "color": "8c6254"}]}
```

Rules a reader keeps (`T4DPack`):

- A path stays inside the pack, holds only `a-z 0-9 _ - . /`, and ends in `.json`. No `..`, no scheme, no leading `/`.
- Every file but the catalog is checked against the **size**, then the **SHA-256**, that the file naming it gave.
  The wrong size is refused without hashing; the wrong hash is refused and not asked for again.
- A file over its limit (256 KiB for a manifest, 1 MiB for a cube) is refused. An unknown kind of item is refused.
- A catalog that wants a newer reader, or another schema, is refused.
- Files are written with sorted keys and no spaces, so the same tables always give the same bytes and hashes.

The demo pack is 58 files, 40 204 bytes: six worlds, three maps, 24 cubes.

### Where it is fetched from

`T4DPackSource` takes one base: a folder (the runbook's local fixture mode: "must work without network or Fridge"),
or an `http(s)` address. In the web build the default is `tat4d_packs/polydemo/` **beside the build**, resolved
against the page's own address. `tools/deploy_web.sh` copies the pack there; it is not in the `.pck`, and the script
that makes the fixtures is excluded from the export.

### Load and unload

`T4DResidency` decides, from where the traveller is and the route ahead. It fetches nothing itself: it hands out
jobs and is told what came back, so it runs the same in a check and in a game. Three levels: **shell** (outline,
ports, rails: from the world's manifest, no file), **preview** (the small file), **full**.

1. The cube you are in: full, always.
2. The next cubes along your route within 24 m of rail: full, nearest first, while the budget for full cubes (2) lasts.
   (**"6.2 Interest sets"**: "For a 3-second worst-case ready time at 4 m/s, prefetch at least 12 m ahead".)
3. The first cube beyond each port of your cube that leads somewhere, then route cubes that missed rule 2: preview,
   while the budget for previews (2) lasts.
4. The cube you just left: kept if the full budget still has room.
5. Everything else: let go at once. Never more of a cube is kept than is wanted.

At most 2 fetches run at once, the most wanted first. Two worlds of one definition share their files: one fetch
feeds both (N05).

### While a cube loads

Its outline, ports and rails are already there (they came with the world's manifest), tinted as *loading*. If its
preview has arrived, that is shown until the full file does. **A cube may be entered only when it is there in full**:
until then the seam or port into it is a shut gate, the rider waits in the cube it is in, and the readout says why.

### Failure

| What went wrong | What happens |
|---|---|
| No answer, or the server said no | Tried again after 0.5, 1, 2, 4 s (never every frame; N01). After 5 tries it gives up and says so. `retry()` asks again, for when the link is back. |
| The wrong size or hash | Refused, never used, not asked for again until the manifest changes (N02). |
| Not a cube file, an item of an unknown kind, an item outside the cube | Refused, as above. |
| The catalog, the map or a world's manifest fails | The map does not open; nothing is shown but the reason. |
| An answer arrives after the traveller has gone elsewhere | It wakes nothing up (S02). If it checks out, it is kept in the cache. |

In every case the traveller is still in a cube that is there in full (**"6.4 Eviction and failure"**: "Do not
disconnect the player from the only loaded habitat simply because new content fails").

### Cache

Checked files are kept in memory by hash, up to a budget (2 MiB by default), least recently used first out, never
one that a wanted cube is made of. A ride back along the same route fetched 2 new files and took 31 from the cache.
Not built: the on-disk cache of the runbook (**"7.5 Cache implementation"**, `user://tat4d/blobs/...`), so a reload
of the page fetches again (the browser's own cache may answer). Also not built: signing (7.3), the HTTP API of
**"7.4 HTTP API proposal"**, hash-named blobs, resuming a partial download, a disk quota.

## 9. The first pass (`tat4d-view`) and this model

| Part of `tat4d-view` | Now |
|---|---|
| `core/t4d_frame.gd` (socket frame, `between`) | **Kept**, unchanged. The polycube code uses `of_face` for every port and seam. `T4DFit.between` adds the turn about the port's axis; turn 0 is the old function. |
| `core/t4d_shape.gd` (cells, connected, sockets on outer faces) | **Kept**, unchanged. `T4DPolyDef` gives it its ports to check. Its pitch default is 10; a polycube world says its own (16). |
| `core/t4d_socket.gd` | **Kept**. A port is made into one (`socket_of`) for the graph and the portal. It has no flow or lane of its own: those are in `T4DPolyDef`. |
| `core/t4d_graph.gd` (one-way joins, routes between habitats) | **Kept**. `T4DPolyMap` fills one from the fit, so everything that walks a `T4DGraph` works on a fitted map. Its edges do not carry the turn: `T4DPolyMap.map_of` must be used for a pose. |
| `core/t4d_address.gd` (world, habitat, pose) | **Kept** for a free pose. **Added beside it**: `T4DPolyAddress` for parts (cube, face, port). |
| `runtime/t4d_world.gd` (build neighbours, cross a plane, ready check) | **Kept, not used by the demo.** It keeps whole habitats and has no budget. `T4DResidency` and `T4DPolyWorld` do the keeping by cube. The two should become one: see "next". |
| `runtime/t4d_probe.gd` | Kept, not used (the demo has no physics bodies). |
| `render/t4d_portal_view.gd` and its shader | **Kept**, unchanged: the demo's one live view. |
| `examples/two_rooms` and `?tat4d=1` | **Kept**, unchanged. Still Phase A's proof for a physics body. |
| `scripts/garden/side_door.gd` | **Changed**: `?tat4d=poly` opens the demo. Every other address opens what it did. |
| Checks `tat4d_check`, `tat4d_phase_a_check`, `tat4d_view_check` | **Kept**. `tat4d_standalone_check.sh` now also runs the two new checks in the empty project. |
| Rotation of a habitat when placed | **Missing before, added**: `T4DRot`. |
| Lanes, port flow, seams, junctions, rails as a graph, routes along rails | **Missing before, added**: `T4DPolyDef`, `T4DRailRider`, `T4DPolyMap.route`. |
| Fitting, capped ports with reasons, links | **Missing before, added**: `T4DFit`, `T4DPolyMap`. |
| Packs, hashes, a source, deciding what to keep | **Missing before, added**: `T4DPack`, `T4DPackWriter`, `T4DPackSource`, `T4DResidency`, `T4DPolyWorld`. |

Still missing against the runbook, in the order it would matter: a physics body crossing between polycube worlds
(the two-room fixture does it between two plain rooms); the traveller adapter (2.4); transactions and checkpoints
(4.4); leases and the full state machine of 6.1 (there are five states here, and no lease owners); environment
profiles (8); persistence (9); the editor plugin (10.1); cubemaps (5.4); signing and the HTTP API (7.3, 7.4).

## 10. Where the code is

| File | What it is |
|---|---|
| `addons/tat4d/poly/t4d_rot.gd` | The 24 turns, in whole numbers: cubes, faces, lanes. |
| `addons/tat4d/poly/t4d_poly_address.gd` | Addresses: read, write, the other name of a seam, placed and unplaced. |
| `addons/tat4d/poly/t4d_poly_def.gd` | A world as authored: cubes, ports, rail nodes, rails, routes inside it. |
| `addons/tat4d/poly/t4d_fit.gd` | Fitting placed worlds: mated faces, joins, capped ports, the turn of a join. |
| `addons/tat4d/poly/t4d_poly_map.gd` | A map: the fit plus links, a `T4DGraph`, routes through worlds, the cubes ahead. |
| `addons/tat4d/poly/t4d_rail_rider.gd` | Something following a route. |
| `addons/tat4d/poly/t4d_pack.gd`, `t4d_pack_writer.gd` | The pack: reading and checking; writing. |
| `addons/tat4d/poly/t4d_residency.gd` | Which cubes to keep, fetch jobs, retries, the cache. |
| `addons/tat4d/runtime/t4d_pack_source.gd`, `t4d_poly_world.gd` | Fetching from a folder or the web; opening a map and keeping it fed. |
| `addons/tat4d/examples/polycube/` | The fixtures (six pieces, three maps) and the demo view. |
| `deploy/web/tat4d_packs/polydemo/` | The fixture pack as files, written by `tools/tat4d/write_poly_packs.gd`. |
| `tools/checks/tat4d_poly_check.gd`, `tat4d_poly_view_check.gd` | The checks. `tools/capture/capture_tat4d_poly.gd`: pictures. |

## 11. Open questions for the owner

1. **Words.** Is one Tetris piece a "world" (as you said) or a "habitat" (as the runbook says)? Addresses use "world".
2. **How giant?** The runbook's 16 m is used. Should a cube be bigger (32 m, 64 m)?
3. **Start and exit.** Read as: a start is a port you may arrive by, an exit one you may leave by. Or is a start where
   a visit begins (a spawn point)?
4. **Tumbling.** May a world be placed on its side or upside down, or only turned about up?
5. **One file per cube** (as built, as you said) or one bundle per world with hash-named blobs (as the runbook says)?
6. **Rails for the player.** The runbook says a player is never locked to a rail. Is that still so, with rails as
   "the paths"? (Pets and cameras follow them here; a player would walk freely.)

## 12. What to build next

1. **Walk it.** Put the two-room fixture's physics traveller into a polycube world: floors and walls from the cube
   files, the crossing detector at every port with an edge, gates on capped and not-ready ports. That makes
   `T4DWorld` and `T4DResidency` one thing.
2. **A second view and cubemaps** (the runbook's Phase B), so every port in sight shows something true.
3. **One real cube**: a piece of the Woods as a cube file with registered kinds for its trees and ground, to learn
   what the format is missing.
4. **Signing and the on-disk cache**, before any pack is served from anywhere but beside the build.

## 13. Worlds that are walked in (`?tat4d=walk`)

A map with `"rules": "walk"` is one somebody walks in. The pieces stand where the map puts them, in one space, so a
border between two of them is a doorway like any other and nothing is carried across. (The portals of section 7 are
for joins space could not hold. A walked map may not have any yet: see "not built".)

**Cubes.** 32 m a side, faces ruled in 5 lanes, so a doorway 6 m wide and 6.4 m tall in lane `0,-2` starts at the
floor. A cube is one node with one body: floor, four walls 9 m high with a gap at each doorway, and the things in its
file. Each cube has its own half (0.5 m) of a wall, so a wall is whole whether or not the cube behind it is there.

**What is loaded** (`T4DNearResidency`): the cube the traveller is in and every cube one doorway away, in full, and
nothing else. A cube has at most a handful of doorways, so that is a handful of cubes however big the map. The
traveller is in the next cube once they are 1 m past the border, so standing in a doorway does not load and unload.

**Gates.** Every doorway has one. It is shut until the cube beyond is built, in the physics space, and has floor of its
own inside each of its doorways (`T4DProbe`). A doorway that leads nowhere stays shut. A port that is only a way in
opens for somebody on the outside of it and shuts when they are 1 m clear.

**Seeing into the next cube.** Nothing is faked: the next cube is really there beyond the doorway, so the view through is
right from anywhere, there is nothing to change on the way through, and it costs no second camera. It is there before its
gate opens and is freed when you are two doorways off. A second camera (`T4DPortalView`) is only for joins space could not
hold: the two rooms, the polycube demo, the block woods and the ball woods.

**Rails** run from doorway to doorway in one sweep, square to both faces, so heading carries on over a border whichever
way the pieces are turned. A junction may have a `dir`, the line its rails leave it along; without one a ride may turn
a corner there on the spot, which a player would feel. `T4DPolyMap.ride` finds a way with no such corner and no turning
back; `route` is as it was. Rails run at the middle height of the doorways, and the track lies on the floor under them.

**Stations.** A junction with a `dir` and a `station` (its name). `T4DWalker` can `board` only when standing at one, and
`leave` only when the cart is standing at one; it stops 2.5 s at each station on its way. Everywhere else is on foot.
At a border the cart asks the same question a gate does, and waits if the cube beyond is not there.

```json
{"id": "stop1", "cell": [1,0,0], "at": [16, 3.2, 16], "dir": [1,0,0], "station": "Long Halt"}
{"id": "s01", "cell": [0,0,0], "face": "px", "lane": [0,-2], "aperture": [6, 6.4]}
```

**What is refused** (`T4DPlacement`, and `T4DFit` for the first two), each with a sentence that names the piece and door:

| Wrong | What it says |
|---|---|
| Two pieces in one place | `long1 and tee1 both fill cube 3,0,0 of the map` |
| A piece tipped over | `tee1 is tipped over (turn pypz): a piece may only be turned about the vertical axis (...)` |
| A door against a wall | `long1's door e (long1:3,0,0:px:0,-2) faces corner1:0,0,1, which has a wall there and no door: ...` |
| Doors that do not match | `... meets tee1's door w (...), but they are different sizes (6.0 by 6.4 m and 4.0 by 6.4 m)` (or kinds, or flow) |
| A cube nobody can get to | `long1:3,1,0 cannot be reached on foot from the entry, ...` |
| A piece nobody can get to | `tee1 cannot be reached: no way leads to it from the entry, ...` |
| A doorway off the floor, or in one | `long1's door e starts 6.40 m above the floor: nobody could walk through it` |
| A join by hand | `... is joined by hand to ...: they do not stand against each other, ...` |

A door with nothing against it is allowed: it is an outside door, and stays shut.

`T4DFit.snap` answers where a piece goes so that one of its doors meets a door that is already placed.

| File | What it is |
|---|---|
| `poly/t4d_doors.gd` | The doorways of a cube, as somebody on the map meets them. |
| `poly/t4d_placement.gd` | What a walked map must keep to. |
| `poly/t4d_near_residency.gd` | Which cubes to have for somebody on foot. |
| `runtime/t4d_walk_world.gd` | Builds and lets go of cubes, their bodies and gates; finds the stations. |
| `runtime/t4d_walker.gd` | Somebody on foot and on the rails. |
| `runtime/t4d_plain_cube.gd` | How a cube looks when the host paints nothing; the track and the station signs. |
| `examples/walkabout/` | Three pieces (long, T, corner), two maps of them, and a view with a ring and buttons. |
| `scripts/garden/worlds/world_walk.gd` | The same view as a hedgepet, among the game's own trees, rocks and brush. |

Not built: a portal in a walked map; ramps, stairs and falls between levels; a cube two doorways off seen through both
(its gate is shut); choosing which way to turn while riding (you choose a station and the way is found); sound; saving.

**What was measured** (30 December 2026, Godot 4.7.2 headless on a small two-core server, one core, no graphics card;
`tools/checks/tat4d_walk_check.gd`):

| | |
|---|---|
| Every pair of doors of every two pieces, at each of the four turns, ridden through | 400 rides, 2320 cube borders, all 16 pairs of turns |
| Largest jump at a border | 0.000000 m, 0.000000 degrees (to six places) |
| Between any two steps of 5 cm | never more than 0.4 mm too far, never more than 0.19 degrees of turn |
| Both maps walked end to end and back with a body | 44 doorways; never more than 4 cubes there; never a frame in a cube that was not |
| Rides between every two stations, at 60 steps a second | 1711 m; never more than 0.6 mm past what the speed gives, never more than 0.50 degrees in a step |
| A plain cube | 20 to 22 nodes; about 4 ms to build (slowest 6); ready to stand on after about 5 ms (slowest 9) |
| A cube with the game's art | 33 to 35 nodes; about 26 ms (slowest, the first, 175) |
| The whole scene, game's art, drawn in software | 180 to 247 nodes, 141 to 188 draw calls, 78 000 to 116 000 primitives |

In the game's view the work is spread over frames (`Slicer`, 5 ms at a time). Drawn in software at a few frames a second,
a cube was ready 1 to 1.8 s after it was begun, and the very first, which makes the leaf clusters all of them share,
after 7.7 s. Four pictures from that run are in `tests/results/2026-12-30/tat4d_walk/`. Nobody has run it in a browser or on a phone, so frame rate there is
unknown. The pack is 30 files, 22 534 bytes.
