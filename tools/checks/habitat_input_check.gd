extends SceneTree

## Real mouse events, through the window: a tap and a drag in the garden before any visit don't reach the block woods or
## the ball woods, they work there, and they stop working once you're home. Also walks a loop of openings by tapping, one after the
## other with no jumps, so habitats have to be built and let go on the way.
##   HEDGEPETS_FRESH=1 godot --headless --audio-driver Dummy --path . --script tools/checks/habitat_input_check.gd --fixed-fps 60

const LOOPS := {"blocks": ["oaks", "ferns", "clearing", "pond", "trail", "oaks", "roots", "deeper", "hole", "trail"], "ball": ["meadow", "ferns", "frost", "oak", "meadow"]}

var _failed := 0


func _init() -> void:
	call_deferred("_run")


func _want(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("FAIL: ", what)


func _frames(n: int) -> void:
	for k in range(n):
		await process_frame


func _button(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = at
	e.global_position = at
	root.push_input(e, true)
	await process_frame


func _tap(at: Vector2) -> void:
	await _button(at, true)
	await _button(at, false)


func _drag(from: Vector2, by: Vector2) -> void:
	await _button(from, true)
	for k in range(6):
		var e := InputEventMouseMotion.new()
		e.position = from + by * (k + 1) / 6.0
		e.global_position = e.position
		e.relative = by / 6.0
		e.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(e, true)
		await process_frame
	await _button(from + by, false)


## Play on by taps alone from where it stopped: every tap on the ground moves it, though the camera may still be on the
## other side. In a ball's tube (it stops in there) a tap ahead leads on, out into the ball.
func _tap_on(place: Node3D, id: String, mid: Vector2) -> void:
	var here: String = place.world.active
	while place.goal != Vector3.INF:
		await process_frame
	await _frames(60)
	if id == "ball":
		await _tap(mid * Vector2(1.0, 0.75))
		var walked := 0
		while place.goal != Vector3.INF and walked < 900:
			walked += 1
			await process_frame
		_want(place.world.active == here and place.ball().tube_at(place._spot, 0.0) == "", "ball: a tap ahead in the tube to %s didn't lead out into it (in %s)" % [here, place.world.active])
	for side: float in [0.3, 1.7]:
		var from: Vector3 = place.at
		var ball_from: Vector3 = place._spot if id == "ball" else Vector3.ZERO
		await _tap(mid * Vector2(side, 1.4))
		await _frames(60)
		var went: float = (place._spot - ball_from).length() if id == "ball" else (place.at - from).length()
		_want(went > 0.3, "%s: a tap beside it in %s, just come through, did nothing (went %.2f m)" % [id, here, went])
	if id == "ball":                                     # and part of the way along a tube
		var tube: String = place.ball().mouths.keys()[0]
		place.put(0.0, 5.0, 0.0, tube)
		await _built(place.world, tube)
		await _frames(3)
		await _tap(mid * Vector2(1.0, 0.75))
		var waited := 0
		while place.world.active == here and waited < 600:
			waited += 1
			await process_frame
		_want(place.world.active == tube, "ball: a tap ahead, in the tube from %s to %s, didn't lead there" % [here, tube])
		for x: float in [3.6, -3.6]:                     # and from outside, a tap on a tube's side
			await place.world.open(here)
			await _built(place.world, tube)
			place.put(x, 1.6, -PI * 0.5 * signf(x), tube)
			await _frames(3)
			var side: Vector3 = place.ball().to_global(place.ball().mouths[tube] * Vector3(0, BallWorld.BORE * 0.5, 3.0))
			if place.cam.is_position_behind(side):
				place.put(x, 1.6, PI * 0.5 * signf(x), tube)
				await _frames(3)
			await _tap(place.cam.unproject_position(side))
			waited = 0
			while place.world.active == here and waited < 900:
				waited += 1
				await process_frame
			_want(place.world.active == tube, "ball: a tap on the side of the tube from %s to %s, from %s, didn't lead in" % [here, tube, "one side" if x > 0.0 else "the other"])
		await place.world.open(here)


## A tap on or beside the pet always does something: it hops, or it walks.
func _close_taps(place: Node3D, id: String) -> void:
	var middle: Vector2 = place.cam.unproject_position(place.at + Vector3(0, 0.35, 0))
	var dead := []
	for out: float in [0.0, 60.0, 100.0, 140.0, 180.0, 220.0]:
		for k in range(8):
			var on := middle + Vector2.from_angle(k * TAU / 8.0) * out
			if on.y < middle.y - 150.0:
				continue                                 # (over its head, there's no ground there)
			place.goal = Vector3.INF
			place.pet.joy = 0.0
			place.tap_at(on)
			if place.pet.joy < 1.0 and (place.goal == Vector3.INF or place.goal.distance_to(place.at) < 0.5):
				dead.append(Vector2i(on - middle))
	place.goal = Vector3.INF
	_want(dead.is_empty(), "%s: taps this near the pet did nothing: %s" % [id, dead])
	await _frames(60)


func _built(world: T4DWorld, socket_id: String) -> void:
	var waited := 0
	while not world.is_passable(socket_id) and waited < 3000:
		waited += 1
		await process_frame


func _run() -> void:
	OS.set_environment("HEDGEPETS_FRESH", "1")
	OS.set_environment("HEDGEPETS_NO_PREBUILD", "1")
	var garden: Node3D = (load("res://garden.tscn") as PackedScene).instantiate()
	root.add_child(garden)
	while not garden.is_built:
		await process_frame
	await _frames(240)
	var mid := root.get_visible_rect().size * Vector2(0.5, 0.45)
	for round_ in range(2):                              # before any visit, and after both
		for id: String in LOOPS:
			var place: Node3D = garden.den.way_to(id)
			var yaw: float = place.yaw
			await _tap(mid)
			await _drag(mid, Vector2(150, 20))
			_want(place.goal == Vector3.INF and place.yaw == yaw and place._press == Vector2.INF, "%s: heard a tap in the garden (round %d)" % [id, round_])
			if round_ == 1:
				continue
			await place.enter()
			await _frames(60)
			yaw = place.yaw
			await _drag(mid, Vector2(150, 20))
			_want(absf(angle_difference(yaw, place.yaw)) > 0.3, "%s: a drag didn't look round" % id)
			await _close_taps(place, id)
			var world: T4DWorld = place.world
			var most := 0
			for s: String in LOOPS[id]:
				var h := world.active
				var e := world.graph.edge(h, s)
				await _built(world, s)
				place.approach(s)
				await _frames(3)
				await _tap(place.cam.unproject_position(world.socket_frame(h, s).origin))
				var waited := 0
				while world.active == h and waited < 900:
					waited += 1
					await process_frame
				most = maxi(most, world.residents().size())
				_want(world.active == e["to"], "%s: a tap on %s/%s didn't lead to %s" % [id, h, s, e["to"]])
				await _tap_on(place, id, mid)
			print("%s: %d openings in a row by real taps, at most %d habitats built" % [id, LOOPS[id].size(), most])
			_want(most <= 6, "%s: habitats pile up" % id)
			place.leave()
			await _frames(200)
	print("PASS habitat_input_check" if _failed == 0 else "%d failed" % _failed)
	quit(1 if _failed > 0 else 0)
