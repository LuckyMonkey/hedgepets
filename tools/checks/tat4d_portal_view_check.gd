extends SceneTree

## Seeing into the next room, and that what is seen is what is walked into.
##   two rooms (?tat4d=1): which openings get a live view and when; that a crossing moves neither the picture nor the
##     camera, for the traveller and then for the camera, through the door both ways and down the hole
##   giant cubes (?tat4d=walk): the next cube is really there beyond the doorway, going into it changes nothing
##     on the screen, and cubes are freed when left
## With a display it looks at the pixels too: a mark put in the next room shows through the opening exactly where it
## should, from many places; the picture before and after a crossing is the same; and with no opening in sight
## nothing more is drawn. Without one it says so.
##   godot --headless --audio-driver Dummy --path . --script tools/checks/tat4d_portal_view_check.gd --fixed-fps 60
##   xvfb-run godot --audio-driver Dummy --rendering-driver opengl3 --resolution 540x960 --path . --script ... --fixed-fps 60
## Add `-- rooms` or `-- cubes` for one part, `-- game` for the giant cubes with the game's own art, or `-- woods` for the
## block woods in the game (that the camera never looks at nothing as it follows through a gateway); and `keep=<folder>`
## to have the pictures either side of each crossing.

const ROOMS := "res://addons/tat4d/examples/two_rooms/two_rooms_view.tscn"
const WALK := "res://addons/tat4d/examples/walkabout/walk_view.tscn"
const GAME := "res://scripts/garden/worlds/world_walk.tscn"
const PINK := Color(1, 0, 1)

var _failed := 0
var _asked := 0
var _eyes := false                       # there is a display, so there are pixels
var _place: Node3D
var _mark: MeshInstance3D
var _keep := ""


func _init() -> void:
	call_deferred("_run")


func _want(ok: bool, what: String) -> void:
	_asked += 1
	if not ok:
		_failed += 1
		print("FAIL: ", what)


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	for a: String in args:
		if a.begins_with("keep="):
			_keep = a.trim_prefix("keep=")
			DirAccess.make_dir_recursive_absolute(_keep)
	_eyes = DisplayServer.get_name() != "headless"
	if not args.has("cubes") and not args.has("game") and not args.has("woods"):
		await _rooms()
	if args.has("woods"):
		await _woods()
	elif not args.has("rooms"):
		await _cubes(GAME if args.has("game") else WALK)
	print("%s tat4d_portal_view_check (%d checks, %s)" % ["PASS" if _failed == 0 else "%d failed of" % _failed, _asked, "pixels looked at" if _eyes else "no display: no pixels looked at"])
	quit(1 if _failed > 0 else 0)


# ------------------------------------------------------------------ two rooms
func _rooms() -> void:
	_place = (load(ROOMS) as PackedScene).instantiate()
	root.add_child(_place)
	if not _place.is_open:
		await _place.opened
	var w: T4DWorld = _place.world
	while not w.is_ready_for("teal"):
		await physics_frame
	for c: Node in _place.get_children():                # the writing on the glass would be in the way of the picture
		if c is CanvasLayer:
			c.visible = false
	_place.set_physics_process(false)                    # from here on nothing moves unless told to
	_mark = MeshInstance3D.new()
	_mark.mesh = SphereMesh.new()
	_mark.mesh.radius = 0.35
	_mark.mesh.height = 0.7
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = PINK
	_mark.material_override = m
	_mark.visible = false
	_place.add_child(_mark)
	_want(_place.room("teal").is_shut("south") == false and _place.room("teal").is_shut("sky"), "the next room's gates don't stand as they should to be looked at")

	# through each opening, from many places: a mark in the next room is where a straight line through the opening says
	var looked := 0
	looked += await _marks("amber", "east", -PI * 0.5, [Vector3(5, 0.6, 5), Vector3(7.5, 0.6, 3.5), Vector3(8.6, 0.6, 6.2), Vector3(9.8, 0.6, 5)], [Vector3(5, 1.5, 5), Vector3(4, 1.5, 7.5), Vector3(6.5, 1.5, 3)])
	looked += await _marks("teal", "south", PI, [Vector3(5, 0.6, 5), Vector3(4, 0.6, 7), Vector3(5.8, 0.6, 9)], [Vector3(6, 1.5, 5), Vector3(4, 1.5, 4)])
	looked += await _marks("amber", "hole", PI * 0.25, [Vector3(3.6, 0.6, 3.6), Vector3(2.2, 0.6, 3.7)], [Vector3(2, 6, 2), Vector3(2.6, 7, 2.4), Vector3(1.6, 3, 1.8)])

	# facing away from every opening: no view, and nothing more drawn than with the views taken out altogether
	await _stand("amber", Vector3(6.4, 0.6, 8), PI)
	_want(_place.live() == [] and _views_asleep(), "a view was drawn with no opening in sight: %s" % [_place.live()])
	if _eyes:
		var with := await _calls()
		for v: T4DPortalView in _place._views:
			_place.remove_child(v)
		var without := await _calls()
		for v: T4DPortalView in _place._views:
			_place.add_child(v)
		_want(with == without, "with no opening in sight %d things were drawn, and %d without the views" % [with, without])
		print("rooms: %d draw calls facing away from every opening, %d with the views taken out" % [with, without])
	await _stand("amber", Vector3(5, 0.6, 5), -PI * 0.5)
	_want(_place.live().has("amber/east"), "no view through the door in front of the camera")
	if _eyes:
		print("rooms: %d draw calls facing the door" % await _calls())

	# a shut door shows its gate and is not drawn; no floor beyond is a reason to be shut
	_place.toggle_floor()
	await _stand("amber", Vector3(5, 0.6, 5), -PI * 0.5)
	_want(_place.live() == [] and _place.room("amber").is_shut("east"), "a view through a door that is shut")
	_place.toggle_floor()

	# going through: first the traveller changes rooms and the camera has not, then the camera comes through
	await _through("amber", "east", -PI * 0.5, 0.0)
	await _through("teal", "south", PI, 0.6)
	await _through("amber", "hole", -PI * 0.5, 0.0)
	print("rooms: a mark found in %d of %d pictures through openings" % [looked if _eyes else 0, looked])

	# the whole walk, as somebody would do it: at no step does the camera turn or jump against the room it shows
	_place.set_physics_process(true)
	var worst := [0.0, 0.0]
	for leg: Array in [["amber", "east", Vector3(5, 0.6, 5), Vector3(17.5, 0.6, 5), 110], ["teal", "south", Vector3(5, 0.6, 5), Vector3(5, 0.6, 17.5), 110], ["amber", "hole", Vector3(5, 0.6, 2), Vector3(2, 0.6, 2), 170]]:
		var way := _ride(await _walk(leg[0], leg[1], leg[2], leg[3], leg[4]))
		worst = [maxf(worst[0], way[0]), maxf(worst[1], way[1])]
		_want(way[2] >= 1, "the camera never came through %s/%s" % [leg[0], leg[1]])
		_want(way[0] < 0.75 and way[1] < 12.0, "walking through %s/%s the camera moved %.2f m or turned %.1f degrees in one step" % [leg[0], leg[1], way[0], way[1]])
	print("rooms: walked through all three; the camera moved at most %.2f m and turned at most %.1f degrees in a step" % worst)
	_want(w.residents().size() == 2, "rooms left over: %s" % [w.residents()])
	_place.queue_free()
	await process_frame


## Stand the traveller somewhere, looking some way, with the camera settled behind it.
func _stand(room: String, at: Vector3, look: float, tip := 0.34) -> void:
	_place.world.active = room
	_place.world.came = {}
	_place._look = look
	_place.pitch = tip
	_place.traveller.global_position = _place.room(room).global_transform * at
	_place.traveller.reset_physics_interpolation()
	await physics_frame
	_place._set_gates()
	for k in range(2):
		await physics_frame
	_place._boom = 9.0
	_place._show()


func _marks(room: String, socket: String, look: float, stands: Array, marks: Array) -> int:
	var w: T4DWorld = _place.world
	var n := 0
	for at: Vector3 in stands:
		await _stand(room, at, look)
		_want(_place.cam_room == room and _place.live().has(room + "/" + socket), "standing at %s in %s there is no view through %s (%s)" % [at, room, socket, _place.live()])
		var link := w.beyond(socket, room)
		var home: Transform3D = (link["map"] as Transform3D).affine_inverse()
		var s := w.graph.socket(room, socket)
		var inv := w.socket_frame(room, socket).affine_inverse()
		for p: Vector3 in marks:
			_mark.global_position = _place.room(link["habitat"]).global_transform * p
			var seems := home * _mark.global_position    # where it would be if the next room went on from this one
			var a: Vector3 = inv * _place._cam.global_position
			var b := inv * seems
			var hit: Vector3 = a.lerp(b, a.z / (a.z - b.z))
			if absf(hit.x) > s.size.x * 0.5 - 0.3 or absf(hit.y) > s.size.y * 0.5 - 0.3 or not _place._cam.is_position_in_frustum(seems):
				continue
			if not _eyes:
				n += 1
				continue
			_mark.visible = true
			_place.traveller.visible = false
			var pic := await _look_at()
			_mark.visible = false
			_place.traveller.visible = true
			var middle := _middle_of(pic, PINK)
			var should: Vector2 = _place._cam.unproject_position(seems) * Vector2(pic.get_size()) / root.get_visible_rect().size
			var far := middle.distance_to(should)
			_want(far < 3.0, "a mark at %s seen through %s/%s from %s is %.1f pixels from where it should be (%s, should be %s)" % [p, room, socket, at, far, middle, should])
			n += 1
	_want(n >= stands.size(), "%s/%s: only %d marks could be looked for" % [room, socket, n])
	return n


## Cross with nothing else moving: the traveller a hair before the place it changes rooms, then a hair after; then the
## camera a hair before the opening, and a hair after.
func _through(room: String, socket: String, look: float, aside: float) -> void:
	var w: T4DWorld = _place.world
	var s := w.graph.socket(room, socket)
	var down := s.kind != "walk"
	var frame := s.frame
	var low := 0.0 if down else 0.6 - s.size.y * 0.5
	await _stand(room, frame * Vector3(aside, low, T4DWorld.COMMIT - 0.0005), look)
	_place._boom = 9.0
	_place._show()
	_want(_place.cam_room == room, "%s/%s: the camera went through before the traveller" % [room, socket])
	var before: Transform3D = _place._cam.global_transform
	var pic := await _look_at()
	var was: Vector3 = _place.traveller.global_position
	var now: Vector3 = _place.room(room).global_transform * (frame * Vector3(aside, low, T4DWorld.COMMIT + 0.0005))
	_place.traveller.global_position = now
	var step := w.travel(was, now)
	_want(not step.is_empty() and w.active == step["edge"]["to"], "%s/%s: did not cross" % [room, socket])
	_place._carry(step)
	_place._set_gates()
	_place._boom = 9.0
	_place._show()
	_want(_place.cam_room == room and _place.live().has(room + "/" + socket), "%s/%s: the camera did not stay to look through (%s, %s)" % [room, socket, _place.cam_room, _place.live()])
	_want(before.origin.distance_to(_place._cam.global_position) < 0.003 and before.basis.is_equal_approx(_place._cam.global_basis), "%s/%s: the camera moved when the traveller changed rooms (%.4f m)" % [room, socket, before.origin.distance_to(_place._cam.global_position)])
	if _eyes:
		var pic2 := await _look_at()
		_save(pic, "%s_%s_1_before" % [room, socket])
		_save(pic2, "%s_%s_2_changed_rooms" % [room, socket])
		var d := _differ(pic, pic2)
		_want(d[0] < 1.0, "%s/%s: the picture changed when the traveller changed rooms: %.2f of 255 on average, %.2f %% of pixels by more than 24" % [room, socket, d[0], d[1]])
		print("rooms: %s/%s, the traveller changing rooms: %.3f of 255 on average, %.2f %% of pixels by more than 24" % [room, socket, d[0], d[1]])
	# now the camera, as near as it gets to the opening: in the room it leaves, and at the same place in the one it enters
	var map: Transform3D = step["map"]
	var out := w.socket_frame(room, socket)
	var cam: Camera3D = _place._cam
	var pics := []
	var face: Basis = before.basis
	for over: bool in [false, true]:
		var p := Transform3D(face, out * Vector3(aside * 0.5, 0.2, -T4DPortalView.TOO_NEAR))
		cam.global_transform = map * p if over else p
		_place.cam_room = step["edge"]["to"] if over else room
		_place._show_beyond()
		_want(T4DPortalView.is_through(Transform3D(face, p.origin + out.basis.z * 0.001), out) and not T4DPortalView.is_through(Transform3D(face, p.origin - out.basis.z * 0.001), out), "%s/%s: the camera changes rooms somewhere else" % [room, socket])
		if not over:
			_want(_place.live().has(room + "/" + socket), "%s/%s: no view with the camera about to go through" % [room, socket])
		pics.append(await _look_at(false))               # (as it is on the very frame: an opening further on is still clearing)
	if _eyes:
		_save(pics[0], "%s_%s_3_camera_before" % [room, socket])
		_save(pics[1], "%s_%s_4_camera_through" % [room, socket])
		var d2 := _differ(pics[0], pics[1])
		_want(d2[0] < 1.0, "%s/%s: the picture changed when the camera came through: %.2f of 255 on average, %.2f %% of pixels by more than 24" % [room, socket, d2[0], d2[1]])
		print("rooms: %s/%s, the camera coming through: %.3f of 255 on average, %.2f %% of pixels by more than 24" % [room, socket, d2[0], d2[1]])


## Walk there with the view running, and note at each step where the camera is and in which room.
func _walk(room: String, socket: String, from: Vector3, to: Vector3, after: int) -> Array:
	_place.set_physics_process(false)
	await _stand(room, from, atan2(from.x - to.x, from.z - to.z))
	_place.traveller.velocity = Vector3.ZERO
	_place.set_physics_process(true)
	var w: T4DWorld = _place.world
	var n := w.crossings
	var out := []
	_place.steer = to
	var left := after
	for k in range(900):
		await physics_frame
		await process_frame
		out.append([_place.cam_room, _place._cam.global_transform])
		if w.crossings > n:
			left -= 1
			if left == 0:
				break
	_place.steer = Vector3.INF
	_want(w.crossings == n + 1, "%s/%s: walked but did not cross" % [room, socket])
	var link := w.graph.edge(room, socket)
	return [out, w.map_of(link), room]


## [the furthest the camera moved in a step, the most it turned (degrees), how often it changed rooms]
func _ride(walk: Array) -> Array:
	var far := 0.0
	var turn := 0.0
	var changes := 0
	var steps: Array = walk[0]
	for k in range(1, steps.size()):
		var a: Transform3D = steps[k - 1][1]
		var b: Transform3D = steps[k][1]
		if steps[k][0] != steps[k - 1][0]:
			changes += 1
			a = (walk[1] as Transform3D) * a if steps[k - 1][0] == walk[2] else (walk[1] as Transform3D).affine_inverse() * a
		far = maxf(far, a.origin.distance_to(b.origin))
		turn = maxf(turn, rad_to_deg(a.basis.get_rotation_quaternion().angle_to(b.basis.get_rotation_quaternion())))
	return [far, turn, changes]


func _views_asleep() -> bool:
	return _place._views.all(func(v: T4DPortalView) -> bool: return v.view.render_target_update_mode == SubViewport.UPDATE_DISABLED and not v.surface.visible)


# ------------------------------------------------------------------ giant cubes
func _cubes(scene: String) -> void:
	_place = (load(scene) as PackedScene).instantiate()
	_place.steered = true
	root.add_child(_place)
	if not _place.is_open:
		await _place.opened
	for c: Node in _place.get_children():
		if c is CanvasLayer:
			c.visible = false
	var world: T4DWalkWorld = _place.world
	var nodes := {}
	for stop: Array in [["long1|0,0,0", "long1|1,0,0"], ["tee1|1,0,0", "tee1|1,0,1"], ["corner1|0,0,2", "corner1|1,0,2"], ["corner1|1,0,2", "corner1|0,0,2"]]:      # along the long one, down the T, round the corner and back
		var way: Array = world.doors[stop[0]].filter(func(d: Dictionary) -> bool: return d["to"] == stop[1])
		var frame: Transform3D = way[0]["frame"]
		await _go_near(stop[0], frame * Vector3(1.8, -3.2, -9.0))
		for k: String in world.loaded():
			nodes[k] = weakref(world.node_of(k))
		_want(world.is_ready_cube(stop[1]) and not world.gate_is_shut(stop[0], way[0]["id"]), "in %s the next cube (%s) is not there to be seen" % stop)
		var there := world.node_of(stop[1])
		_want(_place.cam.get_viewport() == root and there.is_visible_in_tree() and there.global_transform.origin.distance_to(world.node_of(stop[0]).global_transform.origin) < 64.0, "%s is not standing beside %s" % [stop[1], stop[0]])
		await _still(frame * Vector3(1.8, -3.2, -9.0), frame.basis.z)
		_want(T4DPortalView.in_sight(_place.cam, frame, way[0]["size"]) or not _eyes, "the doorway of %s is not in the picture" % stop[0])
		# over the line where the cube changes, four centimetres at a time: the step that changes it looks like the next one
		var pics := []
		await _still(frame * Vector3(1.8, -3.2, T4DWalkWorld.COMMIT - 0.02), frame.basis.z)
		_want(world.here == stop[0], "in %s before the line" % world.here)
		Engine.time_scale = 0.0                          # (leaves move in the wind)
		for past: float in [-0.02, 0.02, 0.06]:
			_place.walker.put(frame * Vector3(1.8, -3.2, T4DWalkWorld.COMMIT + past), frame.basis.z)
			_place._boom = 6.5
			for k in range(3):
				await physics_frame
				await process_frame
			_want(world.here == (stop[0] if past < 0.0 else stop[1]), "%.2f m past the line, in %s" % [past, world.here])
			pics.append(await _look_at())
		Engine.time_scale = 1.0
		if _eyes:
			_save(pics[0], "cubes_%s_before" % str(stop[0]).validate_filename())
			_save(pics[1], "cubes_%s_after" % str(stop[0]).validate_filename())
			var d := _differ(pics[0], pics[1])
			var usual := _differ(pics[1], pics[2])
			_want(d[0] < usual[0] * 1.5 + 0.3, "from %s to %s the picture changed by %.2f of 255, an ordinary step by %.2f" % [stop[0], stop[1], d[0], usual[0]])
			print("cubes: %s to %s, the step that changes cubes: %.2f of 255 on average (an ordinary step of the same length: %.2f)" % [stop[0], stop[1], d[0], usual[0]])
	for k in range(90):
		await physics_frame
	var held: Array = world.loaded()
	var kept := nodes.keys().filter(func(k: String) -> bool: return not held.has(k) and nodes[k].get_ref() != null)
	_want(kept.is_empty() and held.size() <= 4 and nodes.size() > held.size(), "cubes left behind were not freed: %s (here: %s)" % [kept, held])
	print("cubes: %d seen, %d of them freed since, %d here at the end" % [nodes.size(), nodes.keys().filter(func(k: String) -> bool: return nodes[k].get_ref() == null).size(), held.size()])
	_place.queue_free()
	await process_frame


func _middle(key: String) -> Vector3:
	var out := Vector3.ZERO
	for d: Dictionary in _place.world.doors[key]:
		out = (d["frame"] as Transform3D) * Vector3(0, -3.2, -16.0)
	return out


## Put the walker in a cube however far off (by way of every cube between, as a walk would).
func _go_near(key: String, at: Vector3) -> void:
	var world: T4DWalkWorld = _place.world
	var came := {world.here: ""}
	var line := [world.here]
	while not line.is_empty() and not came.has(key):
		var k: String = line.pop_front()
		for d: Dictionary in world.doors[k]:
			if d["to"] != "" and not came.has(d["to"]):
				came[d["to"]] = k
				line.append(d["to"])
	var path := []
	var k := key
	while k != "" and k != world.here:
		path.push_front(k)
		k = came[k]
	for step: String in path:
		for n in range(20000):
			if world.is_ready_cube(step):
				break
			await process_frame
		_place.walker.put(_middle(step) if step != key else at, Vector3.FORWARD)
		await physics_frame
		await physics_frame
		_want(world.here == step, "did not get into %s" % step)
	for n in range(20000):
		if world.doors[key].all(func(d: Dictionary) -> bool: return d["to"] == "" or world.is_ready_cube(d["to"])):
			break
		await process_frame
	for n in range(60):
		await physics_frame                              # the gates have sunk


func _still(at: Vector3, dir: Vector3) -> void:
	_place.walker.put(at, dir)
	_place.yaw = atan2(-dir.x, -dir.z)
	_place._since_look = 0.0
	_place.figure.rotation.y = _place.yaw
	_place._boom = 6.5
	for k in range(3):
		await physics_frame
		await process_frame


# ------------------------------------------------------------------ the block woods
func _woods() -> void:
	OS.set_environment("HEDGEPETS_NO_PREBUILD", "1")
	var garden: Node = (load("res://garden.tscn") as PackedScene).instantiate()
	root.add_child(garden)
	while not garden.is_built:
		await process_frame
	garden.game.pet_state[garden.roster[0].pet_name] = "resident"
	garden.set_pet_mode(garden.node_for(garden.roster[0]), "roam", true)
	_place = garden.den.way_to("blocks")
	await _place.enter()
	var w: T4DWorld = _place.world
	while not w.is_passable("oaks"):
		await process_frame
	_place.set_process_unhandled_input(false)
	_place._ui.visible = false
	_place.approach("oaks")
	for k in range(30):
		await process_frame
	var blind := 0
	var frames := 0
	var changed := -1
	for k in range(400):
		_place.goal = _place.at + Vector3(-sin(_place.yaw), 0, -cos(_place.yaw)) * 3.0
		_place._since_look = 0.0
		await process_frame
		frames += 1
		var cam: Camera3D = _place.cam
		var near := false
		for s: T4DSocket in w.graph.sockets_of(_place.cam_habitat):
			var f := w.socket_frame(_place.cam_habitat, s.id)
			var q: Vector3 = f.affine_inverse() * cam.global_position
			if absf(q.x) < s.size.x * 0.5 and absf(q.y) < s.size.y * 0.5 and absf(q.z) < 0.5:
				near = true
				if q.z > 0.0 and cam.global_basis.z.dot(f.basis.z) < 0.0 and q.z > 0.001:
					blind += 1
		if near and _keep != "" and _eyes:
			await RenderingServer.frame_post_draw
			_save(root.get_texture().get_image(), "woods_%03d_%s" % [k, _place.cam_habitat])
		if w.crossings > 0 and _place.cam_habitat == w.active and changed < 0:
			changed = k
		if changed >= 0 and k > changed + 20:
			break
	_want(w.crossings == 1 and changed >= 0, "did not walk through a gateway of the block woods with the camera after")
	_want(blind == 0, "block woods: for %d frames the camera was past a gateway, looking at nothing" % blind)
	print("woods: through a gateway in %d frames, %d of them looking at nothing" % [frames, blind])


# ------------------------------------------------------------------ pixels
func _look_at(clear := true) -> Image:
	if not _eyes:
		await process_frame
		return null
	while clear and root.find_children("*", "SubViewport", true, false).any(func(v: Node) -> bool: return v.get_parent() is T4DPortalView and not v.get_parent().is_clear()):
		await process_frame                              # (a view that is still clearing out of the mist)
	for k in range(2):
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _save(pic: Image, what: String) -> void:
	if _keep != "":
		pic.save_png(_keep.path_join(what + ".png"))


func _calls() -> int:
	for k in range(3):
		await process_frame
	return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))


func _middle_of(pic: Image, colour: Color) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for y in range(pic.get_height()):
		for x in range(pic.get_width()):
			var c := pic.get_pixel(x, y)
			if c.r > 0.8 and c.b > 0.8 and c.g < 0.3:
				sum += Vector2(x + 0.5, y + 0.5)
				n += 1
	return sum / n if n > 12 else Vector2.INF


## [how much two pictures differ on average (of 255), percent of pixels that differ by more than 24, pixels that differ at all]
func _differ(a: Image, b: Image) -> Array:
	a.convert(Image.FORMAT_RGB8)
	b.convert(Image.FORMAT_RGB8)
	var p := a.get_data()
	var q := b.get_data()
	var sum := 0
	var big := 0
	var any := 0
	for i in range(0, p.size(), 3):
		var d := maxi(absi(p[i] - q[i]), maxi(absi(p[i + 1] - q[i + 1]), absi(p[i + 2] - q[i + 2])))
		sum += d
		big += int(d > 24)
		any += int(d > 0)
	return [float(sum) / (p.size() / 3), big * 100.0 / (p.size() / 3), any]
