extends SceneTree

## Phase A of the t@4D runbook, on the addon's own two-room fixture (addons/tat4d/examples/two_rooms) and nothing of the
## game: a physics body walks between two rooms that share the same coordinates. A crossing into a room that isn't
## ready is turned down and leaves everything as it was (not built; built with no colliders; a gate left open by
## mistake). Then a hundred crossings there and back with everything looked at after each, a fall through the floor that
## comes out of the other room's ceiling, and the two rooms never touching.
##   godot --headless --audio-driver Dummy --path . --script tools/checks/tat4d_phase_a_check.gd --fixed-fps 60 [-- trace.jsonl]

const FIXTURE := "res://addons/tat4d/examples/two_rooms/two_rooms.tscn"
const MIDDLE := Vector3(5, 0.6, 5)
const BEYOND := {"amber": Vector3(11.5, 0.6, 5), "teal": Vector3(5, 0.6, 11.5)}      # out through each room's door
const DOOR := {"amber": "east", "teal": "south"}
const NEAR := 0.002

var _failed := 0
var _trace := []


func _init() -> void:
	call_deferred("_run")


func _want(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("FAIL: ", what)


func _run() -> void:
	await _refusals()
	var place: Node3D = await _start({}, {})
	if await _hundred(place):
		await _fall(place)
		_apart(place)
	_trace.append_array(place.trace)
	_write_trace()
	place.queue_free()
	await _ticks(3)
	await _fast()
	print("PASS tat4d_phase_a_check" if _failed == 0 else "%d failed" % _failed)
	quit(1 if _failed > 0 else 0)


func _start(slow: Dictionary, hollow: Dictionary) -> Node3D:
	var place: Node3D = (load(FIXTURE) as PackedScene).instantiate()
	place.slow = slow
	place.hollow = hollow
	root.add_child(place)
	if not place.is_open:
		await place.opened
	return place


func _ticks(n: int) -> void:
	for k in range(n):
		await physics_frame


func _at(place: Node3D) -> Vector3:
	return place.here().pose.origin


func _travellers() -> int:
	return root.find_children("*", "CharacterBody3D", true, false).size()


## Walk toward a point in the room you're in: "crossed", "turned back", "there", or "stuck" after `most` ticks.
func _walk(place: Node3D, to: Vector3, most: int) -> String:
	var crossings: int = place.world.crossings
	var notes: int = place.trace.size()
	place.steer = to
	for k in range(most):
		await physics_frame
		if place.world.crossings != crossings:
			return "crossed"
		if place.trace.size() != notes:
			return "turned back"
		var gap: Vector3 = _at(place) - place.steer
		if Vector2(gap.x, gap.z).length() < 0.2:
			return "there"
	return "stuck"


## Still in amber, nothing crossed, nothing half done, standing on its floor inside it.
func _still_home(place: Node3D, when: String) -> void:
	var w: T4DWorld = place.world
	_want(w.active == "amber" and w.crossings == 0 and w.came.is_empty(), "%s: the world moved on" % when)
	_want(not w.is_passable("east") and place.room("amber").is_shut("east"), "%s: the door was open" % when)
	_want(_travellers() == 1, "%s: %d travellers" % [when, _travellers()])
	var p := _at(place)
	_want(place.traveller.is_on_floor() and absf(p.y - 0.6) < 0.05 and p.x < 10.0 and p.x > 0.0 and p.z > 0.0 and p.z < 10.0, "%s: the traveller isn't standing in amber (%s)" % [when, p])


func _refusals() -> void:
	var place: Node3D = await _start({"teal": true}, {"teal": true})
	var w: T4DWorld = place.world
	var said := []
	w.refused.connect(func(_e: String, why: String) -> void: said.append(why))

	# teal isn't built (a slow load): the gate is shut, and the traveller stops at it
	_want(w.why_not_ready("teal") == "not built yet", "an unbuilt room: %s" % w.why_not_ready("teal"))
	_want(await _walk(place, BEYOND["amber"], 300) == "stuck" and _at(place).x > 9.0, "walked at a shut door and didn't stop at it (%s)" % _at(place))
	_still_home(place, "not built")
	_want(await _walk(place, Vector3(2, 0.6, 2), 400) == "there", "couldn't walk onto the plugged hole")
	await _ticks(60)
	_still_home(place, "on the plugged hole")
	_want(said.is_empty() and place.trace.is_empty(), "the gates held, but the world was asked all the same")

	# teal is built and in the tree, with no colliders: it used to count as ready
	place.slow.erase("teal")
	for k in range(120):
		if w.node_of("teal") != null:
			break
		await physics_frame
	_want(w.node_of("teal") != null and w.node_of("teal").is_inside_tree() and not place.room("teal").is_solid(), "teal wasn't built hollow")
	_want(not w.is_ready_for("teal") and w.why_not_ready("teal") == "no floor", "a room with no colliders: %s" % w.why_not_ready("teal"))
	await _walk(place, MIDDLE, 400)
	_want(await _walk(place, BEYOND["amber"], 300) == "stuck" and _at(place).x > 9.0, "walked at a hollow room's door and didn't stop at it")
	_still_home(place, "hollow")
	_want(said.is_empty(), "the gate held, but the world was asked all the same")

	# the host forgets its gates: the world turns the crossing down, once, and the traveller is put back
	place.gates_work = false
	await _walk(place, MIDDLE, 400)
	var stood: Vector3 = place.safe.pose.origin
	_want(await _walk(place, BEYOND["amber"], 400) == "turned back", "walked into a hollow room")
	_want(said == ["no floor"] and place.trace.size() == 1, "turned down %s, noted %d times" % [said, place.trace.size()])
	if place.trace.size() == 1:
		var note: Dictionary = place.trace[0]
		_want(note["what"] == "turned back" and (note["at_before"] as Vector3).x >= 10.0 + T4DWorld.COMMIT - NEAR, "it wasn't past the door when it was turned back")
		_want((note["at_after"] as Vector3).x < 10.0 - 0.4 + NEAR and (note["at_after"] as Vector3).distance_to(stood) < 6.0, "it was put back somewhere odd: %s" % note["at_after"])
	_want(place.traveller.velocity.length() < NEAR, "it was put back still moving")
	_want(w.residents().size() == 2, "turning back changed what's built")
	place.gates_work = true
	await _ticks(30)
	_still_home(place, "turned back")
	_want(said.size() == 1, "it was turned back more than once")

	# teal's colliders come on: ready, and the same walk goes through
	place.make_solid("teal")
	var waited := 0
	while not w.is_passable("east") and waited < 10:
		waited += 1
		await physics_frame
	_want(w.is_passable("east") and w.why_not_ready("teal") == "", "teal has its colliders and still isn't ready: %s" % w.why_not_ready("teal"))
	await _walk(place, MIDDLE, 400)
	_want(await _walk(place, BEYOND["amber"], 400) == "crossed" and w.active == "teal" and w.crossings == 1, "couldn't walk into teal once it was ready")
	await _ticks(30)
	_want(place.traveller.is_on_floor() and absf(_at(place).y - 0.6) < 0.05, "didn't stand in teal")
	print("refusals: not built, built hollow, a gate left open (turned back once); ready %d ticks after its colliders came on" % waited)
	_trace.append_array(place.trace)
	place.queue_free()
	await _ticks(3)


func _hundred(place: Node3D) -> bool:
	var w: T4DWorld = place.world
	var cube: T4DShape = w.graph.habitats["amber"]["shape"]
	for k in range(120):
		if w.is_passable("east"):
			break
		await physics_frame
	var nodes := 0
	var slowest := INF
	for k in range(100):
		var from: String = w.active
		var to := "teal" if from == "amber" else "amber"
		_want(await _walk(place, MIDDLE, 400) == "there", "crossing %d: couldn't get to the middle of %s" % [k, from])
		var aside := ((k % 5) - 2) * 0.5                 # not always straight through: a little to one side or the other
		var got := await _walk(place, BEYOND[from] + (Vector3(0, 0, aside) if from == "amber" else Vector3(aside, 0, 0)), 400)
		_want(got == "crossed", "crossing %d didn't happen (%s)" % [k, got])
		if got != "crossed":
			return false
		var note: Dictionary = place.trace[-1]
		_want(w.active == to and note["from"] == from and note["to"] == to and note["epoch"] == k + 1 and w.crossings == k + 1, "crossing %d: in %s after %d crossings" % [k, w.active, w.crossings])
		_want(_travellers() == 1, "crossing %d: %d travellers" % [k, _travellers()])
		_want(w.residents().size() == 2, "crossing %d: %d rooms built" % [k, w.residents().size()])
		# through the opening as the join says: the same place and speed, turned half way round
		var out: Transform3D = w.graph.socket(from, DOOR[from]).frame
		var into: Transform3D = w.graph.socket(to, DOOR[to]).frame
		var a := out.affine_inverse() * (note["at_before"] as Vector3)
		var b := into.affine_inverse() * (note["at_after"] as Vector3)
		var va := out.basis.inverse() * (note["v_before"] as Vector3)
		var vb := into.basis.inverse() * (note["v_after"] as Vector3)
		_want(a.z >= T4DWorld.COMMIT - NEAR and b.distance_to(Vector3(-a.x, a.y, -a.z)) < NEAR, "crossing %d: left at %s, arrived at %s" % [k, a, b])
		_want(vb.distance_to(Vector3(-va.x, va.y, -va.z)) < NEAR and absf(vb.length() - va.length()) < 0.0005, "crossing %d: velocity %s became %s" % [k, va, vb])
		_want(va.z > 1.0 and vb.z < -1.0, "crossing %d: going out at %.2f wasn't coming in (%.2f)" % [k, va.z, vb.z])
		slowest = minf(slowest, va.z)
		# and there's floor there, the new room's own
		var floor_gap := T4DProbe.ground_under(place.room(to), note["at_after"], 1.0)
		_want(absf(floor_gap - 0.6) < 0.05, "crossing %d: no floor of %s's under the traveller (%.2f)" % [k, to, floor_gap])
		_want(w.travel(place.last_step[0], place.last_step[1]).is_empty() and w.crossings == k + 1, "crossing %d happened twice" % k)
		await _ticks(20)
		var p := _at(place)
		_want(place.traveller.is_on_floor() and absf(p.y - 0.6) < 0.05 and cube.is_free(p, 0.4), "crossing %d: not standing in %s afterwards (%s)" % [k, to, p])
		await process_frame
		if k == 1:
			nodes = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	_want(w.crossings == 100 and w.active == "amber", "a hundred crossings didn't end where they began")
	_want(Performance.get_monitor(Performance.OBJECT_NODE_COUNT) <= nodes, "nodes built up: %d, was %d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), nodes])
	_want(T4DFrame.is_rigid(place.traveller.global_transform), "fifty round trips bent the traveller")
	print("crossings: 100 walked there and back (slowest %.2f m/s), 1 traveller, 2 rooms, %d nodes after 2 and %d after 100, %d ticks" % [slowest, nodes, Performance.get_monitor(Performance.OBJECT_NODE_COUNT), place.tick])
	return true


## Into the hole in amber's floor and out of teal's ceiling, still falling; then home by the door.
func _fall(place: Node3D) -> void:
	var w: T4DWorld = place.world
	await _walk(place, MIDDLE, 400)
	place.steer = Vector3(2, 0.6, 2)
	for k in range(900):
		if w.crossings != 100:
			break
		await physics_frame
	_want(w.crossings == 101 and w.active == "teal", "didn't fall through the hole (at %s)" % _at(place))
	if w.crossings != 101:
		return
	var note: Dictionary = place.trace[-1]
	var before: Vector3 = note["v_before"]
	var after: Vector3 = note["v_after"]
	_want(before.y < -3.0 and absf(after.y - before.y) < NEAR and absf(after.length() - before.length()) < 0.0005, "falling at %s became %s" % [before, after])
	_want((note["at_before"] as Vector3).y <= -T4DWorld.COMMIT + NEAR and absf((note["at_after"] as Vector3).y - (10.0 + (note["at_before"] as Vector3).y)) < NEAR, "fell out at %s, came in at %s" % [note["at_before"], note["at_after"]])
	_want(T4DProbe.ground_under(place.room("teal"), note["at_after"], 11.0) > 8.0, "nothing to land on under teal's ceiling")
	_want(_travellers() == 1, "the fall left %d travellers" % _travellers())
	var fastest := after.y
	var landed := 0
	while not place.traveller.is_on_floor() and landed < 600:
		landed += 1
		fastest = minf(fastest, place.traveller.velocity.y)
		await physics_frame
	var p := _at(place)
	_want(place.traveller.is_on_floor() and absf(p.y - 0.6) < 0.05 and p.x > 0.0 and p.x < 10.0 and p.z > 0.0 and p.z < 10.0, "didn't land in teal (%s)" % p)
	_want(fastest < after.y - 5.0, "teal's gravity didn't carry the fall on (%.2f, then %.2f)" % [after.y, fastest])
	_want(w.graph.edge("teal", "sky").is_empty() and not w.is_passable("sky"), "the way in from above isn't one way")
	await _walk(place, MIDDLE, 400)
	_want(await _walk(place, BEYOND["teal"], 400) == "crossed" and w.active == "amber" and w.crossings == 102, "couldn't walk home after the fall")
	print("fall: through the floor at %.2f m/s, out of the ceiling at %.2f, landed %d ticks later at %.2f; home by the door" % [before.y, after.y, landed, fastest])


## The two rooms hold the same coordinates and never meet: nothing in one is ever found in the other.
func _apart(place: Node3D) -> void:
	var w: T4DWorld = place.world
	var a := T4DAddress.make(w.id, "amber", Transform3D(Basis.IDENTITY, MIDDLE))
	var b := T4DAddress.make(w.id, "teal", Transform3D(Basis.IDENTITY, MIDDLE))
	_want(a.pose == b.pose and a.uri() != b.uri(), "two addresses that should differ only by habitat: %s, %s" % [a.uri(), b.uri()])
	_want(w.placed(a).origin.distance_to(w.placed(b).origin) >= T4DWorld.SLOT - NEAR, "the same place in two rooms is the same place in the scene")
	_want(w.address_of(w.placed(b), "teal").pose.is_equal_approx(b.pose), "an address didn't survive being placed")
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var hits := 0
	for h: String in ["amber", "teal"]:
		var node: Node3D = place.room(h)
		var other: Node3D = place.room("teal" if h == "amber" else "amber")
		for k in range(200):
			var from := node.global_transform * (Vector3(rng.randf(), rng.randf(), rng.randf()) * 14.0 - Vector3.ONE * 2.0)
			var to := node.global_transform * (Vector3(rng.randf(), rng.randf(), rng.randf()) * 14.0 - Vector3.ONE * 2.0)
			var hit := node.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))
			if hit.is_empty():
				continue
			hits += 1
			var what := hit["collider"] as Node
			_want(what == place.traveller or node.is_ancestor_of(what), "found something of %s's in %s" % [other.name, h])
			_want(not other.is_ancestor_of(what), "%s's colliders reach into %s" % [other.name, h])
	_want(hits > 100, "the rays hit hardly anything (%d)" % hits)
	print("apart: %s and %s are %d m apart in the scene; %d rays, none found the other room" % [a.uri(), b.uri(), int(w.placed(a).origin.distance_to(w.placed(b).origin)), hits])


## Faster than a walk (the runbook's T02): thrown at the door at up to a metre a tick, the crossing is still found, once,
## where the sweep met the plane, and the traveller ends up standing inside the next room, not in its wall or past it.
## Its own rooms, after the trace is written, so the hundred crossings and their trace are what they always were.
func _fast() -> void:
	var place: Node3D = await _start({}, {})
	var w: T4DWorld = place.world
	var cube: T4DShape = w.graph.habitats["amber"]["shape"]
	for k in range(120):
		if w.is_passable("east"):
			break
		await physics_frame
	var longest := 0.0
	var speeds := [12.0, 30.0, 60.0, 60.0]
	for k in range(speeds.size()):
		var from: String = w.active
		var to := "teal" if from == "amber" else "amber"
		_want(await _walk(place, MIDDLE + Vector3(0.37 * k, 0, 0.37 * k), 400) == "there", "fast %d: couldn't get near the middle of %s" % [k, from])
		place.steer = Vector3.INF
		var out: Transform3D = w.graph.socket(from, DOOR[from]).frame
		var into: Transform3D = w.graph.socket(to, DOOR[to]).frame
		var aim: Vector3 = (BEYOND[from] - _at(place)) * Vector3(1, 0, 1)
		var crossings: int = w.crossings
		var notes: int = place.trace.size()
		for t in range(200):
			if w.crossings != crossings or place.trace.size() != notes:
				break
			place.traveller.velocity = aim.normalized() * float(speeds[k])     # the rooms stand unturned in the scene
			await physics_frame
		_want(w.crossings == crossings + 1 and w.active == to and place.trace.size() == notes + 1, "fast %d (%d m/s): %d crossings, in %s (at %s)" % [k, speeds[k], w.crossings - crossings, w.active, _at(place)])
		if w.crossings != crossings + 1:
			break
		var note: Dictionary = place.trace[-1]
		var a := out.affine_inverse() * (note["at_before"] as Vector3)
		var b := into.affine_inverse() * (note["at_after"] as Vector3)
		var step: Vector3 = place.last_step[1] - place.last_step[0]
		longest = maxf(longest, step.length())
		_want(a.z >= T4DWorld.COMMIT - NEAR and b.distance_to(Vector3(-a.x, a.y, -a.z)) < NEAR, "fast %d: left at %s, arrived at %s" % [k, a, b])
		_want(absf((note["v_after"] as Vector3).length() - (note["v_before"] as Vector3).length()) < 0.0005, "fast %d: speed %s became %s" % [k, note["v_before"], note["v_after"]])
		_want(absf(T4DProbe.ground_under(place.room(to), note["at_after"], 1.0) - 0.6) < 0.05, "fast %d: no floor of %s's under the traveller" % [k, to])
		_want(_travellers() == 1 and w.travel(place.last_step[0], place.last_step[1]).is_empty() and w.crossings == crossings + 1, "fast %d: crossed twice, or two travellers" % k)
		await _ticks(90)
		var p := _at(place)
		_want(w.crossings == crossings + 1 and w.active == to and place.traveller.is_on_floor() and absf(p.y - 0.6) < 0.05 and cube.is_free(p, 0.4), "fast %d: not standing in %s afterwards (%s, %d crossings)" % [k, to, p, w.crossings - crossings])
	print("fast: %d crossings thrown at 12, 30, 60 and 60 m/s, each found once; the longest step through an opening %.2f m" % [w.crossings, longest])
	place.queue_free()
	await _ticks(3)


func _write_trace() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty():
		return
	var f := FileAccess.open(args[0], FileAccess.WRITE)
	for note: Dictionary in _trace:
		var line := {}
		for key: String in note:
			var v: Variant = note[key]
			line[key] = [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001), snappedf(v.z, 0.0001)] if v is Vector3 else v
		f.store_line(JSON.stringify(line))
	print("trace: %d lines in %s" % [_trace.size(), args[0]])
