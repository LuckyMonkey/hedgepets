extends SceneTree

## Pictures of the walk in worlds made of giant cubes (?tat4d=walk), and what each one costs to draw. With "plain" after
## the folder: the addon's own view, with none of the game's art.
##   godot --audio-driver Dummy --rendering-driver opengl3 --resolution 540x960 --path . --script tools/capture/capture_tat4d_walk.gd -- out_dir [plain]
## Needs a display (Xvfb will do).

const GAME := "res://scripts/garden/worlds/world_walk.tscn"
const PLAIN := "res://addons/tat4d/examples/walkabout/walk_view.tscn"

var _dir := ""
var _n := 0
var _view: Node3D


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	var t0 := Time.get_ticks_msec()
	_view = (load(PLAIN if args.has("plain") else GAME) as PackedScene).instantiate()
	if not "steered" in _view:
		print("FAIL capture: the view did not load")
		quit(1)
		return
	_view.steered = true
	root.add_child(_view)
	if not _view.is_open:
		await _view.opened
	print("open after %d ms" % (Time.get_ticks_msec() - t0))
	if _view.problem != "":
		print("FAIL capture: ", _view.problem)
		quit(1)
		return
	var world: T4DWalkWorld = _view.world
	var walker: T4DWalker = _view.walker
	await _until(func() -> bool: return world.is_ready_cube("long1|1,0,0"))
	await _frames(4)
	await _save("way_in")
	await _stand(Vector3(20, 0, 16.5), Vector3.RIGHT)
	await _save("doorway_open")
	await _stand(Vector3(12, 0, 14), Vector3.LEFT)
	await _save("shut_door")
	await _stand(Vector3(38, 0, 17), Vector3.RIGHT)
	await _until(func() -> bool: return world.here == "long1|1,0,0" and world.is_ready_cube("long1|2,0,0"))
	var stop: Dictionary = world.stations.filter(func(s: Dictionary) -> bool: return s["name"] == "Long Halt")[0]
	await _stand(stop["pad"] + Vector3(-6, 0, 1), Vector3.RIGHT)
	await _save("station")
	await _stand(stop["pad"], Vector3.RIGHT)
	await _save("station_buttons")
	_view.ride_to(world.stations.filter(func(s: Dictionary) -> bool: return s["name"] == "Tee Foot")[0]["address"])
	for m: float in [18.0, 40.0, 104.0, 112.0]:
		await _until(func() -> bool: return walker.rider.travelled > m)
		await _save("ride_%d_m" % int(m))
	await _until(func() -> bool: return walker.on_foot())
	await _frames(3)
	await _save("arrived")
	for t: Dictionary in world.times:
		print("cube %s: %.0f ms to build and dress, ready after %.0f ms, %d nodes" % [t["key"], t["build_ms"], t["ready_ms"], t["nodes"]])
	print("saved %d pictures in %s" % [_n, _dir])
	quit(0)


func _stand(pos: Vector3, dir: Vector3) -> void:
	_view.walker.put(pos, dir)
	_view.yaw = atan2(-dir.x, -dir.z)
	_view.figure.rotation.y = _view.yaw
	await _frames(12)


func _frames(n: int) -> void:
	for k in range(n):
		await process_frame


func _until(test: Callable, most := 8000) -> void:
	for k in range(most):
		if test.call():
			return
		await process_frame
	print("gave up waiting")


func _save(what: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	_n += 1
	root.get_texture().get_image().save_png("%s/%02d_%s.png" % [_dir, _n, what])
	print("%02d %s  in %s  cubes %d  draw calls %d  primitives %d  nodes %d" % [_n, what, _view.world.here, _view.world.loaded().size(),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
