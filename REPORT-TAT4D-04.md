# REPORT-TAT4D-04

Status: the owner's idea of worlds made of giant cubes (2026-12-29) is written down as a design, built as a core with
checks, and shown in a demo that runs in a browser from a pack fetched while it runs. It is **not** in the game and
**not** released: nothing was uploaded, `tools/deploy_web.sh` was not run, and the development copy was not touched.
No person has looked at it on a real screen; everything below was seen by me, in pictures drawn in software.

Branch `tat4d-polycube`, on top of `tat4d-view` (`29206cf`, REPORT-TAT4D-03). Godot 4.7.2, GL Compatibility. All runs on
the fridge, `nice -n 15`.

The design, with the runbook beside it section by section, is `docs/TAT4D-POLYCUBE.md`. Read that first.

## How to see it

- In a browser, from a web build with the pack beside it: `?tat4d=poly`. Add `&map=ring` or `&map=tower`, and
  `&mode=ride` to start on the ride. Without `?tat4d=poly` the game is as before; `?tat4d=1` is still the two rooms.
- At a desk: `godot --path . res://addons/tat4d/examples/polycube/poly_view.tscn` (it reads
  `deploy/web/tat4d_packs/polydemo`).
- Buttons along the bottom: **Whole map** (the worlds as they fit), **One world** (every cube, port, seam and
  junction with its address), **Ride** (the camera follows the rails from the map's entry to its far end),
  **Pause**, **Map** (chain, ring, tower: the same six pieces), **Link** (adds 1.5 s to every file, to see a gate hold).
- The readout says the map, the cube you are in, the next port and where it leads, which cubes are kept and at what
  level, what has been fetched, and what is being drawn.

## What was built

- `docs/TAT4D-POLYCUBE.md`: the model, the address scheme, the pack format, the budget rule, and a table of what
  `tat4d-view` had against it.
- `addons/tat4d/poly/` (9 scripts, no game code, nothing drawn): turns, addresses, a world's cubes, ports and rails,
  fitting, maps and routes, a rail rider, the pack reader and writer, and which cubes to keep.
- `addons/tat4d/runtime/t4d_pack_source.gd`, `t4d_poly_world.gd`: fetching (a folder or the web) and keeping a map fed.
- `addons/tat4d/examples/polycube/`: six fixture pieces (I, L, T, S, O and one on two levels), three maps of them, the view.
- `deploy/web/tat4d_packs/polydemo/`: the fixture pack as 58 files, 40 204 bytes. `tools/tat4d/write_poly_packs.gd` writes it.
- `scripts/garden/side_door.gd`: `?tat4d=poly`. `tools/deploy_web.sh`: one more copy (the pack, beside the build).
  `export_presets.cfg`: the fixtures script is left out of every export, so no build can have the worlds inside it.
- `tools/checks/tat4d_poly_check.gd`, `tools/checks/tat4d_poly_view_check.gd`, `tools/capture/capture_tat4d_poly.gd`;
  `tools/checks/tat4d_standalone_check.sh` runs the two new checks too.

## The new check of the core

`godot --headless --audio-driver Dummy --path . --script tools/checks/tat4d_poly_check.gd -- deploy/web/tat4d_packs/polydemo`

```
PASS turns: 2374 checks. 24 turns; 1152 turned ports land where the turned world puts them (864 of them rolled in their face)
PASS addresses: 235 checks. 7 read and written, 13 refused, 18 twins, 192 placed and brought back unchanged
PASS shapes: 131 checks. 6 worlds (I, L, T, S, O and one on two levels), 24 ports, 62 rails; 21 bad worlds turned down, each for its own reason
PASS rails: 292 checks. 1984 points on rails, all inside their cubes and evenly paced; 19 seams crossed without a bend; two one-way shafts
PASS fitting: 443 checks. chain 5 joins of 24 ports (14 capped), 5 faces touching; ring 5 joins of 20 ports (10 capped), 5 faces touching; tower 6 joins of 24 ports (12 capped), 8 faces touching; the tower turned 24 ways is the same map; 3 falls between worlds turned against each other needed a roll; 14 bad maps and joins turned down
PASS routes: 32 checks. 7 rides, none jumping, none turned by a join (chain 240 m through 4, chain 181 m through 4, ring 144 m through 3, ring 56 m through 1, tower 208 m through 4, tower 144 m through 3, tower 72 m through 2); a fall, a join by hand, a loop, and a shut gate held
PASS pack: 210 checks. 58 files, 40204 bytes in all (largest 3029); 57 checked against their hashes; 192 items in full and 48 in previews; 37 bad files, paths and entries refused; the 58 files in deploy/web/tat4d_packs/polydemo are the same bytes
PASS streaming: 22 checks. out and back along chain (240 m each way): 29 fetches (12518 bytes) out, 2 more back (31 from the cache); never more than 2 full cubes and 4 cubes in all; with quick fetching never held at a gate, with slow fetching held 630 ticks and never in a cube that was not full; a small cache let 15 files go; a failing fetch was tried again after [6, 11, 21] ticks; wrong bytes kept the gate shut; a dead link gave up after 5 tries; a late answer woke nothing; one fetch fed two worlds
PASS tat4d_poly_check (3739 checks in 8 parts)
```

Most of the 3739 are the same question asked of every turn, face and lane; the parts that are one question each are
the bad worlds, maps, files and links that must be turned down (21 + 14 + 37) and the streaming cases.

The check found real faults in my first version, fixed before this report: a rider held at a seam was counted as
being in the cube it had not entered; the cube just beyond a gate was left out of "what is ahead", so it was never
fetched and the gate never opened; and a cube wanted as a preview was kept in full while the preview loaded.

## The new check of the view

`godot --headless --audio-driver Dummy --path . --script tools/checks/tat4d_poly_view_check.gd --fixed-fps 60`

```
doors: 17 addresses; ?tat4d=poly opens the polycube demo and nothing else does; ?tat4d=1 and ?viewer are as they were
ride: 240 m, 3 crossings, each port showed the next world first; 37 files fetched (31055 bytes of 40204); never more than 2 worlds built, 2 full cubes, 4 cubes kept, 5 labels; nodes 95 near the start, 98 at most, 85 at the end
looks: one world with every part addressed, the whole map, another map, a map that is not there; a dead link held the rider at the gate and mending let it through
PASS tat4d_poly_view_check (51 checks)
```

It also reads the view's source and fails if the view names the fixtures: worlds must come from a pack.
The 37 files of a whole ride are the catalog, one map, six manifests and 29 cube files; the other 21 files of the pack
(two maps, 19 cube files) were never asked for.

## In a browser: headless Frown

The web export of this branch (the export step of `tools/deploy_web.sh` and its copies, by hand; nothing uploaded;
57 MB: `index.wasm` 39.5 MB, `index.pck` 18.0 MB, without the woods pack and the baked caches a real deploy adds) was
served by a throwaway container on an internal Docker network and opened in headless Frown
(`frown-headless:e359ba2`, 540 x 960, WebGL 2 in software, sound off, a throwaway profile) at
`index.html?tat4d=poly&mode=overview`. The walk is nine steps: wait for the map to open, read `window.tat4d_poly`,
switch to one world, ride until the port is under 22 m ahead, pause, read, go on until one crossing, pause, read.

| Run | Result |
|---|---|
| 1 (first export) | 9 of 9 steps, 145 s. Console: 7 lines, none an error or a warning. |
| 2 (second export: shorter labels, the one-world camera side on) | **0 of 9.** The page never started: `Unhandled promise rejection: CompileError: WebAssembly.Module doesn't parse at byte 5114`. The machine's load was 25 to 29 at the time. |
| 3 (the same files as run 2, served again) | 9 of 9 steps, 201 s. Console: 7 lines, none an error or a warning. |

Run 2's failure is in the engine's own `index.wasm` (the same bytes in all three runs) before any of this branch's
code runs. I do not know its cause; it did not happen again on the same files. It is reported, not explained.

What the server's log shows in run 3: the page asked for `catalog.json`, `maps/chain.json`, the six `habitat.json`
and 12 cube files from `/tat4d_packs/polydemo/`, each once, each answered 200. `grep -a -c piece_k index.pck` is 0:
the worlds are not in the build.

What the page reported (`window.tat4d_poly`, run 3):

| When | Where | Kept | Fetched | Drawn |
|---|---|---|---|---|
| Whole map | not riding yet, `polydemo/i1:0,0,0` | 2 full, 1 preview | 11 files, 20 042 bytes | 68 draw calls, 7208 primitives, 89 nodes |
| Port 12 m ahead, paused | `polydemo/i1:3,0,0`, 52 m ridden; the port shows `t1` live | 2 full, 2 preview; 2 worlds built | 19 files, 22 970 bytes | 33 draw calls, 4412 primitives, 95 nodes |
| Just through, paused | `polydemo/t1:0,0,0`, 73 m, 1 crossing; the next port shows `l1` live | 2 full, 2 preview; worlds `t1`, `l1` (`i1` let go) | 20 files, 23 619 bytes, 1 from the cache | 27 draw calls, 3900 primitives, 96 nodes |

Pictures from run 3 are in `tests/results/2026-12-29/tat4d_poly/`:

- `frown-whole-map.png`: the chain map, six worlds each in its own tint, their rails, a name over each and a line at
  each join ("i1/e both ways t1/w").
- `frown-one-world-addresses.png`: world `i1` from outside: four cubes marked FULL, FULL, PREVIEW and "outline only",
  each port with its address, START and EXIT, and where it leads or why it is capped; seams and junctions named.
  The long piece runs off the right edge of a tall screen, and labels sit on top of each other where parts are close.
- `frown-through-the-portal.png`: riding in `i1`. The green frame is port `i1:3,0,0:px:0,-1`; inside it are the green
  things and the rail of `t1`, which is not in this space at all (it is built 2000 m above). Round the frame there is
  only the pale wall of the cube.
- `frown-after-handover.png`: one crossing later, inside `t1`: the same green things, now around the camera, and the
  next port ahead already showing `l1`.

Also in that folder: `frown-console.txt` (run 3), `frown-console-failed-run.txt` (run 2), `frown-steps.json`, and three
pictures from Xvfb: the ring map, the tower map, and a ride on a slow link with the cubes ahead still "loading".

The plain address (`index.html`, no `?tat4d=`) was opened the same way afterwards, to see that it is still the game.
It was **not seen to finish**: after 450 s the picture was the game's own loading page ("Finding the sun...", the bar
about three quarters along), and the walk ran out of time at 534 s. This export has none of the baked caches or the
woods pack a real deploy makes first, the drawing was in software and the machine's load was 15 to 23, so this does
not show a fault and does not show there is none. What it does show: the server's log for that visit has seven
requests (the page, its icon, the engine, the pack of the game, two sound worklets) and none for `tat4d_packs/`, so
the plain game fetches nothing of the demo. `?tat4d=1` (the two rooms) was not reached in that walk. That the plain
address still opens the title scene is checked headless (`doors`, above), not in a browser.

Not done in the browser: the whole ride (one crossing of three), the other two maps, the slow link and the broken
link (those are in the headless check and the Xvfb pictures), and any touch.

## Weight

Counted by the engine (`Performance` monitors), in the browser above and under Xvfb with Mesa llvmpipe at 720 x 1280:

| Picture | Where | Draw calls | Primitives | Nodes |
|---|---|---|---|---|
| Whole map, chain (6 worlds) | browser | 68 | 7208 | 89 |
| Port ahead, live | browser | 33 | 4412 | 95 |
| Just through | browser | 27 | 3900 | 96 |
| Whole map, ring (5 worlds) | Xvfb | 61 | 6384 | 82 |
| Whole map, tower (6 worlds) | Xvfb | 70 | 7362 | 90 |
| One world, every label | Xvfb | 54 | 5556 | 105 |
| Riding (six pictures) | Xvfb | 26 to 34 | 3354 to 4970 | 95 to 96 |

- A world is 5 things to draw however many cubes it has (glass, floors, edges, rails, port frames), plus 3 once
  things stand in it. The rest of a frame is labels, the one live view (which draws the far world again) and the readout.
- Nodes stayed at 85 to 98 through a whole ride and did not grow with crossings or with opening maps again and again.
- Frames per second were 2 to 4 in the browser and 6 to 16 under Xvfb, **in software, on a machine whose load was
  15 to 29**. That says nothing about a real graphics card or a phone, where it has not been run. No frame times were measured.
- The pack: 40 204 bytes in all; a whole ride through four worlds fetched 31 055.

## The existing checks

Every `tools/checks/*_check.gd` (31: the 29 of `tat4d-view` and the two new ones), one at a time, headless,
`--fixed-fps 60`, 600 s each, then the two shell checks. Exit codes as they came:

```
collect_check                    ok    147s
collision_check                  ok    206s
den_check                        ok    264s
descriptions_check               ok    72s
determinism_check                ok    12s
foliage_bake_check               FAIL (exit 1)  17s
fps_check                        ok    18s
game_check                       ok    322s
grab_check                       ok    268s
habitat_check                    ok    546s
habitat_input_check              ok    476s
hide_check                       ok    192s
life_check                       ok    375s
motion_check                     ok    200s
nursery_check                    ok    204s
perch_check                      ok    170s
pet_parity_check                 ok    179s
rotation_check                   ok    7s
skybox_check                     ok    179s
sky_clip_check                   ok    174s
story_check                      ok    213s
stuck_check                      ok    218s
tat4d_check                      ok    1s
tat4d_phase_a_check              ok    36s
tat4d_poly_check                 ok    6s
tat4d_poly_view_check            ok    12s
tat4d_view_check                 ok    2s
woods_check                      ok    199s
woods_clip_check                 FAIL (exit 1)  178s
world_editor_check               FAIL (exit 124)  600s
yard_check                       ok    156s
tat4d_standalone_check.sh        FAIL (exit 1)  
tat4d_independence_check.sh      ok    
```

29 of 33 passed. Failed: `foliage_bake_check`, `woods_clip_check`, `world_editor_check`, `tat4d_standalone_check.sh`.

- `foliage_bake_check`, `woods_clip_check` and `world_editor_check` fail as they did on `tat4d-view`, with the same
  output as REPORT-TAT4D-03 recorded: "cannot load res://assets/baked/garden.res" (no bake cache in a fresh
  checkout); "3 solid hits, 9 leafy hits"; a script error at `world_editor_check.gd:70`, then the time limit (exit
  124). This branch does not touch them.
- `collision_check` and `life_check`, which have been unsteady before, passed this time.
- `tat4d_standalone_check.sh` **failed in that run**, in the new view check: "button overview is missing, small or
  off the screen" and the same for the other six buttons (7 of 33). In the empty project a headless run has a very
  small window (the buttons were stacked in one column running off the top), where the game's project gives a 1080 x 1920 one. The fault was in
  the sandbox, not the view: the script now gives its empty project a screen size and stretch as a host would. Run
  again after that change, it passed: `PASS tat4d standalone (28 scripts, none of the game's)`, with
  `tat4d_poly_check` at 3738 checks (one fewer: there is no pack on disk to compare with) and
  `tat4d_poly_view_check` at 33 (the 18 about the game's addresses do not apply). The view has not been tried on a
  wide or very small screen.
- The whole list was run once, while the machine was busy with other work (load 11 to 29).


## What of the first pass was kept

Kept and used unchanged: the frame maths, shapes, sockets, the graph, the portal view and its shader, the two rooms
and `?tat4d=1`, and all three earlier checks. Changed: `side_door.gd` (one more address). Not used by the demo:
`T4DWorld` (it keeps whole habitats and has no budget; `T4DResidency` keeps cubes) and `T4DProbe`. Nothing was
removed. The table is in `docs/TAT4D-POLYCUBE.md`, section 9.

## Not built, and what is only as good as a prototype

- Nobody walks in these worlds: the cubes have no floors or walls to stand on, and the only traveller is on a rail.
- One live view; no cubemaps; a port seen through a port is a plain surface; no clip plane at a port.
- The catalog is not signed and files are named by path. The cache is in memory only.
- Cube contents are boxes, pillars and balls. No real piece of the game has been put in a cube.
- Tumbled worlds (up no longer up) pass the arithmetic and have no gravity rule.
- The view's labels overlap, and a long world does not fit a tall screen side on.
- No editor tool: fixtures are written as tables in a script.

## Rollback

`git revert` the branch's commits. Outside the addon, the checks and the docs it touches four files:
`scripts/garden/side_door.gd` (answers the same for every address but `?tat4d=poly`), `tools/deploy_web.sh` (two
lines that copy the pack), `export_presets.cfg` (one more excluded file in three presets) and
`tools/checks/tat4d_standalone_check.sh`.
