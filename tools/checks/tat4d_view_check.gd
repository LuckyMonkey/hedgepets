extends SceneTree

## The way in to the t@4D two-room fixture that a person uses, and what they are shown there (no pictures: see
## tools/capture/capture_tat4d_view.gd for those). The web address that opens it and the ones that must not; then the
## view itself driven the way a thumb or a mouse drives it: walk with the ring through the east door, read the readout,
## look round with a second finger while walking, take the other room's floor away and be stopped by the gate, leave the gates open and be turned back with the
## reason on the screen, mend both and walk home; look round by dragging; and a way back out.
##   godot --headless --audio-driver Dummy --path . --script tools/checks/tat4d_view_check.gd --fixed-fps 60

const VIEW := "res://addons/tat4d/examples/two_rooms/two_rooms_view.tscn"
const SIDE_DOOR := "res://scripts/garden/side_door.gd"

var _failed := 0


func _init() -> void:
	call_deferred("_run")


func _want(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("FAIL: ", what)


func _run() -> void:
	var doors := _doors()
	var place: Node3D = (load(VIEW) as PackedScene).instantiate()
	root.add_child(place)
	if not place.is_open:
		await place.opened
	await _ticks(5)
	var w: T4DWorld = place.world
	var text: String = place.readout.text
	_want(text.contains("You are in the AMBER room.") and text.contains("Crossings so far: 0") and text.contains("East door: OPEN, to teal")
		and text.contains("Hole in the floor: OPEN, to teal"), "the readout at the start:\n%s" % text)
	var views := root.find_children("*", "SubViewport", true, false).size()
	_want(views == place.VIEWS and root.find_children("*", "Camera3D", true, false).size() == 1 + views and root.find_children("*", "WorldEnvironment", true, false).size() == 1, "not one camera, one more for each view through an opening, and one sky")
	for b: Button in [place.back_button, place.floor_button, place.gates_button, place.again_button]:
		_want(b.is_visible_in_tree() and b.size.x > 100.0 and b.size.y >= 80.0 and b.text != "" and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(b.get_global_rect()), "a button is missing, tiny or off the screen: %s %s" % [b.text, b.get_global_rect()])
	_want(place.back_button.text.contains("Back") and place.back_button.pressed.get_connections().size() == 1 and place.has_method("leave"), "no way back")

	# a thumb on the ring, pushed up: the camera starts behind the traveller facing the east door, so that is through it
	_touch(0, place.ring_centre, true)
	_drag(0, place.ring_centre - Vector2(0, place.ring_radius))
	await _ticks(2)
	_want(place.stick.distance_to(Vector2(0, -1)) < 0.01, "the ring didn't follow the thumb: %s" % place.stick)
	# a second finger, anywhere else, looks round while the first keeps walking (and then the look is put back)
	var began: float = place._look
	var elsewhere := root.get_visible_rect().size * Vector2(0.6, 0.5)
	_touch(1, elsewhere, true)
	_drag(1, elsewhere + Vector2(120, 0), Vector2(120, 0))
	await _ticks(2)
	_want(absf(place._look - began) > 0.2 and place.stick.distance_to(Vector2(0, -1)) < 0.01, "a second finger didn't look round while the first walked (%.2f to %.2f, stick %s)" % [began, place._look, place.stick])
	_drag(1, elsewhere, Vector2(-120, 0))
	_touch(1, elsewhere, false)
	await _ticks(2)
	_want(absf(place._look - began) < 0.001, "the look didn't come back (%.3f, was %.3f)" % [place._look, began])
	var ticks := await _until(func() -> bool: return w.crossings == 1, 400)
	_want(w.crossings == 1 and w.active == "teal", "the ring didn't walk through the east door (at %s)" % place.here().uri())
	_touch(0, place.ring_centre, false)
	await _ticks(40)
	_want(place.stick == Vector2.ZERO and place.traveller.velocity.length() < 0.05, "letting go of the ring didn't stop the traveller")
	text = place.readout.text
	_want(text.contains("You are in the TEAL room.") and text.contains("Crossings so far: 1") and text.contains("Last: Crossing 1: through the east door of amber, into teal.")
		and text.contains("South door: OPEN, to amber") and text.contains("Hole in the ceiling: one way, in only") and text.contains("tat4d://two_rooms/teal/"), "the readout after a crossing:\n%s" % text)

	# take amber's floor away (a tap on the switch): the gate shuts and says why, and the ring can't push through it
	await _tap(place.floor_button)
	await _ticks(3)
	_want(not place.has_floor("amber") and place.floor_button.text.contains("NO floor"), "the tap didn't take the floor away: %s" % place.floor_button.text)
	_want(place.readout.text.contains("South door: SHUT, because amber has no floor") and place.room("teal").is_shut("south") and place.room("teal").gate_mesh("south").visible, "the door didn't shut and say why:\n%s" % place.readout.text)
	_touch(0, place.ring_centre, true)
	_drag(0, place.ring_centre + Vector2(0, place.ring_radius))          # back the way it came: the camera turned with the crossing, so that is down
	await _ticks(300)
	var p: Vector3 = place.here().pose.origin
	_want(w.crossings == 1 and w.active == "teal" and place.trace.size() == 1 and p.z > 9.0 and p.z < 10.0, "the shut gate didn't hold (at %s)" % place.here().uri())

	# leave the gates open: the world itself refuses, the traveller is put back, and the screen says why
	await _tap(place.gates_button)
	_want(not place.gates_work and place.gates_button.text.contains("LEFT OPEN"), "the tap didn't open the gates")
	await _until(func() -> bool: return place.trace.size() == 2, 300)
	_want(place.trace.size() == 2 and place.trace[-1]["what"] == "turned back" and w.crossings == 1 and w.active == "teal", "wasn't turned back with the gates open (at %s)" % place.here().uri())
	await _ticks(2)
	text = place.readout.text
	_want(text.contains("Last: Turned back: you went through the south door, but amber has no floor.") and text.contains("You are in the TEAL room.") and text.contains("Crossings so far: 1"), "the readout after being turned back:\n%s" % text)
	_touch(0, place.ring_centre, false)

	# mend both; the same push goes through, and home is amber again
	await _tap(place.gates_button)
	await _tap(place.floor_button)
	await _ticks(3)
	_want(place.gates_work and place.has_floor("amber") and place.readout.text.contains("South door: OPEN, to amber"), "mending didn't open the door:\n%s" % place.readout.text)
	_touch(0, place.ring_centre, true)
	_drag(0, place.ring_centre + Vector2(0, place.ring_radius))
	await _until(func() -> bool: return w.crossings == 2, 400)
	_touch(0, place.ring_centre, false)
	_want(w.crossings == 2 and w.active == "amber" and place.readout.text.contains("Crossings so far: 2"), "couldn't walk home (at %s)" % place.here().uri())

	# looking round: a mouse drag away from the ring and the buttons turns the camera and tips it, and doesn't walk
	await _ticks(40)
	var look: float = place._look
	var tip: float = place.pitch
	var middle := root.get_visible_rect().size * Vector2(0.5, 0.55)
	_mouse(middle, true)
	_mouse_move(middle + Vector2(200, 60), Vector2(200, 60))
	_mouse(middle + Vector2(200, 60), false)
	await _ticks(3)
	_want(absf(place._look - look) > 0.3 and place.pitch > tip + 0.05 and place.stick == Vector2.ZERO, "a drag didn't look round (%.2f to %.2f)" % [look, place._look])
	var eye: Vector3 = w.address_of(place._cam.global_transform, place.cam_room).pose.origin       # (it may not have come through the door behind you yet)
	_want(eye.x > 0.0 and eye.x < 10.0 and eye.z > 0.0 and eye.z < 10.0 and eye.y > 0.0, "the camera is outside its room (%s in %s)" % [eye, place.cam_room])
	print("doors: %d addresses, ?tat4d=1 opens the fixture and nothing else does" % doors)
	print("view: ring through the east door in %d ticks; gate held; turned back once with the reason shown; home; %d crossings, %d notes" % [ticks, w.crossings, place.trace.size()])
	print("PASS tat4d_view_check" if _failed == 0 else "%d failed" % _failed)
	quit(1 if _failed > 0 else 0)


## Which web addresses open what.
func _doors() -> int:
	var door: GDScript = load(SIDE_DOOR)
	var cases := {
		"": "", "?": "", "?detail=low": "", "?debug": "", "?tat4d=0": "", "?nottat4d=1": "", "?x=tat4d": "",
		"?tat4d=1": door.TAT4D, "?tat4d": door.TAT4D, "?detail=low&tat4d=1": door.TAT4D, "?tat4d=1&detail=low": door.TAT4D,
		"?viewer": door.VIEWER, "?viewer&detail=low": door.VIEWER,
	}
	for q: String in cases:
		_want(door.scene_for(q) == cases[q], "%s opens %s" % [q, door.scene_for(q)])
	_want(door.TAT4D == VIEW and ResourceLoader.exists(door.TAT4D) and ResourceLoader.exists(door.VIEWER), "a side door leads to a scene that isn't there")
	return cases.size()


func _ticks(n: int) -> void:
	for k in range(n):
		await physics_frame


func _until(done: Callable, most: int) -> int:
	for k in range(most):
		if done.call():
			return k
		await physics_frame
	return most


func _touch(index: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = at
	e.pressed = down
	root.push_input(e, true)


func _drag(index: int, at: Vector2, by := Vector2.ZERO) -> void:
	var e := InputEventScreenDrag.new()
	e.index = index
	e.position = at
	e.relative = by
	root.push_input(e, true)


func _mouse(at: Vector2, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = at
	e.global_position = at
	e.pressed = down
	root.push_input(e, true)


func _mouse_move(at: Vector2, by: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.relative = by
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e, true)


## A tap on a button, as the screen gives it: press and let go in the middle of it.
func _tap(b: Button) -> void:
	var at := b.get_global_rect().get_center()
	_mouse(at, true)
	await process_frame
	_mouse(at, false)
	await process_frame
