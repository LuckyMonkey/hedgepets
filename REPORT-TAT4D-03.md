# REPORT-TAT4D-03

Status: the Phase A fixture has now been **looked at**, by me, in pictures: drawn under Xvfb on the fridge (software
rendering) and, as the real web export, in headless Frown. It is on the HedgePets development copy for the owner to
open. No person has played it on a real screen or a phone yet; that is the one part of the Phase A gate still open.
Nothing here touched production, `main`, or pull request #2.

Branch `tat4d-view`, on top of `f8959ae` (REPORT-TAT4D-02). Godot 4.7.2, GL Compatibility. All runs on the fridge,
`nice -n 15`, one Godot at a time.

## How to see it

- Development copy: `https://dev.fridge.run/hedgepets/?tat4d=1` (fridge.run sign-in). Without `?tat4d=1` it is the
  game as before; `?start=blocks` and `?start=ball` still open the block and ball woods there.
- At a desk: `godot --path . res://addons/tat4d/examples/two_rooms/two_rooms_view.tscn`.
- Walk with the ring (bottom left) or WASD / arrows. Look round by dragging anywhere else, or Q and E. A second
  finger can look while the first walks.
- It starts facing amber's east door. Push the ring up: one step past the door you are in the teal room and the count
  goes up. The readout at the top says
  which room, how many crossings, each opening open or shut and why, and what happened last.
- To see a refusal: tap "The ... room has a floor. Tap to take it away." The door shuts, turns grey and says why. Then
  tap "Gates work. Tap to leave them open (a mistake)" and walk through anyway: you are put back where you last stood
  and the readout says why. Tap both again to mend them.
- The hole in amber's floor (behind you and to the left as you start) drops you out of teal's ceiling.
- "< Back to the garden" leaves.

## What was built

- `addons/tat4d/examples/two_rooms/two_rooms_view.gd` (+ `.tscn`): extends the fixture's own script and changes none of
  its rules. Light, the two colours ruled in metre squares, signs, a following camera that stays inside the walls, the
  ring and drag-to-look for touch and mouse, the readout, the two switches, the way back. No game code.
- `scripts/garden/side_door.gd`: which scene a web address opens. `?tat4d=1` (or `?tat4d`) is the view, `?viewer` is
  the pet viewer as before, everything else the garden. `garden.gd` asks it where it used to test for `?viewer`.
- `two_rooms.gd`: one fix (below). `room.gd`: `gate_mesh()`.
- `tools/checks/tat4d_view_check.gd`, `tools/capture/capture_tat4d_view.gd`.
- `tools/checks/tat4d_phase_a_check.gd`: a fifth part, fast crossings (the runbook's T02).

## What the pictures show

Ten pictures are in `tests/results/2026-12-29/tat4d_view/` (540 x 960, from an 810 x 1440 run under Xvfb with Mesa
llvmpipe): inside amber, in the doorway, just through, inside teal, the shut gate, past the open gate, turned back, the
hole, falling in, landed.

Fixed after looking:

- **The way you came in was shut behind you for one frame.** A room's gates were only set while it was the room you
  were in, so on the tick of a crossing the new room's gates were as they were left (shut, at first). Nothing collided,
  but a grey slab flashed in the doorway and a camera that avoids walls slammed into the traveller's back. The gates of
  the room just entered are now set in the same tick (`_set_gates`). The Phase A check's numbers did not change.
- With one flat colour a room could not be read at all: no sense of distance, or of moving. The view rules each colour
  in metre squares and adds a weak second light so no two faces are the same shade. Nothing else was drawn.
- A long "turned back" sentence ran off the bottom of the readout. It grows with what it has to say now.
- It started facing north with the door out of sight to the right. It starts behind the traveller, facing the door.
- A door's sign was above the door, behind the readout; it hangs across the top of the opening now. And from out in a
  sleeve the camera read the next room's sign mirrored: signs are one-sided now.

Not from the pictures, from arithmetic: the fixture's own camera sits 6 m behind the middle of a 10 m room, which is
outside the wall. The view's camera shortens to what is clear (a ray against the room's colliders).

Still wrong, and left:

- **A crossing is a cut.** In the doorway you look at the blank end of the sleeve, and one step later you are in the
  other room, looking into it from inside its own sleeve. Nothing is seen through an opening. That is Phase B.
- **The camera draws in to 2.5 m at a doorway** (from 6.7 m) so that it fits in the 2 m sleeve on the far side; the
  traveller fills a third of the screen there. It is the same distance just before and just after, so it does not jump.
- A door's sign looms across the top of the screen as you walk under it.
- After the fall the camera is cramped (the hole is in a corner, and the join turns the look to face it) and the
  ceiling's "IN ONLY" sign is in the way for a moment.
- The traveller is a plain capsule: you cannot tell which way it faces.
- Drawn in software only. Not seen on a real graphics card or a phone; no frame times were measured.

## The export in a browser

The web export of this branch (`tools/deploy_web.sh`'s steps up to its upload; 855 s; 97 MB) was opened in headless
Frown (`frown-headless:e359ba2`, WebGL 2 in software, no network, served from a loopback server inside the container
because the development address needs a sign-in I cannot do). With `?tat4d=1` the fixture was open 40 to 58 s after
the page (three runs); the console held five or six lines, none an error or a warning. A drag on the ring walked the traveller through the
east door: the page's own `window.tat4d` read `amber`, 0 crossings and then `teal`, 1. 8 of 8 steps, on the last two
exports (the one on the development copy is the last).

My first walk failed, and the fault was the walk's: Godot's web build takes `pointermove` from the window, not
`mousemove`, so the drag never arrived. Refusals, the fall and touch were not driven in the browser (they are in the
headless check); a real finger on a real phone has not been tried.

## Checks

The checks REPORT-TAT4D-02 names, on this branch, with the same prefix (a private HOME, `HEDGEPETS_FRESH=1`,
`PULSE_SERVER=none`), `--fixed-fps 60`, 600 s each, no bake cache in the worktree (as then). The times include
waiting for the one Godot lock while my captures and exports ran and while another job loaded the machine, so they
say nothing about speed; the exit codes are the result.

The Phase A check, same command as REPORT-TAT4D-02 (its first four lines are that report's, figure for figure):

```
refusals: not built, built hollow, a gate left open (turned back once); ready 0 ticks after its colliders came on
crossings: 100 walked there and back (slowest 3.95 m/s), 1 traveller, 2 rooms, 97 nodes after 2 and 97 after 100, 17726 ticks
fall: through the floor at -5.06 m/s, out of the ceiling at -5.06, landed 54 ticks later at -13.72; home by the door
apart: tat4d://two_rooms/amber/5.00,0.60,5.00 and tat4d://two_rooms/teal/5.00,0.60,5.00 are 400 m apart in the scene; 263 rays, none found the other room
fast: 4 crossings thrown at 12, 30, 60 and 60 m/s, each found once; the longest step through an opening 0.99 m
PASS tat4d_phase_a_check
```

The standalone check: `PASS tat4d_check`, `PASS tat4d_phase_a_check` (96 nodes, as before; the same `fast:` line),
`PASS tat4d standalone (13 scripts, none of the game's)`: one more script than before, the view. The independence
scan: PASS (it failed once on the way, rightly: my README named a path in the game).

The new check:

```
doors: 13 addresses, ?tat4d=1 opens the fixture and nothing else does
view: ring through the east door in 85 ticks; gate held; turned back once with the reason shown; home; 2 crossings, 3 notes
PASS tat4d_view_check
```

It pushes touches and mouse events into the window headless: the ring, a second finger looking while the first walks,
taps on the two switches, a mouse drag to look, the readout's words after each, the camera inside the room.

| Check | REPORT-TAT4D-02 final exit | Exit now | time | |
|---|---|---:|---:|---|
| `collect_check` | 0 | 0 | 124s |  |
| `collision_check` | 1 (0 at baseline; not steady) | 0 | 150s | passed this time; REPORT-TAT4D-02 shows it is not steady on either commit |
| `den_check` | 0 | 0 | 104s |  |
| `descriptions_check` | 0 | 0 | 1s |  |
| `determinism_check` | 0 | 0 | 4s |  |
| `foliage_bake_check` | 1 | 1 | 3s | same: no bake cache in a fresh checkout |
| `fps_check` | 0 | 0 | 9s |  |
| `game_check` | 0 | 0 | 98s |  |
| `grab_check` | 0 | 0 | 113s |  |
| `habitat_check` | 0 | 0 | 149s |  |
| `habitat_input_check` | 0 | 0 | 444s |  |
| `hide_check` | 0 | 0 | 305s |  |
| `life_check` | 0 (1 at baseline; flaky) | 0 | 367s |  |
| `motion_check` | 0 | 0 | 161s |  |
| `nursery_check` | 0 | 0 | 122s |  |
| `perch_check` | 0 | 0 | 150s |  |
| `pet_parity_check` | 0 | 0 | 294s |  |
| `rotation_check` | 0 | 0 | 13s |  |
| `sky_clip_check` | 0 | 0 | 285s |  |
| `skybox_check` | 0 | 0 | 167s |  |
| `story_check` | 0 | 0 | 191s |  |
| `stuck_check` | 0 | 0 | 500s |  |
| `tat4d_check` | 0 | 0 | 3s |  |
| `tat4d_phase_a_check` | 0 | 0 | 73s | now with the fast part |
| `tat4d_view_check` | new | 0 | 3s | new |
| `woods_check` | 0 | 0 | 214s |  |
| `woods_clip_check` | 1 | 1 | 199s | same: "3 solid hits, 9 leafy hits" |
| `world_editor_check` | 124 | 124 | 600s | same: script error at line 70, then the time limit |
| `yard_check` | 0 | 0 | 169s |  |

Exit 0: 24 of 28 then, 26 of 29 now. The three that fail are the three that failed before any t@4D work, for the
same reasons. `collision_check` and `life_check` passed here; both are unsteady and one run settles nothing.

## The four questions of REPORT-TAT4D-02: what I assumed

1. *Should the game's own woods get a `ready_check`?* Not touched. The game still takes "built" as "ready".
2. *Split t@4D out into its own project now?* Assumed **not yet**: the view lives in the addon's examples and uses no
   game code (the standalone check runs with it in the folder: 13 scripts), and the one thing that is the game's, the
   web address, is in the game (`side_door.gd`).
3. *Sleeve or clear space outside an opening?* Assumed **the sleeve stays for now**, because Phase A was built and
   checked with it. The camera was made to fit it. This is still the owner's call and it decides how Phase B's view
   through an opening can work, so Phase B was not started.
4. *Who takes pictures and plays?* Answered in part: a capture script now exists and runs under Xvfb in the
   `frown-headless` image, and the fixture is on the development copy. The playing is still the owner's.

## Phase A: what is left

- A person playing it on a real screen (runbook 17.2, question 8), and their word on the seam.
- Edges are still dictionaries and there are no JSON schemas (a Phase A task, not in its definition of done).
- No traveller adapter (runbook 2.4), no transaction object or lasting checkpoint (4.4).
- No physical door at an odd angle: turning is covered by the maths check (200 random joins), a quarter turn and
  floor to ceiling.
- Turning round on the plane itself (T05) is not exercised by a physics body.
- No sandbox project of its own in the tree (2.2).

## Rollback

`git revert` this branch's commits. The one line outside the addon and the checks is in `scripts/garden/garden.gd`
(the `?viewer` test became a call to `side_door.gd`, which answers the same for every address but `?tat4d`).
