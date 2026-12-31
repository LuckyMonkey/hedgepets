extends Node3D

## Walk about in a world made of giant cubes, and ride its rails from station to station. The worlds come from a cube
## pack fetched while this runs (a folder, or an address beside the web build); only the cube you are in and those one
## doorway away are ever there. Nothing of any game is used: a host with something better to look at extends this and
## overrides _figure(), _light() and _dress() (HedgePets does).
##
## Walk with the ring (bottom left) or WASD / arrows, drag anywhere else to look round. At a station there is a button
## for every other station you can ride to; a cart waits a moment at each one on its way, and you may get off there.
##
## Options (the page's query on the web, `-- key=value` at a desk, or `options` set before it enters the tree):
##   map=first|turned   packs=<folder or address of the pack>   slow=<seconds added to every fetch>
##   godot --path . res://addons/tat4d/examples/walkabout/walk_view.tscn -- map=turned
## Checked by tools/checks/tat4d_walk_check.gd. On the web the page can read window.tat4d_walk.

signal opened

const INK := Color(0.13, 0.12, 0.10)
const PAPER := Color(0.96, 0.94, 0.88, 0.92)
const BOOM := 6.5
const MAP_IDS := ["first", "turned"]
const NO_POINTER := -99
const MOUSE := -2

var options := {}
var world: T4DWalkWorld
var walker: T4DWalker
var source: T4DPackSource
var figure: Node3D                       # who you see walking; it faces -Z
var cart: Node3D
var cam: Camera3D
var map_id := "first"
var is_open := false
var problem := ""
var steered := false                     # true: whoever set it moves the walker (a check, a film), not the hands
var stick := Vector2.ZERO
var yaw := 0.0                           # which way the camera looks (0: toward -Z)
var pitch := 0.3
var readout: Label
var rides: HFlowContainer                # a button for each place you can ride to, or for getting off
var last := ""
var elbow_room := 0.4                    # how far the camera keeps from what it would hit; more where walls are overgrown
var _boom := BOOM
var _since_look := 9.0
var _ring: Control
var _ring_centre := Vector2.ZERO
var _ring_radius := 150.0
var _stick_pointer := NO_POINTER
var _look_pointers := {}
var _offered := "?"
var _told := ""


func _ready() -> void:
	var pairs: PackedStringArray = OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		pairs = str(JavaScriptBridge.eval("location.search")).trim_prefix("?").split("&", false)
	for pair: String in pairs:
		if pair.contains("=") and not options.has(pair.get_slice("=", 0)):
			options[pair.get_slice("=", 0)] = pair.get_slice("=", 1)
	source = T4DPackSource.new()
	source.base = str(options.get("packs", _default_packs()))
	source.slow = float(options.get("slow", 0.0))
	add_child(source)
	world = T4DWalkWorld.new()
	world.name = "World"
	world.dress = _dress
	add_child(world)
	world.entered.connect(func(k: String, _from: String) -> void: last = "You are in %s." % k.replace("|", ":"))
	walker = T4DWalker.new()
	walker.process_physics_priority = -1
	add_child(walker)
	walker.boarded.connect(func(s: Dictionary) -> void: last = "On the rails from %s to %s." % [s["name"], walker.bound["name"]])
	walker.left.connect(func(s: Dictionary) -> void: last = "You got off at %s." % s["name"])
	figure = _figure()
	add_child(figure)
	cart = _cart()
	cart.visible = false
	add_child(cart)
	cam = Camera3D.new()
	cam.fov = 70.0
	cam.far = 220.0
	add_child(cam)
	cam.make_current()
	_light()
	_glass()
	open_map(str(options.get("map", "first")))


func _default_packs() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("new URL('tat4d_packs/walkabout/', location.href).href"))
	return ProjectSettings.globalize_path("res://").path_join("deploy/web/tat4d_packs/walkabout")


func open_map(id: String) -> void:
	is_open = false
	map_id = id
	walker.world = null
	_offered = "?"
	last = "Opening %s." % id
	await get_tree().process_frame                       # so that whoever asked can wait for `opened`, however fast the pack answers
	problem = await world.open(source, id)
	if problem != "":
		last = "This world could not be opened: %s." % problem
		print("tat4d walk: ", last)
		opened.emit()
		return
	var s := world.start()
	walker.put(s["pos"], s["dir"])
	yaw = atan2(-s["dir"].x, -s["dir"].z)
	walker.world = world
	while not world.is_ready_cube(world.here):
		await world.cube_ready
	is_open = true
	last = "Walk where you like."
	opened.emit()


func leave() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.href = location.pathname")
		return
	var main := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main != "" and main != scene_file_path:
		get_tree().change_scene_to_file(main)
	else:
		get_tree().quit()


# ------------------------------------------------------------------ what a host may do better
func _dress(node: Node3D, info: Dictionary) -> void:
	T4DPlainCube.paint(node, info)


func _figure() -> Node3D:
	var m := MeshInstance3D.new()
	m.mesh = CapsuleMesh.new()
	m.mesh.radius = T4DWalker.RADIUS
	m.mesh.height = T4DWalker.TALL
	m.material_override = T4DPlainCube.material(Color("f0ebdc"))
	m.position.y = T4DWalker.TALL * 0.5
	var n := Node3D.new()
	n.add_child(m)
	return n


## Something flat to stand on, on the rails. Faces -Z.
func _cart() -> Node3D:
	var n := Node3D.new()
	T4DPlainCube.blocks(n, "Deck", [[Transform3D(Basis.IDENTITY, Vector3(0, 0.3, 0)), Vector3(1.5, 0.12, 2.1)]], Color("a47c50"))
	T4DPlainCube.blocks(n, "Wheels", [[Transform3D(Basis.IDENTITY, Vector3(0, 0.17, -0.65)), Vector3(1.25, 0.22, 0.22)], [Transform3D(Basis.IDENTITY, Vector3(0, 0.17, 0.65)), Vector3(1.25, 0.22, 0.22)]], Color("54402c"))
	return n


func _light() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("cfdfe6")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


# ------------------------------------------------------------------ each frame
func _physics_process(_delta: float) -> void:
	var k := Vector2(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))) + stick
	if not steered:
		walker.wish = Basis(Vector3.UP, yaw) * Vector3(k.x, 0, k.y)


func _process(delta: float) -> void:
	_since_look += delta
	if world.map != null:
		_pose(delta)
		_aim(delta)
	_offer()
	_say()


func _pose(delta: float) -> void:
	var up := 0.0
	var on_cart := walker.mode == T4DWalker.RIDE or walker.mode == T4DWalker.BOARDING or walker.mode == T4DWalker.LEAVING
	if walker.mode == T4DWalker.RIDE:
		up = 0.36
	elif on_cart:
		up = 0.36 * (walker._t if walker.mode == T4DWalker.BOARDING else 1.0 - walker._t)
	var want := atan2(-walker.heading.x, -walker.heading.z)
	figure.global_position = walker.global_position + Vector3.UP * up
	figure.rotation.y = want if walker.mode == T4DWalker.RIDE else lerp_angle(figure.rotation.y, want, clampf(delta * 9.0, 0.0, 1.0))
	cart.visible = on_cart
	if walker.mode == T4DWalker.RIDE:
		cart.global_position = walker.global_position
		cart.rotation.y = want
	elif walker.mode == T4DWalker.BOARDING:
		cart.global_position = walker.station["track"]
		cart.rotation.y = want
	if _since_look > 1.5 and (walker.mode == T4DWalker.RIDE or walker.velocity.length() > 1.0):
		yaw = lerp_angle(yaw, want, clampf(delta * (2.0 if walker.mode == T4DWalker.RIDE else 0.8), 0.0, 1.0))


func _aim(delta: float) -> void:
	var head := figure.global_position + Vector3.UP * 1.3
	var away := Basis(Vector3.UP, yaw) * Vector3(0, sin(pitch), cos(pitch))
	var want := BOOM
	var ask := PhysicsRayQueryParameters3D.create(head, head + away * (BOOM + elbow_room), 1, [walker.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(ask)
	if not hit.is_empty():
		want = clampf(head.distance_to(hit["position"]) - elbow_room, 0.6, BOOM)
	_boom = want if want < _boom else move_toward(_boom, want, 5.0 * delta)
	cam.look_at_from_position(head + away * _boom, head + Vector3.UP * 0.4)


# ------------------------------------------------------------------ stations: a button for each thing you can do here
func _offer() -> void:
	var key := ""
	if is_open:
		var at := walker.can_board()
		key = "board " + at["address"] if not at.is_empty() else ("off " + walker.station["address"] if walker.mode == T4DWalker.RIDE and not walker.station.is_empty() and walker.station != walker.bound else "")
	if key == _offered:
		return
	_offered = key
	for c: Node in rides.get_children():
		c.queue_free()
	if key.begins_with("board "):
		var at := world.station_at(key.trim_prefix("board "))
		for s: Dictionary in world.stations:
			if s != at and not world.line(at, s).is_empty():
				_button(rides, "Ride to " + s["name"], func() -> void: ride_to(s["address"]))
	elif key != "":
		_button(rides, "Get off at " + walker.station["name"], get_off)


func ride_to(address: String) -> String:
	var why := walker.board(address)
	if why != "":
		last = why[0].to_upper() + why.substr(1) + "."
	return why


func get_off() -> String:
	var why := walker.leave()
	if why != "":
		last = why[0].to_upper() + why.substr(1) + "."
	return why


# ------------------------------------------------------------------ the glass
func _glass() -> void:
	var over := CanvasLayer.new()
	add_child(over)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.set_corner_radius_all(14)
	paper.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", paper)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 12)
	over.add_child(panel)
	readout = Label.new()
	readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.add_theme_color_override("font_color", INK)
	readout.add_theme_font_size_override("font_size", 26)
	panel.add_child(readout)
	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(func() -> void:
		_ring.draw_circle(_ring_centre, _ring_radius, Color(1, 1, 1, 0.28))
		_ring.draw_arc(_ring_centre, _ring_radius, 0, TAU, 48, Color(INK, 0.75), maxf(_ring_radius * 0.04, 2.0), true)
		_ring.draw_circle(_ring_centre + stick * _ring_radius, _ring_radius * 0.38, Color(INK, 0.8)))
	over.add_child(_ring)
	rides = _row(over)
	var row := _row(over)
	_button(row, "Other world", func() -> void: open_map(MAP_IDS[(MAP_IDS.find(map_id) + 1) % MAP_IDS.size()]))
	_button(row, "< Back", leave)
	get_viewport().size_changed.connect(_lay_out)
	_lay_out()


func _row(over: CanvasLayer) -> HFlowContainer:
	var r := HFlowContainer.new()
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.alignment = FlowContainer.ALIGNMENT_END
	r.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	r.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	r.grow_vertical = Control.GROW_DIRECTION_BEGIN
	over.add_child(r)
	return r


func _button(to: Control, text: String, does: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(250, 92)
	b.add_theme_font_size_override("font_size", 28)
	b.pressed.connect(does)
	to.add_child(b)
	return b


func _lay_out() -> void:
	var size := get_viewport().get_visible_rect().size
	_ring_radius = 0.14 * minf(size.x, size.y * 0.6)
	_ring_centre = Vector2(24.0 + _ring_radius * 1.3, size.y - 24.0 - _ring_radius * 1.3)
	var wide := maxf(size.x - _ring_centre.x - _ring_radius * 1.5 - 24.0, 260.0)
	var rows := rides.get_parent().get_children().filter(func(c: Node) -> bool: return c is HFlowContainer)
	for i in range(rows.size()):
		var r: Control = rows[i]
		r.custom_minimum_size = Vector2(wide, 0)
		r.offset_right = -24.0
		r.offset_bottom = -24.0 - (130.0 if i == 0 else 0.0)
		r.offset_left = r.offset_right - wide
		r.offset_top = r.offset_bottom
	_ring.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_pointer(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_moved(event.index, event.position, event.relative)
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION and event.button_index == MOUSE_BUTTON_LEFT:
		_pointer(MOUSE, event.position, event.pressed)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		_moved(MOUSE, event.position, event.relative)


func _pointer(id: int, at: Vector2, down: bool) -> void:
	if down:
		if _stick_pointer == NO_POINTER and at.distance_to(_ring_centre) <= _ring_radius * 1.4:
			_stick_pointer = id
			_moved(id, at, Vector2.ZERO)
		else:
			_look_pointers[id] = true
	elif id == _stick_pointer:
		_stick_pointer = NO_POINTER
		stick = Vector2.ZERO
		_ring.queue_redraw()
	else:
		_look_pointers.erase(id)


func _moved(id: int, at: Vector2, by: Vector2) -> void:
	if id == _stick_pointer:
		stick = ((at - _ring_centre) / _ring_radius).limit_length(1.0)
		_ring.queue_redraw()
	elif _look_pointers.has(id):
		var across := maxf(get_viewport().get_visible_rect().size.x, 1.0)
		yaw -= by.x / across * 4.0
		pitch = clampf(pitch + by.y / across * 2.5, 0.05, 1.3)
		_since_look = 0.0


func _say() -> void:
	var lines := ["t@4D: walking in worlds made of giant cubes (a test, not the game)"]
	if is_open:
		var what := "On foot."
		if walker.mode == T4DWalker.RIDE:
			what = "Waiting: the way ahead is %s." % walker.held if walker.held != "" else ("At %s." % walker.station["name"] if not walker.station.is_empty() else "Riding to %s." % walker.bound["name"])
		elif walker.mode != T4DWalker.WALK:
			what = "Getting on." if walker.mode == T4DWalker.BOARDING else "Getting off."
		elif not walker.can_board().is_empty():
			what = "At %s. You can ride from here." % walker.can_board()["name"]
		lines.append("%s %s  %d cubes here of %d." % [what, world.here.replace("|", ":"), world.loaded().size(), world.doors.size()])
	lines.append(last)
	var text := "\n".join(lines)
	if text == _told:
		return
	_told = text
	readout.text = text
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.tat4d_walk = %s" % JSON.stringify({"open": is_open, "problem": problem, "map": map_id, "here": world.here, "loaded": world.loaded(), "lines": lines}))
