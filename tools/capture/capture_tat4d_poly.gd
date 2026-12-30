extends SceneTree

## Pictures of the t@4D polycube demo (addons/tat4d/examples/polycube/poly_view.tscn), and what each one costs to draw:
## the three maps from above, one world with its addresses, the ride before, at and after a port.
##   godot --audio-driver Dummy --rendering-driver opengl3 --resolution 720x1280 --path . --script tools/capture/capture_tat4d_poly.gd -- out_dir [pack folder]
## Needs a display (Xvfb will do).

const VIEW := "res://addons/tat4d/examples/polycube/poly_view.tscn"

var _dir := ""
var _n := 0
var _view: Node3D


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	_dir = args[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	_view = (load(VIEW) as PackedScene).instantiate()
	_view.options = {"mode": "overview", "map": "chain", "speed": "8"}
	if args.size() > 1:
		_view.options["packs"] = args[1]
	root.add_child(_view)
	if not _view.is_open:
		await _view.opened
	if _view.problem != "":
		print("FAIL capture: ", _view.problem)
		quit(1)
		return
	await _frames(20)
	await _save("map_chain")
	for id: String in ["ring", "tower"]:
		_view.open_map(id)
		await _view.opened
		await _frames(20)
		await _save("map_" + id)
	_view.open_map("chain")
	await _view.opened
	_view.set_mode("inspect")
	await _frames(30)
	await _save("one_world_addresses")
	_view.set_mode("ride")
	await _frames(40)
	await _save("ride_first_cube")
	await _until(func() -> bool: return _view.live_key != "" and _view.status()["next"]["metres"] < 30.0)
	await _save("ride_port_ahead_shows_next_world")
	await _until(func() -> bool: return _view.status()["next"]["metres"] < 7.0)
	await _save("ride_at_the_port")
	await _until(func() -> bool: return _view.handovers == 1)
	await _frames(3)
	await _save("ride_just_through")
	await _until(func() -> bool: return _view.status()["travelled"] > 100.0)
	await _save("ride_next_world")
	_view.source.slow = 3.0
	await _until(func() -> bool: return _view.status()["waiting"] != "" or _view.rider.done())
	await _frames(5)
	await _save("ride_held_at_a_gate")
	_view.source.slow = 0.0
	print("saved %d pictures in %s" % [_n, _dir])
	quit(0)


func _frames(n: int) -> void:
	for k in range(n):
		await process_frame


func _until(test: Callable, most := 6000) -> void:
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
	var s: Dictionary = _view.status()
	print("%02d %s  mode %s  %s  crossings %s  weight %s" % [_n, what, s["mode"], s.get("cube", ""), s.get("crossings", 0), s["weight"]])
