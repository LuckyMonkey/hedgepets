# tat4d: rooms joined by openings

A small Godot 4.7 library for places that don't fit in ordinary space. A world is a set of **habitats** and the
**joins** between their openings; a habitat has no position in a bigger map. You see through an opening into the next
habitat, and walk through without a cut. It knows nothing about HedgePets.

| File | What it is |
|---|---|
| `core/t4d_frame.gd` | The maths: an opening's frame (+Z out, +Y up in the opening) and the turn that joins two of them. |
| `core/t4d_socket.gd` | An opening: frame, size, kind (`walk`, `fall`, or your own). |
| `core/t4d_shape.gd` | A space of cubes joined face to face; what's wrong with one; what's inside; sliding along its walls. |
| `core/t4d_graph.gd` | Which opening leads where, one way or both; routes. Turns bad joins down with a reason. |
| `runtime/t4d_world.gd` | Builds where you are and what's next to it, lets the rest go, and carries a traveller across once. |
| `render/t4d_portal_view.gd` | One live view through an opening. Keep one or two and move them about. Drawn by `t4d_portal.gdshader`. |

Rules a host has to keep:

- Call `travel(was, now)` with the middle of the body, after moving it; if it returns something, move the body, its
  velocity, its goal and its camera by `map`.
- The traveller changes habitat a little way past an opening (`T4DWorld.COMMIT`). Until the camera has gone through too, draw from where the camera
  is (`beyond()` gives the way back).
- Put nothing within `T4DPortalView.CLEAR` outside an opening: the view is drawn a little way back, so that whoever is part
  way through is in front of it, and anything else there would be too.

Check: `tools/checks/tat4d_check.gd` (no game, a second or two).
