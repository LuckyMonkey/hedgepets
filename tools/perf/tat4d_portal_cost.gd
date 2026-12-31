extends SceneTree

## What seeing through the openings costs, standing at fixed places: draw calls, primitives and wall-clock time a frame.
## Leans on nothing newer than the two views themselves, so it runs on an older checkout too, for a before and after.
##   godot --audio-driver Dummy --rendering-driver opengl3 --disable-vsync --resolution 540x960 --path . --script tools/perf/tat4d_portal_cost.gd -- rooms|walk|game [frames]
## Needs a display. Software drawing (Xvfb) gives honest counts, but its times only compare with one another.

var _place: Node3D
var _frames := 60


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var what: String = args[0] if args.size() > 0 else "rooms"
	_frames = int(args[1]) if args.size() > 1 else 60
	Engine.max_fps = 0
	var paths := {"rooms": "res://addons/tat4d/examples/two_rooms/two_rooms_view.tscn", "walk": "res://addons/tat4d/examples/walkabout/walk_view.tscn", "game": "res://scripts/garden/worlds/world_walk.tscn"}
	_place = (load(paths[what]) as PackedScene).instantiate()
	if what != "rooms":
		_place.steered = true
	root.add_child(_place)
	if not _place.is_open:
		await _place.opened
	if what == "rooms":
		while not _place.world.is_ready_for("teal"):
			await process_frame
		for spot: Array in [["facing the door, 5 m off", Vector3(5, 0.6, 5), -PI * 0.5], ["in the doorway", Vector3(9.7, 0.6, 5), -PI * 0.5], ["at the hole in the floor", Vector3(4, 0.6, 2), PI * 0.5], ["facing away from both openings", Vector3(6.4, 0.6, 8), PI]]:
			_place.traveller.global_position = _place.room("amber").global_transform * spot[1]
			_place._look = spot[2]
			await _measure(what, spot[0])
	else:
		var world: T4DWalkWorld = _place.world
		while not world.is_ready_cube("long1|1,0,0"):
			await process_frame
		for spot: Array in [["facing the doorway, 9 m off", Vector3(23, 0, 17.8), Vector3.RIGHT], ["facing it from the far side", Vector3(9, 0, 17.8), Vector3.RIGHT], ["facing a side wall", Vector3(16, 0, 14), Vector3.BACK], ["facing away from it", Vector3(20, 0, 16), Vector3.LEFT]]:
			_place.walker.put(spot[1], spot[2])
			_place.yaw = atan2(-spot[2].x, -spot[2].z)
			_place.figure.rotation.y = _place.yaw
			await _measure(what, spot[0])
	quit(0)


func _measure(what: String, spot: String) -> void:
	for k in range(100):
		await physics_frame
	for k in range(10):
		await process_frame
	var times := []
	var was := Time.get_ticks_usec()
	for k in range(_frames):
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		times.append((now - was) / 1000.0)
		was = now
	times.sort()
	print("COST %s | %s | %d draw calls | %d primitives | %.1f ms a frame (middle), %.1f (slowest tenth)" % [what, spot, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), times[times.size() / 2], times[times.size() * 9 / 10]])
