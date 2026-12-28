class_name HabitatPlace
extends Elsewhere

## A place made of habitats joined by openings (addons/tat4d), walked as a hedgepet with the camera behind it. You can see
## through each opening into the next habitat, and walk through. What a habitat is, and how you move about in it, is up to
## the subclass: block_woods.gd (woods in Tetris shapes) and ball_woods.gd (woods round the inside of a ball).
##
## Tap somewhere to walk there, drag to look around; or the arrow keys / WASD, and Shift to run.
##
## The camera can be in one habitat while the pet is already in the next. It stays behind, looking through the opening,
## until it goes through itself, so there's no cut. (_place_camera, _show_views)

const WALK := 2.7
const RUN := 4.6
const PIVOT := 0.8                       # the camera looks at this height over the pet
const GIRTH := 0.4                       # half as wide as a pet
const FAR := 90.0
const GROW_US := 6000                    # building next door while you walk: at most this much of a frame
const NOTE_AT := Vector2(90, 150)

var world: T4DWorld
var pet: HedgePetNode
var at := Vector3.ZERO                   # the pet's feet (global)
var vel := Vector3.ZERO
var goal := Vector3.INF                  # where a tap sent it
var yaw := 0.0
var pitch := -0.3
var dist := 4.4
var cam_habitat := ""                    # where the camera is: the pet's habitat, or the one it just left
var _dist_now := 4.4
var _heading_now := 0.0
var _views: Array[T4DPortalView] = []
var _growing := false
var _seen := Transform3D.IDENTITY         # from the habitat the camera is still in to the one the pet is in
var _press := Vector2.INF
var _moved := false
var _since_look := 9.0
var _told := false
var _note: Label                         # (the garden's toasts are put away with the garden)
var _sun: DirectionalLight3D
var from_outside := false                # 🔭: the whole habitat, seen from outside it
var _spin := 0.6
var _outside_air := {}                   # habitat -> its air without the haze


# ------------------------------------------------------------------ for the subclass to fill in
func make_graph() -> T4DGraph:
	return T4DGraph.new()


## Build a habitat: a Node3D with `air` (Environment) and `title` (String).
func make_habitat(_id: String) -> Node3D:
	return null


## What a habitat looks like (HabitatArt.air).
func look_of(_id: String) -> Dictionary:
	return {}


func start_habitat() -> String:
	return ""


## Put the pet at the start: set `at`, and _face() it somewhere.
func place_pet() -> void:
	pass


## Move the pet for this frame: `wish` is where it wants to go (global, level, length 0..1). Changes `at` and `vel`.
func move(_wish: Vector3, _speed: float, _delta: float) -> void:
	pass


## How far back from `pivot` toward `want` the camera can go, 0..1.
func camera_reach(_pivot: Vector3, _want: Vector3) -> float:
	return 1.0


## Stand a few steps in front of an opening, facing it.
func approach(_socket_id: String) -> void:
	pass


## Where a tap's ray meets the ground, or an opening (then just beyond it). INF: nowhere.
func ground_under(_from: Vector3, _dir: Vector3) -> Vector3:
	return Vector3.INF


## Where to look at the whole habitat from outside: [its middle (global), how far off].
func whole() -> Array:
	return [at, 30.0]


func muffle() -> Vector2:
	return Vector2(2400.0, -10.0)                        # the garden's birds, a long way up


# ------------------------------------------------------------------ building
func setup(g: Node3D) -> void:
	super.setup(g)
	cam = Camera3D.new()
	cam.fov = 66.0
	cam.near = 0.06
	cam.far = FAR
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	add_child(cam)
	_note = Label.new()
	_note.position = NOTE_AT
	_note.size = Vector2(900, 0)
	_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.add_theme_font_size_override("font_size", 40)
	_note.add_theme_color_override("font_outline_color", Color(0.15, 0.12, 0.08, 0.6))
	_note.add_theme_constant_override("outline_size", 10)
	_note.visible = false
	_ui.add_child(_note)
	_corner_button("🔭", 0, func() -> void: _step_outside(not from_outside))


## Out to look at the whole habitat, or back in.
func _step_outside(out: bool) -> void:
	fade(func() -> void: from_outside = out, 0.18, 0.3)


## Joins that can't be made are said out loud, and left out.
func _report(wrong: String) -> void:
	if wrong != "":
		push_error("%s: %s" % [title_text(), wrong])


func _corner_button(text: String, row: int, pressed: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.flat = true
	b.add_theme_font_size_override("font_size", 56)
	b.position = Vector2(940, 1660 - row * 120)
	b.custom_minimum_size = Vector2(110, 110)
	b.pressed.connect(pressed)
	_ui.add_child(b)


func build_steps() -> Array:
	return [["Digging the way down", _build_world], ["Growing the first of it", _build_first], ["And what's next to it", _build_next]]


func _build_world() -> void:
	world = T4DWorld.new()
	world.name = "Habitats"
	world.graph = make_graph()
	world.builder = _make
	add_child(world)
	world.entered.connect(_on_entered)
	_sun = HabitatArt.sun_light()
	add_child(_sun)
	for k in range(2):
		var v := T4DPortalView.new()
		add_child(v)
		_views.append(v)


## A habitat, and in each of its openings the colour of the air beyond (for when no view is on it).
func _make(id: String) -> Node3D:
	var n: Node3D = await make_habitat(id)
	for s: T4DSocket in world.graph.sockets_of(id):
		var e := world.graph.edge(id, s.id)
		if not e.is_empty():
			var still := T4DPortalView.still(s.size, look_of(e["to"])["low"])
			still.transform = T4DPortalView.facing_in(s.frame)
			n.add_child(still)
	return n


## Next door is built while you walk, a little each frame, beginning behind the opening you're nearest to.
func _grow_next() -> void:
	if _growing or world.graph.neighbours(world.active).all(world.is_ready_for):
		return
	_growing = true
	var first := ""
	var near := INF
	for s: T4DSocket in world.graph.sockets_of(world.active):
		var e := world.graph.edge(world.active, s.id)
		var d := world.socket_frame(world.active, s.id).origin.distance_to(at)
		if not e.is_empty() and d < near and not world.is_ready_for(e["to"]):
			near = d
			first = e["to"]
	Slicer.active = true
	Slicer.budget_us = GROW_US
	await world.prepare(first)
	if Slicer.budget_us == GROW_US:                      # (somewhere else may be building by now, and slicing too)
		Slicer.active = false
	_growing = false


func quality_tier_changed(_tier: String) -> void:
	if _sun != null:
		_sun.shadow_enabled = false                      # (the high tier gives every sun shadows)


func _build_first() -> void:
	await world.open(start_habitat())


func _build_next() -> void:
	for h: String in world.graph.neighbours(world.active):
		await world.prepare(h)


# ------------------------------------------------------------------ a visit
func _arrive() -> void:
	pet = _pick_pet()
	borrow(pet)
	pet.set_sleeping(false)
	pet.look_point = Vector3.INF
	if world.active != start_habitat():
		await world.open(start_habitat())
	from_outside = false
	pitch = -0.3
	place_pet()
	_on_entered(world.active, "")
	_pose_pet(0.0)
	_place_camera(1.0)
	if not _told:
		_told = true
		_note.text = "Tap to walk there. Drag to look around."
		Motion.slide_in(_note, NOTE_AT, Vector2(0, -18))
		var t := Motion.channel(_note, "hold")
		t.tween_interval(Motion._d(6.0))
		t.tween_property(_note, "modulate:a", 0.0, Motion._d(Motion.SLOW))


func _depart() -> void:
	for v in _views:
		v.let_go()
	goal = Vector3.INF
	_press = Vector2.INF
	pet.rotation = Vector3.ZERO
	pet.walking = 0.0


## Whoever's following you, or someone who lives here, or Gerald.
func _pick_pet() -> HedgePetNode:
	const ABOUT := ["roam", "peek", "away", "leave"]
	for name: String in garden.game.following:
		var n: HedgePetNode = garden.game.node_by_name(name)
		if n != null and garden.pet_mode(n) in ABOUT:
			return n
	for p: CharacterArtProfile in garden.roster:
		if garden.game.pet_state.get(p.pet_name, "") == "resident":
			var n: HedgePetNode = garden.node_for(p)
			if garden.pet_mode(n) in ABOUT:
				return n
	return garden.node_for(garden.roster[0])


## Stand still, facing `facing`, with the camera behind.
func _face(facing: float) -> void:
	vel = Vector3.ZERO
	goal = Vector3.INF
	yaw = facing
	_heading_now = facing
	_dist_now = dist


func _on_entered(habitat: String, _from: String) -> void:
	_title.text = world.node_of(habitat).get("title")
	Telemetry.event("habitat", {"place": name, "to": habitat})


func _process(delta: float) -> void:
	if pet == null or world.active == "" or not world.is_ready_for(world.active):
		return
	_since_look += delta
	var wish := _wish()
	var was := at
	move(wish, RUN if Input.is_key_pressed(KEY_SHIFT) else WALK, delta)
	var body := Vector3(0, 0.5, 0)                       # (its feet are right on the bottom edge of an opening)
	var gone := world.travel(was + body, at + body)
	if not gone.is_empty():
		_carry(gone["map"])
	_pose_pet(delta)
	if from_outside:
		_look_from_outside(delta)
	else:
		_place_camera(delta)
	_show_views()
	_grow_next()


## Everything about the traveller that's a place or a direction goes through the opening with it.
func _carry(map: Transform3D) -> void:
	at = map * at
	vel = map.basis * vel
	if goal != Vector3.INF:
		goal = map * goal
	var turned := atan2(map.basis.z.x, map.basis.z.z)
	yaw += turned
	_heading_now += turned
	carried()


## The pet has just been carried into another habitat: `at` is there now.
func carried() -> void:
	pass


## Keys (relative to the camera), or toward where you tapped.
func _wish() -> Vector3:
	var k := Vector2(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	if k != Vector2.ZERO:
		goal = Vector3.INF
		return Vector3(k.x, 0, k.y).normalized().rotated(Vector3.UP, yaw)
	if goal == Vector3.INF:
		return Vector3.ZERO
	var to := goal - at
	to.y = 0.0
	if to.length() < 0.25:
		goal = Vector3.INF
		return Vector3.ZERO
	return to.normalized() * clampf(to.length() / 0.8, 0.35, 1.0)


func _pose_pet(delta: float) -> void:
	var level := Vector3(vel.x, 0, vel.z)
	if level.length() > 0.2:
		var want := atan2(-level.x, -level.z)
		_heading_now = lerp_angle(_heading_now, want, clampf(delta * 9.0, 0.0, 1.0))
		if _since_look > 1.2:                            # the camera drifts round behind it, unless you're looking about
			yaw = lerp_angle(yaw, _heading_now, clampf(delta * 1.3, 0.0, 1.0))
	pet.global_position = at
	pet.rotation = Vector3(0, _heading_now + PI * 0.5, 0)     # (a pet faces +x)
	pet.walking = move_toward(pet.walking, clampf(level.length() / WALK, 0.0, 1.0), delta * 5.0)


# ------------------------------------------------------------------ the camera
func _place_camera(delta: float) -> void:
	var pivot := at + Vector3(0, PIVOT, 0)
	var turn := Basis.from_euler(Vector3(pitch, yaw, 0))
	var back := turn.z * dist
	var room := camera_reach(pivot, pivot + back) * dist
	_dist_now = room if room < _dist_now else lerpf(_dist_now, room, clampf(delta * 3.0, 0.0, 1.0))
	var pose := Transform3D(turn, pivot + turn.z * maxf(_dist_now, 0.35))
	cam_habitat = world.active
	_seen = Transform3D.IDENTITY
	for s: T4DSocket in world.graph.sockets_of(world.active):      # the camera hasn't come through yet: it's still over there
		if s.in_line(world.node_of(world.active).to_local(pose.origin), 0.0, 0.12):
			var there := world.beyond(s.id)
			if not there.is_empty():
				pose = (there["map"] as Transform3D) * pose
				cam_habitat = there["habitat"]
				_seen = (there["map"] as Transform3D).affine_inverse()
				break
	cam.global_transform = pose
	cam.environment = world.node_of(cam_habitat).get("air")


func _look_from_outside(delta: float) -> void:
	_spin += delta * 0.12
	var w := whole()
	cam_habitat = world.active
	cam.global_position = (w[0] as Vector3) + Vector3(sin(_spin), 0.75, cos(_spin)).normalized() * (w[1] as float)
	cam.look_at(w[0])
	if not _outside_air.has(cam_habitat):
		var clear := (world.node_of(cam_habitat).get("air") as Environment).duplicate() as Environment
		clear.fog_density = 0.0                          # (switched off, every material would compile again: seconds, on a phone)
		if clear.sky != null:                            # and nothing but sky round it
			clear.sky = clear.sky.duplicate()
			clear.sky.sky_material = clear.sky.sky_material.duplicate()
			(clear.sky.sky_material as ShaderMaterial).set_shader_parameter("woods", 0.0)
		_outside_air[cam_habitat] = clear
	cam.environment = _outside_air[cam_habitat]


## Openings the camera can see from where it is: [{key, frame, size, map, habitat, area}], biggest on screen first.
func _in_view() -> Array:
	var out := []
	var inv := cam.global_transform.affine_inverse()
	for s: T4DSocket in world.graph.sockets_of(cam_habitat):
		var link := world.beyond(s.id, cam_habitat)
		if link.is_empty():
			continue
		var frame := world.socket_frame(cam_habitat, s.id)
		if (frame.affine_inverse() * cam.global_position).z > 0.0:
			continue                                     # behind it
		var ahead := false
		for c: Vector2 in [Vector2.ZERO, Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
			var p := inv * (frame * Vector3(c.x * s.size.x, c.y * s.size.y, 0))
			var wide := tan(deg_to_rad(cam.fov) * 0.5) * 1.15
			ahead = ahead or (p.z < 0.0 and absf(p.x) < -p.z * wide + 1.0)
		if not ahead:
			continue
		var away := frame.origin - cam.global_position
		out.append({"key": cam_habitat + "/" + s.id, "frame": frame, "size": s.size, "map": link["map"], "habitat": link["habitat"],
			"area": s.size.x * s.size.y * absf(away.normalized().dot(frame.basis.z)) / maxf(away.length_squared(), 0.1)})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["area"] > b["area"])
	return out


func _show_views() -> void:
	var low := Quality.tier_name() == "low"
	var wanted := _in_view().slice(0, 1 if low else _views.size())
	for v in _views:                                     # keep each view on the opening it's on, if it's still wanted
		if not wanted.any(func(w: Dictionary) -> bool: return w["key"] == v.key):
			v.rest()
	for w: Dictionary in wanted:
		var use := _view_on(w["key"])
		if use == null:
			use = _view_on("")
		use.key = w["key"]
		use.show_through(cam, w["frame"], w["size"], w["map"], world.node_of(w["habitat"]).get("air"), 0.6 if low else 0.85)


func _view_on(key: String) -> T4DPortalView:
	for v in _views:
		if v.key == key:
			return v
	return null


func live_views() -> int:
	return _views.filter(func(v: T4DPortalView) -> bool: return v.key != "").size()


# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		dist = clampf(dist * (0.92 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.08), 2.4, 6.5)
		return
	var pressed: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed) or (event is InputEventScreenTouch and event.pressed)
	var released: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed) or (event is InputEventScreenTouch and not event.pressed)
	if pressed:
		_press = event.position
		_moved = false
	elif released and _press != Vector2.INF:
		if not _moved:
			tap_at(event.position)
		_press = Vector2.INF
	elif (event is InputEventMouseMotion or event is InputEventScreenDrag) and _press != Vector2.INF:
		if event.position.distance_to(_press) > 10.0:
			_moved = true
		if _moved:
			look(event.relative)


func look(by: Vector2) -> void:
	if from_outside:
		_spin -= by.x * 0.006
		return
	yaw -= by.x * 0.005
	pitch = clampf(pitch - by.y * 0.003, -1.1, 0.25)
	_since_look = 0.0


func tap_at(on_screen: Vector2) -> void:
	if from_outside:
		_step_outside(false)
		return
	if cam.unproject_position(_seen.affine_inverse() * (at + Vector3(0, 0.35, 0))).distance_to(on_screen) < 80.0:
		pet.tap()
		return
	var p := ground_under(_seen * cam.project_ray_origin(on_screen), _seen.basis * cam.project_ray_normal(on_screen))
	if p != Vector3.INF:
		goal = p
