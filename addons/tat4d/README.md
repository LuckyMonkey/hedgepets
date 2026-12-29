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
- The camera draws in to 2.5 m at a doorway so that it fits inside the sleeve on the far side; it is as far behind you
  just after a crossing as just before. The rooms are ruled in metre squares by the view only; the fixture's own
  two colours and nothing else.

A host opens it however it likes. HedgePets does from the web address `?tat4d=1` (its `scripts/garden/side_door.gd`).

Not there yet: no view through the openings in this fixture (you see the end of the sleeve until you're through), and a
sleeve stands where `T4DPortalView.CLEAR` wants nothing, so the two can't be used together as they are.

## Checks

- `tools/checks/tat4d_check.gd`: the maths, shapes and joins (no game, a second or two).
- `tools/checks/tat4d_phase_a_check.gd`: the two rooms. Crossings turned down three ways, a hundred walked crossings, a
  fall, and the rooms never meeting. Give it `-- trace.jsonl` to keep every crossing.
- `tools/checks/tat4d_view_check.gd`: the view, driven by touches and a mouse (ring, switches, readout, looking round), and
  which web addresses open it. Pictures: `tools/capture/capture_tat4d_view.gd` (needs a display).
- `tools/checks/tat4d_standalone_check.sh`: both of those in an empty project that holds only this folder.
