extends SceneTree

## Pictures of the habitats (scripts/garden/habitats/), from where the game's own camera would be.
##   godot --path . --audio-driver Dummy --resolution 540x960 --fixed-fps 30 --script tools/capture/capture_habitats.gd -- blocks out_dir [shot,shot]
## A shot is "habitat:x:z:yaw:pitch[:walk seconds, out or grid]" (degrees; metres in the habitat), or "-" for the usual set. With walk
## seconds the pet walks the way it faces first, and a frame is saved every half second.
const SETS := {
	"blocks": ["trailhead:12:5:-90:-17", "oaks:14:6:0:-12", "ferns:14:12:-90:-14", "clearing:4:12:-140:-16", "pond:9:7:-110:-16", "burrow:32:5:-90:-14", "root:21.6:15:-90:-38", "sky:6:5:-90:-8"],
	"ball": ["oak:0:-5:0:-12", "oak:4:-9:60:0", "meadow:0:-6:0:-10", "ferns:0:-6:20:-5", "frost:0:-6:-20:-8", "oak:0:6:0:-12"],
}


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	OS.set_environment("HEDGEPETS_FRESH", "1")
	OS.set_environment("HEDGEPETS_NO_PREBUILD", "1")
	var args := OS.get_cmdline_user_args()
	var which: String = args[0]
	var dir: String = args[1]
	DirAccess.make_dir_recursive_absolute(dir)
	var garden: Node = (load("res://garden.tscn") as PackedScene).instantiate()
	root.add_child(garden)
	while not garden.is_built:
		await process_frame
	garden.game.pet_state[garden.roster[0].pet_name] = "resident"
	garden.set_pet_mode(garden.node_for(garden.roster[0]), "roam", true)
	if which == "den":                                   # the tunnels' mouths; a shot is a yaw in degrees
		await garden.den.enter()
		for yaw: String in args[2].split(","):
			garden.den._goal_yaw = deg_to_rad(float(yaw))
			for k in range(40):
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/den_%s.png" % [dir, yaw])
		quit(0)
		return
	var place: Node = garden.den.way_to(which)
	var t0 := Time.get_ticks_msec()
	await place.enter()
	print("entered in %d ms" % (Time.get_ticks_msec() - t0))
	for k in range(20):
		await process_frame
	place.set_process_unhandled_input(false)
	var shots: Array = SETS[which] if args.size() < 3 or args[2] == "-" else Array(args[2].split(","))
	var n := 0
	for s: String in shots:
		var a := s.split(":")
		if a[0] != place.world.active:
			await place.world.open(a[0])
		while not place.world.graph.neighbours(a[0]).all(place.world.is_ready_for):
			await process_frame
		place.put(float(a[1]), float(a[2]), deg_to_rad(float(a[3])))
		place.pitch = deg_to_rad(float(a[4]))
		place._title.text = place.world.node_of(a[0]).title
		var extra := a[5] if a.size() > 5 else ""
		place.from_outside = extra == "out"
		if which == "blocks":
			place._grid_on = extra == "grid"
			place._outline()
		for k in range(12):
			await process_frame
		await _save(place, dir, n, a[0])
		if float(extra) > 0.0:
			for k in range(int(float(extra) * 2.0)):
				for j in range(15):
					place.goal = place.at + Vector3(-sin(place.yaw), 0, -cos(place.yaw)) * 3.0
					place._since_look = 0.0
					await process_frame
				await _save(place, dir, n, "%s_%02d" % [a[0], k])
		n += 1
	quit(0)


func _save(place: Node, dir: String, n: int, name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%02d_%s.png" % [dir, n, name])
	print("%02d %s: in %s, camera in %s, %d views, %d draws, %dk primitives" % [n, name, place.world.active, place.cam_habitat, place.live_views(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
