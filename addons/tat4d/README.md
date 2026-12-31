# tat4d: rooms joined by openings

A small Godot 4.7 library for places that don't fit in ordinary space. A world is a set of **habitats** and the
**joins** between their openings; a habitat has no position in a bigger map. You see through an opening into the next
habitat, and walk through without a cut. It knows nothing about HedgePets.

| File | What it is |
|---|---|
| `core/t4d_frame.gd` | The maths: an opening's frame (+Z out, +Y up in the opening) and the turn that joins two of them. |
| `core/t4d_socket.gd` | An opening: frame, size, kind (`walk`, `fall`, or your own). |
| `core/t4d_shape.gd` | A space of cubes joined face to face; what's wrong with one; what's inside; sliding along its walls. |
| `core/t4d_address.gd` | Where something is: world, habitat, and its pose in that habitat's own space. The only kind of place worth keeping. |
| `core/t4d_graph.gd` | Which opening leads where, one way or both; routes. Turns bad joins down with a reason. |
| `runtime/t4d_world.gd` | Builds where you are and what's next to it, lets the rest go, and carries a traveller across once. |
| `runtime/t4d_probe.gd` | For hosts with physics bodies: is there ground of the habitat's own under a point? |
| `render/t4d_portal_view.gd` | One live view through an opening. Keep one or two and move them about. Drawn by `t4d_portal.gdshader`. |

Rules a host has to keep:

- Call `travel(was, now)` with the middle of the body, after moving it; if it returns something, move the body, its
  velocity, its goal and its camera by `map`.
- The traveller changes habitat a little way past an opening (`T4DWorld.COMMIT`). Until the camera has gone through too, draw from where the camera
  is (`beyond()` gives the way back).
- A camera closer than `T4DPortalView.TOO_NEAR` to an opening can't be shown a picture in it. Ask `is_through` which room it
  belongs in.
- Put nothing within `T4DPortalView.CLEAR` outside an opening: the view is drawn a little way back, so that whoever is part
  way through is in front of it, and anything else there would be too.

- A crossing is turned down (`refused`, with why) when the habitat beyond isn't ready, and nothing changes: the traveller
  is still in the habitat it was in. Keep a gate shut on every opening that isn't `is_passable()`, and if `refused` fires
  all the same, put the traveller back where it last stood.

## Ready

A habitat is ready when it is built, in the tree, and `ready_check` (if the host gives one) finds nothing wrong:
`func(habitat: String, node: Node3D) -> String`, returning `""` or what's missing. `why_not_ready()` gives the reason
and `is_ready_for()`, `is_passable()`, `beyond()` and `travel()` all go by it.

- A host that works movement out from shapes (HedgePets does) gives no check: built is ready.
- A host with physics bodies must give one, because a habitat that is only loaded has no floor: use
  `T4DProbe.ground_under()` under every place an opening sets a traveller down (`T4DWorld.COMMIT` inside it).

## Two rooms

`examples/two_rooms/` is the smallest world there is: two cubes around the same origin, a door each way and a hole in one
floor that comes out of the other's ceiling. The traveller is a `CharacterBody3D`, the rooms have gates and a check for
ready, and the label shows the address, the count of crossings and each opening open or shut (and why).

```
godot --path . res://addons/tat4d/examples/two_rooms/two_rooms.tscn      (WASD or arrows; Q and E look round)
```

`two_rooms_view.tscn` is the same fixture made to be looked at, with a mouse and keys or a thumb on a phone:

```
godot --path . res://addons/tat4d/examples/two_rooms/two_rooms_view.tscn
```

- Walk with the ring (bottom left) or WASD / arrows; look round by dragging anywhere else, or Q and E.
- The readout says which room you are in, how many crossings so far, each opening open or shut and why, and what
  happened last. Signs over the openings say where they lead; a shut gate is grey and says why.
- Two switches make a crossing be refused on purpose. "Take the floor away" removes the other room's colliders: it is
  still built, it is not ready, and the gate shuts. "Leave the gates open" is the host's mistake: you walk through, the
  world refuses, and you are put back where you last stood.
- "Back" reloads the page without its query in a browser, and goes to the project's main scene anywhere else.
- The camera tips over to look straight down at the hole in the floor, so that it goes down after you. The rooms are ruled in metre squares by the view only; the fixture's own
  two colours and nothing else.

A host opens it however it likes. HedgePets does from the web address `?tat4d=1`.

In that view every opening that leads somewhere now shows the next room, live (`T4DPortalView.share_out`), and the camera
stays behind, looking through, until it has come through itself, so nothing jumps. For that the rooms draw only their inner
faces and no sleeves (`room.gd`, `open_up`): a sleeve would stand where `T4DPortalView.CLEAR` wants nothing. You can still
stand in one. One level deep: an opening seen through an opening is a plain surface, the colour of the room beyond.

## Worlds made of giant cubes (`poly/`)

A second, newer layer: a world is a polycube of giant cubes with ports on its outer faces and rails inside; worlds are
fitted into maps; cubes are fetched from a pack while the game runs. The design, with the runbook beside it, is
`docs/TAT4D-POLYCUBE.md` in the host's repository. It uses the frame, shape, socket, graph and portal view above
unchanged, and does not use `T4DWorld` yet.

| File | What it is |
|---|---|
| `poly/t4d_rot.gd` | The 24 turns of a cube, in whole numbers. |
| `poly/t4d_poly_address.gd` | The name of a part: `world:cube:face:port` (`oak1:1,0,0:px:0,-1`). |
| `poly/t4d_poly_def.gd` | A world as authored: cubes, ports (start, exit or both), seams, junctions, rails, routes. |
| `poly/t4d_fit.gd`, `poly/t4d_poly_map.gd` | Worlds placed and fitted into a map; routes along the rails through several worlds. |
| `poly/t4d_rail_rider.gd` | Something following a route: a pet, a camera. Waits at a gate; never a player. |
| `poly/t4d_pack.gd`, `poly/t4d_pack_writer.gd` | The cube pack: plain JSON, every file checked by size and SHA-256. No code. |
| `poly/t4d_residency.gd` | Which cubes to keep (full, preview, outline), fetch jobs, retries, a cache. |
| `runtime/t4d_pack_source.gd`, `runtime/t4d_poly_world.gd` | Fetch from a folder or the web; open a map and keep it fed. |

`examples/polycube/` is six fixture pieces, three maps of them, and a view:

```
godot --headless --path . --script tools/tat4d/write_poly_packs.gd -- /tmp/polydemo      (the pack, as files)
godot --path . res://addons/tat4d/examples/polycube/poly_view.tscn -- packs=/tmp/polydemo map=ring mode=ride
```

The view never reads the fixtures: only a pack. With no `packs=` it looks beside a web build
(`tat4d_packs/polydemo/`), or in the host's `deploy/web/tat4d_packs/polydemo` at a desk. HedgePets opens it from the
web address `?tat4d=poly`.

## Worlds to walk in

A map with `"rules": "walk"`: the pieces stand in one space, only the cube you are in and those one doorway away exist,
and rails run between stations. Section 13 of the design.

| File | What it is |
|---|---|
| `poly/t4d_doors.gd`, `poly/t4d_placement.gd` | The doorways of a cube; what a walked map must keep to, and what is said when it does not. |
| `poly/t4d_near_residency.gd` | Which cubes to have for somebody on foot. |
| `runtime/t4d_walk_world.gd` | Cubes with bodies and gates, built and let go. Call `follow(where they are)` each physics frame. `dress` paints. |
| `runtime/t4d_walker.gd` | Somebody in it: set `wish` to walk; `board(address)` and `leave()` at a station. |
| `runtime/t4d_plain_cube.gd` | The plain look, and the track and signs. |

```
godot --path . res://addons/tat4d/examples/walkabout/walk_view.tscn -- map=turned      (the ring, WASD or arrows; drag to look)
```

HedgePets opens its own version of that view, as a pet among its own trees, from the web address `?tat4d=walk`.

## Checks

- `tools/checks/tat4d_walk_check.gd`: walked worlds: what is refused, every pair of doors at every turn ridden through,
  both maps walked end to end with a body, stations, gates, a one-way door. Pictures: `tools/capture/capture_tat4d_walk.gd`.

- `tools/checks/tat4d_poly_check.gd`: the polycube model with nothing drawn, in eight parts, each PASS or FAIL with a count.
- `tools/checks/tat4d_poly_view_check.gd`: the polycube view: the ride, what is kept, a pack that is not there, a dead link.
  Pictures: `tools/capture/capture_tat4d_poly.gd` (needs a display).

- `tools/checks/tat4d_check.gd`: the maths, shapes and joins (no game, a second or two).
- `tools/checks/tat4d_phase_a_check.gd`: the two rooms. Crossings turned down three ways, a hundred walked crossings, a
  fall, and the rooms never meeting. Give it `-- trace.jsonl` to keep every crossing.
- `tools/checks/tat4d_portal_view_check.gd`: seeing into the next room, and that what is seen is what is walked into. With a
  display it compares pictures. What it costs: `tools/perf/tat4d_portal_cost.gd` (needs a display).
- `tools/checks/tat4d_view_check.gd`: the view, driven by touches and a mouse (ring, switches, readout, looking round), and
  which web addresses open it. Pictures: `tools/capture/capture_tat4d_view.gd` (needs a display).
- `tools/checks/tat4d_standalone_check.sh`: the maths, the two rooms and both polycube checks and the walk check in an empty project that holds only this folder.
