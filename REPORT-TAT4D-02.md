# REPORT-TAT4D-02

Status: the Phase A gate is met as far as a headless machine can meet it. What needs eyes or hands (screenshots, playing
the fixture, judging the seam) is **not met** and is listed under "Still open". One existing check, `collision_check`,
passed in the baseline run and failed in the final run; it fails on the baseline commit too (see "Baseline and final").
Nothing here was pushed, merged or deployed.

Branch `tat4d-runbook`, on top of `56d26c1` (REPORT-TAT4D-01). Godot 4.7.2 stable, headless, GL Compatibility project,
the project's default 3D physics. All runs on the fridge, `nice -n 15`, one Godot process at a time.

Note for whoever decides about PR #2: this branch is built on the PR's head (`pr2` = `e7088c7`), because `addons/tat4d`
exists only there, not on `origin/main`. `pr2` itself is untouched.

## What Phase A requires

The runbook, section 14, Phase A, definition of done:

> walk/reverse 100 times between two different room materials without duplicate traveler, velocity flip error, missing
> collision or permanently increasing node count. Verify arbitrary rotation and floor→ceiling fixture with current portal
> disabled. Add README, reference screenshots/traces and test logs. Do not add backend services before passing.

Section 17.1 adds: "Provide a disabled/not-ready destination test and a floor-to-ceiling test. Add pure transform tests
and a reproducible 100-crossing trace", and section 4.4 says what ready has to mean: "Destination readiness must include
active colliders [...] loaded assets alone are not enough."

## What was built

Addon (one existing code file touched, `addons/tat4d/runtime/t4d_world.gd`, +36/-7; nothing under `scripts/`):

- **The rule for ready** (`T4DWorld.why_not_ready`, `ready_check`). A habitat is ready when it is built, in the tree, and
  the host's optional `ready_check(habitat, node) -> String` returns `""`. `is_ready_for`, `is_passable`, `beyond` and
  `travel` all go by it; `refused` now carries the real reason. With no `ready_check` the rule is what it was (built),
  so the game, which moves by shapes and has no colliders, behaves as before.
- `T4DProbe.ground_under` (`runtime/t4d_probe.gd`): a ray for the habitat's own colliders under a point, for hosts with
  physics bodies to build their `ready_check` from.
- `T4DAddress` (`core/t4d_address.gd`) with `T4DWorld.address_of` / `placed`: world, habitat, pose in the habitat's space.
- Each crossing is stamped with its `epoch` (the count of crossings), in `came` and in what `travel` returns.

Fixture (`addons/tat4d/examples/two_rooms/`, no game code, no art): two 10 m cubes around the same origin in two colours
(amber, teal). Amber's east door joins teal's south door both ways (a quarter turn); a hole in amber's floor comes out of
teal's ceiling, one way. The traveller is a `CharacterBody3D`. Every opening has a short sleeve outside it and a gate that
is shut unless `is_passable`; if the world refuses a crossing anyway the traveller is put back where it last stood. It
runs as a scene with keys and a label (address, crossings, each opening open or shut and why).

Checks:

- `tools/checks/tat4d_phase_a_check.gd`: the gate (below).
- `tools/checks/tat4d_standalone_check.sh`: copies `addons/tat4d` and its two checks into an empty project and runs them.
- `tools/checks/tat4d_independence_check.sh`: fixed, see the review.

## Review of the four earlier commits

- `d0a6825` (gap map): a fair map; the line references I followed were right. No change.
- `c8b6f85` (`join_both` rollback): correct and minimal. I walked the cases (first join fails: nothing to undo; second
  fails: only the edge just made is erased; an opening joined to itself: undone). Its assertion does exercise the path
  (`d/e` is free, `a/w` is taken). No change.
- `4aca2c7` (independence scan): **did not work on the fridge**. It calls `rg`, which isn't installed here, so it exited
  127 with "FAIL ... rg exited 127". REPORT-TAT4D-01's "exited 0, PASS" was true only where it was written. Fixed in
  `32c1aab` (GNU `grep -rnE`, same pattern). It is still only a text scan; the standalone check is the real proof.
- `56d26c1` (report): honest that the gate was open, and its main finding was right (built counted as ready, with no
  proof of colliders): with that rule put back, the fixture's traveller is carried into a room with no floor and is
  found at y = -25 (see "Can the check fail?"). One thing it got wrong: the game checks did not time out because the
  fridge was busy. This worktree has no bake cache (`assets/baked/garden.res` is git-ignored), so every game check
  builds the garden from nothing, 80 to 210 s here; its 180 s limit was simply too short. With 600 s they all finish.

## Gate, item by item

Commands are exactly as run from the top of the repository, behind this prefix (a private HOME so no save is touched):

```sh
env HOME="$PWD/.job/home" XDG_DATA_HOME="$PWD/.job/data" XDG_CONFIG_HOME="$PWD/.job/config" XDG_CACHE_HOME="$PWD/.job/cache" HEDGEPETS_FRESH=1 PULSE_SERVER=none
```

### The Phase A check (fixture, 100 crossings, refusals, fall)

```
$ nice -n 15 ./godot-bin --headless --audio-driver Dummy --path . --script tools/checks/tat4d_phase_a_check.gd --fixed-fps 60 -- tests/results/2026-12-28/tat4d_phase_a_trace.jsonl
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

refusals: not built, built hollow, a gate left open (turned back once); ready 0 ticks after its colliders came on
crossings: 100 walked there and back (slowest 3.95 m/s), 1 traveller, 2 rooms, 97 nodes after 2 and 97 after 100, 17726 ticks
fall: through the floor at -5.06 m/s, out of the ceiling at -5.06, landed 54 ticks later at -13.72; home by the door
apart: tat4d://two_rooms/amber/5.00,0.60,5.00 and tat4d://two_rooms/teal/5.00,0.60,5.00 are 400 m apart in the scene; 263 rays, none found the other room
trace: 104 lines in tests/results/2026-12-28/tat4d_phase_a_trace.jsonl
PASS tat4d_phase_a_check
exit 0
```

What each line stands for (every claim is an assertion in the check; any failure prints `FAIL:` and exits 1):

| Gate item | Result | Where |
|---|---|---|
| Standalone two-room fixture, two materials, same local coordinates | met | `apart:` line: the same address in both rooms, 400 m apart in the scene; 263 rays inside the rooms never find the other room's colliders |
| 100 walked crossings there and back | met | `crossings:` line. Each one is walked from the middle of the room (about 180 physics ticks), a little to one side or the other |
| ...without duplicate traveller | met | exactly one `CharacterBody3D` in the tree after every crossing; `world.active`, the note's from/to and the epoch agree; asking again with the same move does nothing |
| ...without velocity flip error | met | after every crossing, place and velocity in the destination opening's frame equal (-x, y, -z) of those in the source opening's frame, to 2 mm; speed kept to 0.5 mm/s; outward before, inward after |
| ...without missing collision | met | after every crossing `T4DProbe.ground_under` finds the destination's own floor 0.6 m under the traveller, and 20 ticks later it is `is_on_floor()` inside the room |
| ...without growing node count | met, weakly | 97 nodes after crossing 2 and after crossing 100. With two rooms nothing is ever let go, so this does not exercise eviction (that is Phase C, S03) |
| Refusal: destination not ready, no partial state, traveller stays | met | `refusals:` line: teal not built; teal built and in the tree with no colliders; and the host's gate left open, where the world refuses once with "no floor" and the traveller is put back, still, where it last stood. After each: `active` amber, 0 crossings, `came` empty, same rooms built, one traveller on amber's floor |
| Readiness contract implemented and tested | met | the "built hollow" case is a room the old rule called ready. Ready follows 0 ticks after its colliders come on, and the same walk then crosses |
| Floor to ceiling | met | `fall:` line: falling speed unchanged through the hole (-5.06 m/s), keeps accelerating under the destination's gravity (-13.72 m/s at landing), lands on teal's floor, the way in is one way, and it walks home |
| Arbitrary rotation | met in the maths, partly in the fixture | `tat4d_check` (below) does 200 random rigid joins; the fixture's physical joins are one quarter turn and one floor-to-ceiling. No physical door at an odd angle |
| Portal disabled | met | the fixture has no portal view at all |
| Reproducible trace | met | `tests/results/2026-12-28/tat4d_phase_a_trace.jsonl`, 104 lines (1 turned back, 103 crossings). The standalone run of the same check gave the same ticks and speeds |
| README | met | `addons/tat4d/README.md`: Ready, Two rooms, Checks |
| Test logs | met | this report; raw logs are in `.job/claude/` in the worktree (not committed) |
| Reference screenshots | **not met** | the fridge has no display or Xvfb and I was told to run no browser. Nobody has seen the fixture drawn |
| No backend services | met | none added |

### The addon on its own (runbook H01, review question 6)

```
$ GODOT=./godot-bin nice -n 15 tools/checks/tat4d_standalone_check.sh
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

maths: 200 random joins, there and back, floor to ceiling
shapes: bad ones turned down
joins: a loop, a shut door, bad joins turned down
travel: 100 crossings, 2 habitats kept, one fall
PASS tat4d_check
Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org

refusals: not built, built hollow, a gate left open (turned back once); ready 0 ticks after its colliders came on
crossings: 100 walked there and back (slowest 3.95 m/s), 1 traveller, 2 rooms, 96 nodes after 2 and 96 after 100, 17726 ticks
fall: through the floor at -5.06 m/s, out of the ceiling at -5.06, landed 54 ticks later at -13.72; home by the door
apart: tat4d://two_rooms/amber/5.00,0.60,5.00 and tat4d://two_rooms/teal/5.00,0.60,5.00 are 400 m apart in the scene; 263 rays, none found the other room
PASS tat4d_phase_a_check
PASS tat4d standalone (12 scripts, none of the game's)
exit 0
```

```
$ tools/checks/tat4d_independence_check.sh
PASS tat4d independence (checked scripts/ and selected game classes)
exit 0
```

### Can the check fail?

A check that has only ever passed proves little, so I broke things on purpose in a scratch copy (never in the repository)
and ran the same check. Every one failed (output cut to the first 8 lines and 230 columns by my wrapper; the `rc=141`
under M4 is that cut closing the pipe, not the check's own exit):

```
=== M1 old rule: built is ready
FAIL: a room with no colliders: 
FAIL: walked at a hollow room's door and didn't stop at it
FAIL: hollow: the world moved on
FAIL: hollow: the door was open
FAIL: hollow: the traveller isn't standing in amber ((11.32568, -25.34066, 4.960529))
FAIL: walked into a hollow room
FAIL: turned down [], noted 1 times
FAIL: it wasn't past the door when it was turned back
rc=1
=== M2 velocity not carried
refusals: not built, built hollow, a gate left open (turned back once); ready 0 ticks after its colliders came on
FAIL: crossing 0: velocity (0.608231, 0.0, 3.953486) became (3.953486, 0.0, -0.608231)
FAIL: crossing 0: going out at 3.95 wasn't coming in (-0.61)
FAIL: crossing 1: velocity (-0.35297, 0.0, 3.984396) became (-3.984396, 0.0, -0.35297)
FAIL: crossing 1: going out at 3.98 wasn't coming in (-0.35)
FAIL: crossing 2: velocity (0.037902, 0.0, 3.99982) became (3.99982, 0.0, -0.037902)
FAIL: crossing 2: going out at 4.00 wasn't coming in (-0.04)
FAIL: crossing 3: velocity (0.282024, 0.0, 3.990046) became (-3.990046, 0.0, 0.282024)
rc=1
=== M3 never put back
FAIL: walked into a hollow room
FAIL: turned down ["no floor"], noted 0 times
FAIL: it was put back still moving
FAIL: turned back: the traveller isn't standing in amber ((11.59463, 0.600343, 5.0))
refusals: not built, built hollow, a gate left open (turned back once); ready 0 ticks after its colliders came on
crossings: 100 walked there and back (slowest 3.95 m/s), 1 traveller, 2 rooms, 96 nodes after 2 and 96 after 100, 17726 ticks
fall: through the floor at -5.06 m/s, out of the ceiling at -5.06, landed 54 ticks later at -13.72; home by the door
apart: tat4d://two_rooms/amber/5.00,0.60,5.00 and tat4d://two_rooms/teal/5.00,0.60,5.00 are 400 m apart in the scene; 263 rays, none found the other room
rc=1
=== M4 no half turn
refusals: not built, built hollow, a gate left open (turned back once); ready 0 ticks after its colliders came on
FAIL: crossing 0: left at (0.897136, -1.399186, 0.831389), arrived at (0.897125, -1.399186, 0.831389)
FAIL: crossing 0: velocity (0.608231, 0.0, 3.953486) became (0.608231, 0.0, 3.953486)
FAIL: crossing 0: going out at 3.95 wasn't coming in (3.95)
FAIL: crossing 0: not standing in teal afterwards ((6.014099, 0.600839, 11.59155))
FAIL: crossing 1: left at (-0.456268, -1.399176, 0.832523), arrived at (-0.456268, -1.399176, 0.832523)
FAIL: crossing 1: velocity (-0.261541, 0.0, 3.991441) became (-0.261541, 0.0, 3.991441)
FAIL: crossing 1: going out at 3.99 wasn't coming in (3.99)
rc=141
=== M5 gates never shut
FAIL: walked at a shut door and didn't stop at it ((9.566662, 0.599387, 5.0))
FAIL: not built: the door was open
FAIL: on the plugged hole: the door was open
FAIL: on the plugged hole: the traveller isn't standing in amber ((3.27616, 0.531708, 2.505959))
FAIL: the gates held, but the world was asked all the same
FAIL: walked at a hollow room's door and didn't stop at it
FAIL: hollow: the door was open
FAIL: the gate held, but the world was asked all the same
rc=1
```

## Baseline and final check results

Every `tools/checks/*_check.gd`, in turn, 600 s limit each, with the prefix above and
`nice -n 15 ./godot-bin --headless --audio-driver Dummy --path . --script tools/checks/<name>.gd --fixed-fps 60`.
Exit 124 is the time limit. Baseline is `56d26c1` before any change of mine; final is the code of `5fc02cb` (the commits
after it add only this report and the trace). The runner is `.job/run_checks.sh` in the worktree (not committed).

| Check | Baseline exit | time | Final exit | time | |
|---|---:|---:|---:|---:|---|
| `collect_check` | 0 | 115s | 0 | 114s |  |
| `collision_check` | 0 | 196s | 1 | 139s | **see below** |
| `den_check` | 0 | 128s | 0 | 113s |  |
| `descriptions_check` | 0 | 1s | 0 | 1s |  |
| `determinism_check` | 0 | 1s | 0 | 2s |  |
| `foliage_bake_check` | 1 | 4s | 1 | 4s | same failure |
| `fps_check` | 0 | 9s | 0 | 8s |  |
| `game_check` | 0 | 98s | 0 | 79s |  |
| `grab_check` | 0 | 106s | 0 | 78s |  |
| `habitat_check` | 0 | 186s | 0 | 113s |  |
| `habitat_input_check` | 0 | 150s | 0 | 107s |  |
| `hide_check` | 0 | 156s | 0 | 78s |  |
| `life_check` | 1 | 166s | 0 | 164s | passed this time |
| `motion_check` | 0 | 124s | 0 | 78s |  |
| `nursery_check` | 0 | 148s | 0 | 79s |  |
| `perch_check` | 0 | 185s | 0 | 73s |  |
| `pet_parity_check` | 0 | 170s | 0 | 66s |  |
| `rotation_check` | 0 | 38s | 0 | 2s |  |
| `sky_clip_check` | 0 | 98s | 0 | 81s |  |
| `skybox_check` | 0 | 148s | 0 | 79s |  |
| `story_check` | 0 | 79s | 0 | 87s |  |
| `stuck_check` | 0 | 120s | 0 | 173s |  |
| `tat4d_check` | 0 | 2s | 0 | 1s |  |
| `tat4d_phase_a_check` | new | - | 0 | 34s | new |
| `woods_check` | 0 | 149s | 0 | 164s |  |
| `woods_clip_check` | 1 | 117s | 1 | 157s | same failure |
| `world_editor_check` | 124 | 600s | 124 | 600s | same failure |
| `yard_check` | 0 | 211s | 0 | 92s |  |

Exit 0: 23 of 27 before, 24 of 28 after.

**`collision_check` went from pass to fail, and it is not this work.** It is the garden only (a dozen pets roam for 40 s;
no habitat is built, `hedgepets/woods_prebuild` is off, nothing of `addons/tat4d` runs) and `docs/OPERATIONS.md` already
calls it borderline. It fails when more than 180 frames have a pet inside something. I ran it again both ways, switching
this worktree between the baseline commit and the branch tip (re-importing each time):

| Code | When | Frames over (limit 180) | Worst | Exit |
|---|---|---:|---|---:|
| baseline `56d26c1` | 21:16 (baseline suite) | 162 | Russet at (-3.6, -7.6) | 0 |
| tip | 22:16 (final suite) | 194 | Gerald at (-7.4, -8.8) | 1 |
| tip | 23:00 | 219 | Gerald at (-7.4, -8.8) | 1 |
| tip | 23:06 | 245 | Bramble at (-7.4, -8.8) | 1 |
| tip | 23:13 | 222 | Bramble at (-7.4, -8.8) | 1 |
| baseline `56d26c1` | 23:18 | 52 | Gerald at (-12.3, 4.9) | 0 |
| baseline `56d26c1` | 23:25 | 64 | Juneberry at (-12.3, 4.9) | 0 |
| tip | 23:31 | 71 | Russet at (5.2, 7.0) | 0 |
| baseline `56d26c1` | 23:34 | 241 | Bramble at (-7.4, -8.8) | 1 |
| tip | 23:37 | 266 | Mulberry at (-7.4, -8.8) | 1 |
| baseline `56d26c1` | 23:41 | 77 | Pocket at (-12.3, 4.9) | 0 |

So the baseline commit fails it too (1 of 5) and the tip passes it too (1 of 6): the check is not steady on either. The
bad runs all have pets stuck in the same thing at (-7.4, -8.8). The garden's play uses Godot's unseeded random numbers
(`randf_range` in `garden_grab.gd`, for one), so two runs of the same code differ. To be plain about what I do not
know: the tip failed more often in these eleven runs than the baseline did, I found no way the change could reach this
check, and I did not find what decides a bad run. Eleven runs do not settle it. It needs its own look, apart from t@4D.

Not caused by this work (same before and after):

- `foliage_bake_check`: `FAIL cannot load res://assets/baked/garden.res` (the bake cache is not in a fresh checkout).
- `life_check`: listed as flaky in `docs/OPERATIONS.md`. It failed before ("watering Gerald didn't make him shake") and passed after; neither says anything about this work.
- `woods_clip_check`: exits 1 with "3 solid hits, 9 leafy hits".
- `world_editor_check`: a script error at `world_editor_check.gd:70` ("Invalid access to property or key 'node'"), after
  which it never quits and runs into the limit.

## Still open

- **Nobody has looked at it.** No screenshots, no play. The fixture's camera, label and keys have run only headless,
  where nothing is drawn and no key is pressed. The runbook's "taste the seam by playing" is not done.
- In the fixture a crossing is a cut: with no portal view you walk into the end of the sleeve and are then in the other
  room. And a sleeve stands where `T4DPortalView.CLEAR` wants nothing, so sleeve and live view can't be used together yet.
  That has to be settled before Phase B.
- Gates and putting the traveller back are the fixture's (the host's) work. The addon still has no traveller adapter
  (runbook 2.4), no transaction object or lasting checkpoint (4.4): a crossing is one synchronous call with an epoch.
- Edges are still dictionaries; there are no JSON schemas (a Phase A task, not in its definition of done).
- `ready_check` is asked every time, not remembered: the fixture casts a few rays per opening per tick. Fine for two rooms.
- No sandbox project of its own in the tree (runbook 2.2 wants `tat4d/project.godot`); the standalone check makes an
  empty project in a temp folder each time instead.
- Fast crossings are covered by the maths check (a 40 m step) but the physics body here never goes faster than 5 m/s
  through an opening.
- `docs/TAT4D_STATUS.md` is left as the baseline map it says it is.

## Questions for the owner

1. The game moves by shapes, so for it "built" stays "ready". Is that what you want for HedgePets, or should the block
   and ball woods get a `ready_check` of their own (for example: its ground can be found)?
2. The runbook wants t@4D as a project of its own beside HedgePets. Today the addon lives inside PR #2. Split it out
   now, or after that PR is decided?
3. Sleeve or clear space outside an opening (see above): which should the standard collar be?
4. Screenshots and a first play of the fixture need a machine with a screen. Who does that: you on the laptop, or should
   a capture script be written for the next time a display is available?

## Rollback

`git revert` the commits listed below; none of them touches a scene, a save, art, sound or a seed. `32c1aab` can stay.

## Commits

```
32c1aab fix(checks): the independence scan uses grep, not rg
c60abc3 feat(tat4d): a rule for ready, addresses, and a ground probe
5fc02cb test(tat4d): two-room physics fixture and the Phase A check
(next)  docs: report Phase A and keep its trace   <- this file and tests/results/2026-12-28/tat4d_phase_a_trace.jsonl
```
