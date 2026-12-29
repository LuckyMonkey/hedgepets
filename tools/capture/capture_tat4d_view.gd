extends SceneTree

## Pictures of the t@4D two-room view (addons/tat4d/examples/two_rooms/two_rooms_view.tscn), as a person on a phone
## would see it: inside amber, in the doorway, just through, inside teal, a shut gate, being turned back, the fall.
##   godot --audio-driver Dummy --rendering-driver opengl3 --resolution 1080x1920 --path . --script tools/capture/capture_tat4d_view.gd -- out_dir
## Needs a display (Xvfb will do). The traveller is walked with `steer`, the switches are the view's own.

const VIEW := "res://addons/tat4d/examples/two_rooms/two_rooms_view.tscn"
const MIDDLE := Vector3(5, 0.6, 5)

var _dir := ""
var _n := 0
var _place: Node3D


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	_dir = OS.get_cmdline_user_args()[0]
	DirAccess.make_dir_recursive_absolute(_dir)
	_place = (load(VIEW) as PackedScene).instantiate()
	root.add_child(_place)
	if not _place.is_open:
		await _place.opened
	var w: T4DWorld = _place.world
	_place._look = -PI * 0.5                             # behind a traveller who is about to walk east
	await _ticks(40)
	await _save("amber_inside")
	await _walk(Vector3(10.35, 0.6, 5), 400)             # in the sleeve, not yet through
	await _ticks(30)
	await _save("amber_doorway")
	_place.steer = Vector3(11.5, 0.6, 5)
	while w.crossings == 0:
		await physics_frame
	_place.steer = Vector3.INF
	await _ticks(2)
	await _save("teal_just_through")
	await _walk(MIDDLE, 400)
	await _ticks(30)
	await _save("teal_inside")
	_place._look += PI                                   # turn to face the door it came in by
	_place.toggle_floor()
	await _walk(Vector3(5, 0.6, 7.5), 400)
	await _ticks(30)
	await _save("refused_gate_shut")
	_place.toggle_gates()
	_place.steer = Vector3(5, 0.6, 11.5)
	var notes: int = _place.trace.size()
	var k := 0
	while _place.trace.size() == notes and k < 600:
		k += 1
		if _place.here().pose.origin.z > 10.5 and _n == 5:
			await _save("refused_past_the_open_gate")
		await physics_frame
	await _ticks(20)
	await _save("refused_turned_back")
	_place.toggle_gates()
	_place.toggle_floor()
	await _ticks(5)
	_place.steer = Vector3(5, 0.6, 11.5)
	while w.crossings == 1:
		await physics_frame
	await _walk(MIDDLE, 400)
	_place._look = PI * 0.25                             # looking at the hole in the floor
	await _ticks(30)
	await _save("amber_hole")
	_place.steer = Vector3(2, 0.6, 2)
	while w.crossings == 2:
		await physics_frame
	_place.steer = Vector3.INF
	await _ticks(12)
	await _save("teal_falling_in")
	await _ticks(100)
	await _save("teal_landed")
	print("saved %d pictures in %s" % [_n, _dir])
	quit(0)


func _ticks(n: int) -> void:
	for k in range(n):
		await physics_frame


func _walk(to: Vector3, most: int) -> void:
	_place.steer = to
	for k in range(most):
		await physics_frame
		var gap: Vector3 = _place.here().pose.origin - to
		if Vector2(gap.x, gap.z).length() < 0.2:
			break
	_place.steer = Vector3.INF


func _save(what: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	_n += 1
	root.get_texture().get_image().save_png("%s/%02d_%s.png" % [_dir, _n, what])
	print("%02d %s  %s" % [_n, what, _place.here().uri()])
