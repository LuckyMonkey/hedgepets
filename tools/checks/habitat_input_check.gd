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
			var place: Node3D = garden.den.places[id]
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
			var world: T4DWorld = place.world
			var most := 0
			for s: String in LOOPS[id]:
				var h := world.active
				var e := world.graph.edge(h, s)
				var waited := 0
				while not world.is_passable(s) and waited < 1200:
					waited += 1
					await process_frame
				place.approach(s)
				place._dist_now = place.dist
				await _frames(3)
				await _tap(place.cam.unproject_position(world.socket_frame(h, s).origin))
				waited = 0
				while world.active == h and waited < 900:
					waited += 1
					await process_frame
				most = maxi(most, world.residents().size())
				_want(world.active == e["to"], "%s: a tap on %s/%s didn't lead to %s" % [id, h, s, e["to"]])
				await _frames(20)
			print("%s: %d openings in a row by real taps, at most %d habitats built" % [id, LOOPS[id].size(), most])
			_want(most <= 6, "%s: habitats pile up" % id)
			place.leave()
			await _frames(200)
	print("PASS habitat_input_check" if _failed == 0 else "%d failed" % _failed)
	quit(1 if _failed > 0 else 0)
