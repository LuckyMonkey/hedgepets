# Habitats: the block woods and the ball woods

Two places at the end of two old tunnels in the den (tap a tunnel's mouth). You walk there as a pet: tap to walk, drag to
look, or the arrow keys / WASD and Shift. Nobody else lives there yet, nothing is collected there, and nothing about them
is saved.

- **The block woods** (`scripts/garden/habitats/block_woods.gd`): eight pieces of forest shaped like Tetris pieces, joined
  by gateways of bent branches. They are joined in loops that would not fit on a map. One gateway leads down into a burrow;
  the hole at the bottom of the burrow comes out in the sky, one way. 🧊 draws the pieces' outlines.
- **The ball woods** (`ball_woods.gd`): four worlds that are balls, with the land all round the inside, laid in Tetris
  pieces. The ball rolls under the pet as it walks, so down is always down. Clear tubes lead from ball to ball.

🔭 shows the habitat you're in from outside. The pet is whoever is following you, or else a resident.

## How it works

`addons/tat4d` (its README) knows the joins, builds the neighbours and does the crossing. `habitat_place.gd` is what both
places share: the visit (it is an `Elsewhere`, like the den), input, the pet, the camera and the views. A place says what a
habitat is (`make_graph`, `make_habitat`) and how you move in it (`move`, `camera_reach`, `ground_under`).

- Everything is built by code from the game's trees, rocks and prop kit, with fixed seeds of its own. Nothing here is on
  `BakeCache.GENERATORS`, and nothing in the garden or the woods draws from these seeds.
- Only the habitat you're in, the one you left and its neighbours exist at a time. The first visit builds three or so.
  After that they are built while you walk, a few milliseconds a frame (`Slicer`): a builder gives the frame back in its loops.
- Every live view draws the scene again. There are at most two (one on the low tier); other openings show the colour of
  the air beyond. Openings behind the camera cost nothing.
- Movement is worked out from the shape, not from physics bodies.

## Add a room

Add it to `ROOMS` in `block_woods.gd` (cells, doors as `[cell, face]`, look, trees, `hue` for its outline) and join it in `JOINS`. Mistakes are
reported when the place is built: a door on an inside face, a shape in two parts, two joins on one door.
For a ball, add it to `BALLS`: a tube is named for the ball it leads to, which needs one leading back (where it starts, which
way it goes, its colour). A ball has one or two tubes.

## Check and look

```
godot --headless --audio-driver Dummy --path . --script tools/checks/tat4d_check.gd
HEDGEPETS_FRESH=1 godot --headless --audio-driver Dummy --path . --script tools/checks/habitat_check.gd --fixed-fps 60
HEDGEPETS_FRESH=1 godot --headless --audio-driver Dummy --path . --script tools/checks/habitat_input_check.gd --fixed-fps 60
godot --path . --audio-driver Dummy --resolution 540x960 --fixed-fps 30 --script tools/capture/capture_habitats.gd -- blocks out_dir
godot --path . -- --start=blocks        # or --start=ball: straight there
```
