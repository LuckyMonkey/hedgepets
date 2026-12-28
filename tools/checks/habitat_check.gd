extends SceneTree

## The block woods and the ball woods (scripts/garden/habitats/), in the running game: go down each tunnel in the den, tap
## every opening of every habitat and get to the other side, fall down the hole, wander about without getting out, and come
## home with the garden as it was.
##   HEDGEPETS_FRESH=1 godot --headless --audio-driver Dummy --path . --script tools/checks/habitat_check.gd --fixed-fps 60 [-- blocks | ball]

var _failed := 0
var garden: Node3D


func _init() -> void:
	call_deferred("_run")


func _want(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("FAIL: ", what)


## Wait until what's beyond an opening is built (the place does that itself, a little each frame).
func _built(world: T4DWorld, socket_id: String) -> void:
	var t := 0
	while not world.is_passable(socket_id) and t < 3000:
		t += 1
		await process_frame


func _frames(n: int) -> void:
	for k in range(n):
		await process_frame


func _run() -> void:
	OS.set_environment("HEDGEPETS_FRESH", "1")
	OS.set_environment("HEDGEPETS_NO_PREBUILD", "1")
	garden = (load("res://garden.tscn") as PackedScene).instantiate()
	root.add_child(garden)
	while not garden.is_built:
		await process_frame
	garden.game.pet_state[garden.roster[0].pet_name] = "resident"
	garden.set_pet_mode(garden.node_for(garden.roster[0]), "roam", true)
	var only := OS.get_cmdline_user_args()
	for id: String in ["blocks", "ball"]:
		if only.is_empty() or only[0] == id:
			await _visit(id)
	print("PASS habitat_check" if _failed == 0 else "%d failed" % _failed)
	quit(1 if _failed > 0 else 0)


func _visit(id: String) -> void:
	var den: Node3D = garden.den
	var place: Node3D = den.way_to(id)
	var pet: Node3D = garden.node_for(garden.roster[0])
	await _frames(240)                                   # (it grows in when the garden opens)
	var size := pet.scale
	await den.enter()
	await _frames(30)
	_want(den.inside, "%s: couldn't get into the den" % id)
	var other: Node3D = den.way_to("ball" if id == "blocks" else "blocks")
	var other_mouth: Vector2 = den.cam.unproject_position(den.to_global(den._mouths["ball" if id == "blocks" else "blocks"]))
	den._tap(den.cam.unproject_position(den.to_global(den._mouths[id])))
	den._tap(other_mouth)                                # a second tap on the way down changes nothing
	var waited := 0
	var light := 0
	var dark := false
	while not (place.inside and place.pet != null and place.is_processing()) and waited < 3000:
		waited += 1
		await process_frame
		var veil := maxf(den._veil.color.a, place._veil.color.a)
		dark = dark or veil > 0.99
		if dark and not place.visible and (veil < 0.99 or garden.is_processing_unhandled_input()):
			light += 1
	_want(light == 0, "%s: the garden showed, or listened, for %d frames between the den and there" % [id, light])
	_want(not other.inside, "%s: a second tap opened the other place too" % id)
	await _frames(60)
	_want(place.inside and not den.inside, "%s: the tunnel in the den didn't lead there" % id)
	_want(root.get_viewport().get_camera_3d() == place.cam, "%s: its camera isn't the one in use" % id)
	var world: T4DWorld = place.world
	var ways := 0
	var nowhere := []
	for h: String in world.graph.habitats:
		for s: T4DSocket in world.graph.sockets_of(h):
			var e := world.graph.edge(h, s.id)
			if e.is_empty():
				nowhere.append(h + "/" + s.id)
				continue
			if world.active != h:
				await world.open(h)
			await _built(world, s.id)
			place.approach(s.id)
			await _frames(3)
			var before := world.crossings
			var f := world.socket_frame(h, s.id)
			place.tap_at(place.cam.unproject_position(f.origin))
			_want(place.goal != Vector3.INF, "%s: a tap on %s/%s went nowhere" % [id, h, s.id])
			var t := 0
			while world.crossings == before and t < 900:
				t += 1
				await process_frame
			_want(world.crossings == before + 1 and world.active == e["to"], "%s: %s/%s didn't lead to %s (in %s)" % [id, h, s.id, e["to"], world.active])
			await _frames(30)
			_want(world.active == e["to"] and world.crossings == before + 1, "%s: %s/%s didn't stay crossed" % [id, h, s.id])
			_inside(place, id, "after %s/%s" % [h, s.id])
			ways += 1
	print("%s: %d openings tapped and walked through" % [id, ways])
	var early: Array = {"blocks": ["oaks", "burrow", "deeper"], "ball": ["oak", "meadow", "ferns"]}[id]
	var beyond: String = world.graph.edge(early[1], early[2])["to"]
	await world.open(early[0])                           # (which lets go of what's beyond)
	await world.open(early[1])
	place.approach(early[2])
	place.pitch = -0.3                                   # (it was still looking down from the fall)
	for k in range(30):                                  # (the builder held back, until the camera is still)
		place._growing = true
		await process_frame
	_want(not world.is_passable(early[2]), "%s: %s was there already: this doesn't try an early tap" % [id, beyond])
	var gap := world.socket_frame(early[1], early[2])
	place.tap_at(place.cam.unproject_position(gap.origin + gap.basis.y * 0.6))   # (above the horizon: no ground to hit instead)
	_want(place.goal != Vector3.INF, "%s: a tap on an opening went nowhere, because what's beyond wasn't built" % id)
	place._growing = false
	var wait := 0
	while world.active == early[1] and wait < 1500:
		wait += 1
		await process_frame
	_want(world.active == beyond, "%s: a tap before %s was built didn't lead there in the end" % [id, beyond])
	_want(nowhere == (["sky/fall"] if id == "blocks" else []), "%s: these openings lead nowhere: %s" % [id, nowhere])   # (you only fall in by that one)
	_want(place._note.visible and place._note.is_visible_in_tree() and place._note.text != "", "%s: nothing says how to walk" % id)
	if id == "blocks":
		await _everywhere(place)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var been := {}
	var walked := 0.0
	var from := world.crossings
	for k in range(60):                                  # a minute and a half of tapping anywhere
		place.tap_at(Vector2(rng.randf_range(60, 1020), rng.randf_range(500, 1500)))
		if k % 3 == 0:
			place.look(Vector2(rng.randf_range(-500, 500), rng.randf_range(-60, 60)))
		for j in range(90):
			await process_frame
			walked += Vector2(place.vel.x, place.vel.z).length() / 60.0
			_inside(place, id, "wandering, tap %d" % k)
			if _failed > 5:
				return
		been[world.active] = true
	print("%s: wandered %d m, through %d openings in %d habitats" % [id, walked, world.crossings - from, been.size()])
	_want(walked > 60.0, "%s: hardly moved" % id)
	place.leave()
	waited = 0
	while place.inside and waited < 600:
		waited += 1
		await process_frame
	await _frames(90)
	_want(not place.inside and place.live_views() == 0, "%s: still drawing views after leaving" % id)
	_want(root.get_viewport().get_camera_3d() == garden.camera, "%s: the garden's camera isn't back" % id)
	_want(pet.scale.is_equal_approx(size), "%s: %s came home a different size (%s, was %s)" % [id, pet.name, pet.scale, size])
	_want(absf(pet.global_position.y) < 5.0, "%s: %s didn't come home" % [id, pet.name])


## From the middle of every cell of every room a tap on the ground is walked to, with the camera left as it was.
func _everywhere(place: Node3D) -> void:
	var stood := 0
	for h: String in place.world.graph.habitats:
		if place.world.active != h:
			await place.world.open(h)
		var room: BlockRoom = place.world.node_of(h)
		for c in room.shape.cells:
			var m := room.shape.centre_of(c)
			if c.y != 0 or room.over_hole(Vector2(m.x, m.z)):
				continue
			for facing: float in [0.0, PI * 0.5, PI, -PI * 0.5]:
				place.put(m.x, m.z, facing)
				place.pitch = -0.3
				await process_frame
				var from: Vector3 = place.at
				place.goal = from + Vector3(-sin(facing), 0, -cos(facing)) * 1.5
				await _frames(20)
				_want(place.at.distance_to(from) > 0.3 and absf(place.pitch + 0.3) < 0.01, "blocks: stuck or tipped over in %s at %s (went %.2f m, camera %.2f, in %s)" % [h, m, place.at.distance_to(from), place.pitch, place.world.active])
				stood += 1
	print("blocks: walked four ways from %d places" % (stood / 4))


func _inside(place: Node3D, id: String, when: String) -> void:
	var h: Node3D = place.world.node_of(place.world.active)
	var p: Vector3 = h.to_local(place.at)
	var ok: bool = p.is_finite() and place.cam.global_position.is_finite()
	if id == "blocks":
		var room: BlockRoom = h
		ok = ok and (room.shape.has(room.shape.cell_of(p + Vector3(0, 0.5, 0))) or room.sockets.any(func(s: T4DSocket) -> bool: return s.in_line(p + Vector3(0, 0.5, 0), 0.0, 0.5) and (s.frame.affine_inverse() * p).z < 1.5))
	else:
		var b: BallWorld = h
		ok = ok and (p.length() < BallWorld.R + 0.4 or b.tube_at(p, BallWorld.LIP - 0.6) != "")
	_want(ok, "%s: got out of %s, %s (at %s)" % [id, place.world.active, when, p])
