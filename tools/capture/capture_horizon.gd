extends SceneTree

## The garden's horizon, all the way round: a low camera looking out over the fence in eight directions (to where the
## real lawn ends and the 1:16 neighbourhood skybox carries on), and two frames from the middle of a turn. For finding seams
## between the two worlds. Pin the weather to see them at their worst: the clear days have the least fog.
##   HEDGEPETS_WEATHER=clear xvfb-run -a -s "-screen 0 540x960x24" godot --path . --audio-driver Dummy \
##     --rendering-driver opengl3 --resolution 540x960 --fixed-fps 60 --disable-vsync --script tools/capture/capture_horizon.gd
## HORIZON_OUT=dir (default /tmp/hedgepets-views)
const SEED := 20261014


func _init() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _view(g: Node, target: Vector3, yaw_deg: float, dist: float, elev_deg: float) -> void:
	g._target = target
	g._goal_target = target
	g._yaw = deg_to_rad(yaw_deg)
	g._goal_yaw = g._yaw
	g._elev = deg_to_rad(elev_deg)
	g._goal_elev = g._elev
	g._distance = dist
	g._goal_distance = dist
	g._place_camera()


func _run() -> void:
	var out := OS.get_environment("HORIZON_OUT") if OS.get_environment("HORIZON_OUT") != "" else "/tmp/hedgepets-views"
	DirAccess.make_dir_recursive_absolute(out)
	OS.set_environment("HEDGEPETS_FRESH", "1")
	OS.set_environment("HEDGEPETS_HOUR", "16.5")
	seed(SEED)
	Motion.speed = 0.0
	var g: Node = (load("res://garden.tscn") as PackedScene).instantiate()
	root.add_child(g)
	g.set_process_input(false)
	g.set_process_unhandled_input(false)
	while not g.is_built:
		await process_frame
	await _frames(30)
	# the camera stands on the side of the target given by the yaw and looks back across it: yaw 90 looks west
	var views := {"west": [Vector3(0.0, 0, 0.0), 90.0], "north": [Vector3(0.0, 0, -2.0), 0.0], "east": [Vector3(0.0, 0, 0.0), 270.0],
		"south": [Vector3(0.0, 0, 4.0), 180.0], "northwest": [Vector3(-2.0, 0, -2.0), 45.0], "southwest": [Vector3(-4.0, 0, 4.0), 135.0],
		"northeast": [Vector3(2.0, 0, -2.0), 315.0], "southeast": [Vector3(4.0, 0, 4.0), 225.0]}
	for name: String in views:
		var v: Array = views[name]
		_view(g, v[0], v[1], 12.0, 14.0)
		await _frames(12)
		root.get_texture().get_image().save_png(out.path_join("horizon_%s.png" % name))
		if name in ["west", "south"]:
			for i in range(4):                         # the same place a few frames into a fast turn
				_view(g, v[0], float(v[1]) + (i + 1) * 4.0, 12.0, 14.0)
				await process_frame
			root.get_texture().get_image().save_png(out.path_join("horizon_%s_turning.png" % name))
	print("horizon: %d views -> %s (%s)" % [views.size(), out, g.weather()])
	quit(0)
