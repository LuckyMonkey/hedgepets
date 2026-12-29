# REPORT-TAT4D-01

Status: incomplete. The Phase A gate has not been achieved and must not be treated as passed.

Baseline: e7088c7 on tat4d-runbook, Godot 4.7.2, GL Compatibility, headless. `docs/TAT4D_STATUS.md` records the baseline gap map. The graph fix makes `join_both` undo its first edge when the second join fails; its new assertion is in `tools/checks/tat4d_check.gd`. The independence check scans the addon for `scripts/` and selected game class names; this is a textual check, not a proof of all possible dependencies.

The requested standalone fixture and `tat4d_phase_a_check.gd` are not delivered. A preliminary fixture was run and then removed because it did not prove the physical seam and safe refusal. Typed addresses, crossing transactions, collision-ready verification and debug trace are not implemented. The existing world uses node existence as readiness; it cannot guarantee collision is present. Its `travel` result leaves application of a mapping or fallback to the host. No before/after visual capture or interactive tasting was performed.

## Review

- High, existing: `addons/tat4d/runtime/t4d_world.gd:33` treats a built node as ready, without proving active collision. A not-ready or collision-disabled destination can be entered. Not fixed.
- Medium, existing: `addons/tat4d/runtime/t4d_world.gd:123` does not provide a transaction, canonical checkpoint, or fallback; callers own movement and recovery. Not fixed.
- Fixed: `addons/tat4d/core/t4d_graph.gd:55` previously left the first directed edge after the reverse join failed. The added check asserts the edge is absent after such a failure. With the baseline graph temporarily restored, the new assertion failed with exit 1; the committed fix was then restored.
- Low, limitation: the independence scan checks selected names and paths only; aliases or other game classes could escape it.

The changes do not touch game scene, art, sound, save formats, seeded random streams or rendering. Headless checks cannot establish appearance, actual GPU performance, the feel of a seam, or iPhone behavior. No network, deployment or push was performed.

## Verification

The exact common command prefix below is used verbatim in the table, with the listed suffix appended. All tests ran sequentially. Exit 124 means the `timeout` limit expired, not an assertion failure. Last output lines are quoted from captured logs.

```sh
env HOME="$PWD/.job/home" XDG_DATA_HOME="$PWD/.job/data" XDG_CONFIG_HOME="$PWD/.job/config" XDG_CACHE_HOME="$PWD/.job/cache" HEDGEPETS_FRESH=1 nice -n 15 ./godot-bin --headless --audio-driver Dummy --path .
```

| Command (prefix above) | Exit | Last output lines |
|---|---:|---|
| `timeout 600s` prefix `--editor --quit` | 0 |    at: _inet_open (drivers/unix/net_socket_unix.cpp:288) / ERROR: Condition "err != OK" is true. Returning: ERR_CANT_CREATE /    at: listen (core/io/tcp_server.cpp:56) |
| `timeout 600s` prefix `--editor --quit` | 0 |    at: _inet_open (drivers/unix/net_socket_unix.cpp:288) / ERROR: Condition "err != OK" is true. Returning: ERR_CANT_CREATE /    at: listen (core/io/tcp_server.cpp:56) |
| `timeout 300s` prefix `res://addons/tat4d/examples/two_rooms/two_rooms.tscn --fixed-fps 60 --quit-after 600` | 0 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org |
| `timeout 600s` prefix `--script tools/checks/tat4d_check.gd --fixed-fps 60` (run 1) | 0 | shapes: bad ones turned down / joins: a loop, a shut door, bad joins turned down / travel: 100 crossings, 2 habitats kept, one fall / PASS tat4d_check |
| `timeout 180s` prefix `--script tools/checks/tat4d_check.gd --fixed-fps 60` (run 2) | 0 | shapes: bad ones turned down / joins: a loop, a shut door, bad joins turned down / travel: 100 crossings, 2 habitats kept, one fall / PASS tat4d_check |
| `timeout 180s` prefix `--script tools/checks/habitat_check.gd --fixed-fps 60` (run 2) | 0 | WARNING: 20 ObjectDB instances were leaked at exit (run with '--verbose' for details). /    at: cleanup (core/object/object.cpp:2536) / ERROR: 10 resources still in use at exit (run with --verbose for details). /    at: clear (core/io/resource.cpp:822) |
| `timeout 180s` prefix `--script tools/checks/habitat_input_check.gd --fixed-fps 60` (run 2) | 0 | WARNING: 16 ObjectDB instances were leaked at exit (run with '--verbose' for details). /    at: cleanup (core/object/object.cpp:2536) / ERROR: 8 resources still in use at exit (run with --verbose for details). /    at: clear (core/io/resource.cpp:822) |
| `timeout 180s` prefix `--script tools/checks/den_check.gd --fixed-fps 60` (run 2) | 0 | WARNING: 4 ObjectDB instances were leaked at exit (run with '--verbose' for details). /    at: cleanup (core/object/object.cpp:2536) / ERROR: 2 resources still in use at exit (run with --verbose for details). /    at: clear (core/io/resource.cpp:822) |
| `timeout 180s` prefix `--script tools/checks/woods_check.gd --fixed-fps 60` (run 2) | 124 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org |
| `timeout 180s` prefix `--script tools/checks/game_check.gd --fixed-fps 60` (run 2) | 124 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org |
| `timeout 180s` prefix `--script tools/checks/nursery_check.gd --fixed-fps 60` (run 2) | 124 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org /  / seedlings of CcTt x CcTt: pale 0.254 short 0.248 both 0.064 / lines: 132, ids unique, conditions known, no names |
| `timeout 180s` prefix `--script tools/checks/descriptions_check.gd --fixed-fps 60` (run 2) | 0 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org /  / PASS: garden descriptions |
| `timeout 180s` prefix `--script tools/checks/story_check.gd --fixed-fps 60` (run 2) | 124 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org |
| `timeout 180s` prefix `--script tools/checks/hide_check.gd --fixed-fps 60` (run 2) | 124 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org |
| `timeout 180s` prefix `--script tools/checks/grab_check.gd --fixed-fps 60` (run 2) | 124 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org |
| `timeout 180s` prefix `--script tools/checks/determinism_check.gd --fixed-fps 60` (run 2) | 0 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org /  / deterministic: true (371 leaves) \| another seed differs: true |
| `timeout 180s` prefix `--script tools/checks/life_check.gd --fixed-fps 60` (run 2) | 124 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org |
| `timeout 180s` prefix `--script tools/checks/life_check.gd --fixed-fps 60` (run 3) | 124 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org |
| `timeout 180s` prefix `--script tools/checks/life_check.gd --fixed-fps 60` (run 4) | 124 | Godot Engine v4.7.2.stable.official.ed1daf0bf - https://godotengine.org /  / HedgePets: garden ready in 155882 ms at (0, 0) { "_build_world": 1412, "_build_ground": 1273, "_build_backdrop": 145299, "_build_props": 1006, "_build_grass": 3056, "_spawn_pets": 34, "_leaf_litter": 135, "_build_ambience": 22, "_build_sun": 3, "_build_sounds": 10, "_build_tilt_shift": 16, "_start_game": 3616 } (cache 157 hits, 1926 misses) |
| `timeout 180s` prefix `--script tools/checks/tat4d_check.gd --fixed-fps 60` with baseline graph temporarily restored | 1 | shapes: bad ones turned down / FAIL: a failed two-way join left a one-way edge / joins: a loop, a shut door, bad joins turned down / travel: 100 crossings, 2 habitats kept, one fall / 1 failed |

The preliminary `habitat_check` run was interrupted manually before a result; its last line was the engine banner. The fixture invocation above ran the subsequently removed preliminary sketch; exit 0 establishes only that it launched and exited, not that Phase A passed. Both editor imports returned 0 but logged TCP listener errors under the network restriction.

Other checks: `./tools/checks/tat4d_independence_check.sh` exited 0 (`PASS tat4d independence (checked scripts/ and selected game classes)`); `git diff --check` exited 0 with no output.

## Next smallest slice

Define an explicit readiness contract for analytic and physics-backed hosts, then build and verify a standalone two-room fixture that refuses an unavailable destination while preserving the source. Follow with the crossing transaction and canonical address, then repeat the physics and integration checks and obtain visual and device evidence.

## Rollback

Revert commits `d0a6825`, `c8b6f85`, `4aca2c7`, and this report commit as appropriate. These changes do not migrate or delete saves. No PR or deployment was made.
