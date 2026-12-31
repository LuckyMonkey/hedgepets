extends "two_rooms.gd"

## The two rooms, made to be looked at: by someone with a mouse and keys or with a thumb on a phone, who has never
## seen the code. It is the same fixture (two_rooms.gd runs underneath, unchanged); this adds only what a person needs:
##
## - light enough to read every face, and a sign across the top of each opening saying where it leads;
## - a live view of the next room through every opening that leads there now (T4DPortalView), so that what you see is
##   what you walk into; an opening seen through an opening is a plain surface the colour of the room beyond;
## - a camera that follows behind and never goes through a wall. When you have gone through an opening it is still in the
##   room you left, looking through at you, until it comes through itself: nothing on the screen jumps (_aim);
## - a ring to walk with and drag-to-look, beside the keys;
## - a readout in plain words: which room you are in, crossings so far, each opening open or shut and why, and what
##   happened last (a crossing, or being turned back and why);
## - two switches to make a crossing be refused on purpose, and a way back out.
##
## Nothing of any game is used. `leave` is what the Back button does: reload the page without its query in a browser,
## the project's main scene anywhere else.
##   godot --path . res://addons/tat4d/examples/two_rooms/two_rooms_view.tscn
## Checked by tools/checks/tat4d_view_check.gd.

const BOOM := 6.7                        # how far behind the camera sits when nothing is in the way
const ELBOW := 0.4                       # it keeps this far from what it would hit
const DOWN_TIP := 1.45                   # ...and at a hole in the floor, looking nearly straight down it from this close,
const DOWN_BOOM := 3.0                   #    so that it goes down the hole behind you and not through the floor
const VIEWS := 2                         # live views at once: each draws the next room again
const SHARE := 1.0                       # how fine they are, of the screen's own pixels
const SKY := Color(0.80, 0.84, 0.88)
const INK := Color(0.13, 0.12, 0.10)
const PAPER := Color(0.96, 0.94, 0.88, 0.92)
const SHUT := Color(0.45, 0.45, 0.47)
const NAMES := {"east": "East door", "south": "South door", "hole": "Hole in the floor", "sky": "Hole in the ceiling"}
const NO_POINTER := -99
## Paint ruled in one-metre squares (lines on whole metres of the scene; the rooms stand a whole number of metres apart).
const SQUARES := """shader_type spatial;
uniform vec3 paint : source_color = vec3(0.5);
varying vec3 at;
varying vec3 facing;
void vertex() {
	at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	facing = abs(normalize(mat3(MODEL_MATRIX) * NORMAL));
}
void fragment() {
	vec3 near = abs(fract(at + 0.5) - 0.5);
	vec3 wide = fwidth(at) * 1.5 + 0.015;
	vec3 on = (1.0 - smoothstep(wide * 0.5, wide, near)) * (1.0 - step(0.5, facing));
	ALBEDO = paint * (1.0 - 0.22 * max(on.x, max(on.y, on.z)));
	ROUGHNESS = 1.0;
}
"""
const MOUSE := -2

var pitch := 0.34                        # how far the camera looks down (radians)
var stick := Vector2.ZERO                # the walking ring: x right, y back, each -1 to 1
var last := "Nothing yet. Walk to a door."
var back_button: Button
var floor_button: Button
var gates_button: Button
var again_button: Button
var readout: Label
var ring_centre := Vector2.ZERO
var ring_radius := 150.0
var cam_room := ""                       # where the camera is: the room you are in, or the one you have just left
var _was_in := ""
var _boom := BOOM
var _views: Array[T4DPortalView] = []
var _env: Environment
var _stick_pointer := NO_POINTER
var _look_pointers := {}
var _ring: Control
var _panel: PanelContainer
var _margin: MarginContainer
var _hint: Label
var _dressed := {}
var _shut_signs := {}                    # habitat -> socket id -> Label3D
var _grey: StandardMaterial3D
var _squares: Shader
var _told := ""


func _ready() -> void:
	crossed.connect(_on_crossed)
	turned_back.connect(_on_turned_back)
	opened.connect(func() -> void: print("tat4d view: open in ", world.active))
	_look = -PI * 0.5                                    # facing amber's east door: push the ring up and you walk through it
	super()


## The room you are not in (there are only two).
func other() -> String:
	return "teal" if world.active == "amber" else "amber"


func has_floor(habitat: String) -> bool:
	return room(habitat) != null and room(habitat).is_solid()


## Take the floor (every collider) out of the room you are not in, or put it back: it stays built, and isn't ready.
func toggle_floor() -> void:
	var r := room(other())
	if r == null:
		return
	if r.is_solid():
		r.make_hollow()
	else:
		make_solid(other())


func toggle_gates() -> void:
	gates_work = not gates_work


func leave() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.href = location.pathname")
		return
	var main := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main != "" and main != scene_file_path:
		get_tree().change_scene_to_file(main)
	else:
		get_tree().quit()


func _on_crossed(step: Dictionary) -> void:
	var e: Dictionary = step["edge"]
	last = "Crossing %d: through the %s of %s, into %s." % [step["epoch"], _name(e["from_socket"]).to_lower(), e["from"], e["to"]]


func _on_turned_back(edge_id: String, why: String) -> void:
	var e := _edge(edge_id)
	var where := ("%s %s" % [e["to"], "has " + why if why.begins_with("no ") else "is " + why]) if not e.is_empty() else why
	last = "Turned back: you went through the %s, but %s. You were put back where you last stood, and nothing else changed." % [
		_name(e.get("from_socket", "opening")).to_lower(), where]


func _edge(edge_id: String) -> Dictionary:
	for s: T4DSocket in world.graph.sockets_of(world.active):
		var e := world.graph.edge(world.active, s.id)
		if not e.is_empty() and e["id"] == edge_id:
			return e
	return {}


## Why the way into a room is shut, in words: "teal has no floor", "teal is not built yet".
func _why_shut(habitat: String) -> String:
	var why := world.why_not_ready(habitat)
	return "%s %s %s" % [habitat, "has" if why.begins_with("no ") else "is", why]


func _name(socket_id: String) -> String:
	return NAMES.get(socket_id, socket_id)


func _wish() -> Vector3:
	if steer != Vector3.INF:
		return super()
	var k := Vector3(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)), 0,
		float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	k += Vector3(stick.x, 0, stick.y)
	_look += (float(Input.is_key_pressed(KEY_Q)) - float(Input.is_key_pressed(KEY_E))) * 0.03
	return (Basis(Vector3.UP, _look) * k).limit_length(1.0)


## A press on the ring walks; a press anywhere else that no button took looks round. Fingers and the mouse alike.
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
		if _stick_pointer == NO_POINTER and at.distance_to(ring_centre) <= ring_radius * 1.5:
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
		stick = ((at - ring_centre) / ring_radius).limit_length(1.0)
		_ring.queue_redraw()
	elif _look_pointers.has(id):
		var across := maxf(get_viewport().get_visible_rect().size.x, 1.0)
		_look -= by.x / across * 4.0
		pitch = clampf(pitch + by.y / across * 2.5, 0.08, 1.35)


func _build_looking() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	add_child(sun)
	var fill := DirectionalLight3D.new()                 # from the other side, so no two faces of a room are the same shade
	fill.rotation = Vector3(-0.4, 0.6 + PI, 0)
	fill.light_energy = 0.3
	add_child(fill)
	var env := Environment.new()
	_env = env
	for k in range(VIEWS):
		_views.append(T4DPortalView.new())
		add_child(_views[k])
	env.background_mode = Environment.BG_COLOR
	env.background_color = SKY
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.5
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_squares = Shader.new()
	_squares.code = SQUARES
	_grey = StandardMaterial3D.new()
	_grey.albedo_color = SHUT
	var body_paint := StandardMaterial3D.new()
	body_paint.albedo_color = Color(0.93, 0.93, 0.90)
	(traveller.get_child(1) as MeshInstance3D).material_override = body_paint
	_cam = Camera3D.new()
	_cam.fov = 85.0
	add_child(_cam)
	_label = Label.new()                                 # the fixture's own label, kept out of sight: the readout replaces it
	_label.visible = false
	add_child(_label)
	var over := CanvasLayer.new()
	add_child(over)
	_panel = PanelContainer.new()                        # grows downward with what it has to say
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.set_corner_radius_all(18)
	_panel.add_theme_stylebox_override("panel", paper)
	over.add_child(_panel)
	_margin = MarginContainer.new()
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_margin)
	readout = Label.new()
	readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.add_theme_color_override("font_color", INK)
	_margin.add_child(readout)
	_hint = Label.new()
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.text = "Push the ring up to walk forward. Drag anywhere else to look round. Keys: W A S D or arrows, Q and E."
	_hint.add_theme_color_override("font_color", INK)
	_hint.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.9))
	over.add_child(_hint)
	_ring = Control.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	over.add_child(_ring)
	back_button = _button(over, "< Back to the garden", leave)
	floor_button = _button(over, "", toggle_floor)
	gates_button = _button(over, "", toggle_gates)
	again_button = _button(over, "Start again", func() -> void: get_tree().reload_current_scene())
	get_viewport().size_changed.connect(_lay_out)
	_lay_out()


func _button(over: CanvasLayer, text: String, does: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(does)
	over.add_child(b)
	return b


## Everything on the glass, sized from the screen: drawn for a phone held upright (1080 across), smaller on anything less.
func _lay_out() -> void:
	var size := get_viewport().get_visible_rect().size
	var k := minf(size.x / 1080.0, size.y / 1920.0)
	var pad := 24.0 * k
	for b: Button in [back_button, floor_button, gates_button, again_button]:
		b.add_theme_font_size_override("font_size", int(34 * k))
	back_button.position = Vector2(pad, pad)
	back_button.size = Vector2(440 * k, 84 * k)
	again_button.size = Vector2(260 * k, 84 * k)
	again_button.position = Vector2(size.x - pad - again_button.size.x, pad)
	_panel.position = Vector2(pad, pad * 2 + 84 * k)
	for side: String in ["left", "right", "top", "bottom"]:
		_margin.add_theme_constant_override("margin_" + side, int(pad * (1.0 if side in ["left", "right"] else 0.6)))
	readout.add_theme_font_size_override("font_size", int(29 * k))
	readout.custom_minimum_size = Vector2(size.x - pad * 4, 0)
	_panel.size = Vector2(size.x - pad * 2, 0)
	ring_radius = 150.0 * k
	ring_centre = Vector2(pad + ring_radius * 1.35, size.y - pad - ring_radius * 1.6)
	var wide := size.x - (ring_centre.x + ring_radius * 1.5) - pad * 2
	for i in range(2):
		var b: Button = [floor_button, gates_button][i]
		b.size = Vector2(wide, 110 * k)
		b.position = Vector2(size.x - pad - wide, ring_centre.y - 125 * k + i * 135 * k)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", int(29 * k))
	_hint.add_theme_font_size_override("font_size", int(26 * k))
	_hint.add_theme_constant_override("outline_size", int(8 * k))
	_hint.position = Vector2(pad, size.y - pad - 78 * k)
	_hint.size = Vector2(size.x - pad * 2, 78 * k)
	_ring.queue_redraw()


func _draw_ring() -> void:
	_ring.draw_circle(ring_centre, ring_radius, Color(1, 1, 1, 0.28))
	_ring.draw_arc(ring_centre, ring_radius, 0, TAU, 48, Color(INK, 0.75), maxf(ring_radius * 0.04, 2.0), true)
	_ring.draw_circle(ring_centre + stick * ring_radius, ring_radius * 0.38, Color(INK, 0.8))


## Signs over the openings of a room, once it's built: where each leads, and (on its gate) that it is shut.
func _dress(habitat: String) -> void:
	var node := room(habitat)
	_dressed[habitat] = node.get_instance_id()
	_shut_signs[habitat] = {}
	var squared := ShaderMaterial.new()                  # the room's own colour, ruled in metre squares so distance and movement can be read
	squared.shader = _squares
	squared.set_shader_parameter("paint", LOOKS[habitat])
	for part: Node in node.get_children():
		if part is MeshInstance3D:
			(part as MeshInstance3D).material_override = squared
	node.open_up()
	var rims := []
	for s: T4DSocket in world.graph.sockets_of(habitat):
		var e := world.graph.edge(habitat, s.id)
		rims.append_array(_rim(s))
		if not e.is_empty():
			var still := T4DPortalView.still(s.size, _mist(e["to"]))      # for when nobody is drawing a view of what's there
			still.transform = T4DPortalView.facing_in(s.frame)
			node.add_child(still)
		if not e.is_empty():                             # an opening you can only come in by has nothing to announce
			var over_it := _sign("%s\nto the %s room" % [_name(s.id), e["to"]], 44)
			if s.kind == "walk":
				over_it.transform = Transform3D(s.frame.basis * Basis(Vector3.UP, PI), s.frame * Vector3(0, s.size.y * 0.5 + 0.85, -0.03))    # over the opening
			else:
				over_it.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				over_it.position = s.frame * Vector3(0, 0, -1.0)
				over_it.visibility_range_begin = DOWN_BOOM + 2.0       # not in the way when you look down it
			node.add_child(over_it)
		var gate: MeshInstance3D = node.gate_mesh(s.id)
		gate.material_override = _grey
		var shut := _sign("SHUT" if not e.is_empty() else "IN ONLY", 52)
		shut.transform = Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0, -0.13))
		gate.add_child(shut)
		_shut_signs[habitat][s.id] = shut
	T4DPlainCube.blocks(node, "Rims", rims, (LOOKS[habitat] as Color).darkened(0.35))


## The colour of the air in a room, for an opening into it that nobody is drawing a view for.
static func _mist(habitat: String) -> Color:
	return (LOOKS[habitat] as Color).lightened(0.3)


## A frame round an opening, standing into the room: [[where, size], ...].
static func _rim(s: T4DSocket) -> Array:
	const WIDE := 0.25
	var deep := 0.2 if s.face != "ny" else 0.04          # (nobody should trip on one in a floor)
	var out := []
	for side: float in [-1.0, 1.0]:
		out.append([s.frame * Transform3D(Basis.IDENTITY, Vector3(side * (s.size.x + WIDE) * 0.5, 0, -deep * 0.5)), Vector3(WIDE, s.size.y, deep)])
		if side > 0.0 or s.kind != "walk":
			out.append([s.frame * Transform3D(Basis.IDENTITY, Vector3(0, side * (s.size.y + WIDE) * 0.5, -deep * 0.5)), Vector3(s.size.x + WIDE * 2.0, WIDE, deep)])
	return out


## The room you are not in can be seen: its gates stand as they would if you were there.
func _set_gates() -> void:
	super()
	for h: String in world.residents():
		if h != world.active and room(h) != null:
			for s: T4DSocket in world.graph.sockets_of(h):
				var e := world.graph.edge(h, s.id)
				room(h).set_shut(s.id, gates_work and (e.is_empty() or not world.is_ready_for(e["to"])))


func _sign(text: String, font_size: int) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_size
	l.pixel_size = 0.007
	l.double_sided = false                               # nothing to read from behind (the camera can be out in a sleeve, looking in)
	l.outline_size = 12
	l.modulate = Color.WHITE
	l.outline_modulate = INK
	return l


## The camera behind the traveller, and the readout.
func _show() -> void:
	for h: String in world.residents():
		if room(h) != null and _dressed.get(h, 0) != room(h).get_instance_id():
			_dress(h)
	_aim()
	_show_beyond()
	var here_name: String = world.active
	var lines := ["t@4D test rooms (not the game)", "You are in the %s room." % here_name.to_upper(), "Crossings so far: %d" % world.crossings, ""]
	for s: T4DSocket in world.graph.sockets_of(world.active):
		var e := world.graph.edge(world.active, s.id)
		var says := ""
		if e.is_empty():
			says = "one way, in only"
		elif world.is_passable(s.id):
			says = "OPEN, to %s" % e["to"]
		else:
			says = "SHUT, because " + _why_shut(e["to"])
		lines.append("%s: %s" % [_name(s.id), says])
		if _shut_signs.has(world.active) and _shut_signs[world.active].has(s.id) and not e.is_empty():
			(_shut_signs[world.active][s.id] as Label3D).text = "SHUT\n" + _why_shut(e["to"])
	lines.append("Last: " + last)
	lines.append(here().uri())
	readout.text = "\n".join(lines)
	_tell(lines)
	floor_button.text = "The %s room has a floor. Tap to take it away." % other() if has_floor(other()) else "The %s room has NO floor. Tap to put it back." % other()
	gates_button.text = "Gates work. Tap to leave them open (a mistake)." if gates_work else "Gates are LEFT OPEN. Tap to mend them."


## In a browser, the page can read what the readout says (window.tat4d), so a test that can't read a canvas can follow
## it: {room, crossings, last, lines, at: [x, y, z] in the room, stick, ring: [x, y, radius] as parts of the canvas}.
## Told again only when it changes (the place to the nearest metre, the stick to a tenth).
func _tell(lines: Array) -> void:
	var said := "%s %d %s %s" % [world.active, world.crossings, last, lines.slice(4, lines.size() - 2)]
	var p := here().pose.origin
	var now := "%s %s %s" % [said, p.round(), stick.snappedf(0.1)]
	if now == _told:
		return
	if not _told.begins_with(said):
		print("tat4d view: %s, %d crossings. %s" % [world.active, world.crossings, last])
	_told = now
	if OS.has_feature("web"):
		var size := get_viewport().get_visible_rect().size
		JavaScriptBridge.eval("window.tat4d = %s" % JSON.stringify({"room": world.active, "crossings": world.crossings, "last": last,
			"lines": lines.slice(0, lines.size() - 1),
			"at": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)], "stick": [snappedf(stick.x, 0.01), snappedf(stick.y, 0.01)], "ring": [ring_centre.x / size.x, ring_centre.y / size.y, ring_radius / size.x]}))


## The camera behind the traveller. Everything is worked out as if the room the traveller is in went on through its
## openings; if that leaves the camera beyond one, it is really in the room there, and is put where it is in that room.
func _aim() -> void:
	var head := traveller.global_position + Vector3.UP * 0.5
	var down := _over_a_hole()
	var tip := lerpf(pitch, DOWN_TIP, down)
	var away := Basis(Vector3.UP, _look) * Vector3(0, sin(tip), cos(tip))
	var want := _reach(head, away, lerpf(BOOM, DOWN_BOOM, down))
	_boom = want if want < _boom else move_toward(_boom, want, 5.0 * get_physics_process_delta_time())
	var pose := Transform3D(Basis.IDENTITY, head + away * _boom).looking_at(head + Vector3.UP * 0.45)       # the traveller sits low in the picture, under the readout
	cam_room = world.active
	var by := _opening_for(head, pose)
	if by != "":
		var link := world.beyond(by)
		if not link.is_empty():
			pose = (link["map"] as Transform3D) * pose
			cam_room = link["habitat"]
	_cam.global_transform = pose


## The opening of the active room that a camera at `pose` has to be the other side of, or "".
func _opening_for(head: Vector3, pose: Transform3D) -> String:
	var way := _way_out(head, pose.origin)
	for s: T4DSocket in world.graph.sockets_of(world.active):
		if (way.get("socket", "") == s.id or s.in_line(world.node_of(world.active).to_local(pose.origin), 0.0, T4DPortalView.TOO_NEAR)) \
			and T4DPortalView.is_through(pose, world.socket_frame(world.active, s.id)):
			return s.id
	return ""


## How far from `head` along `away` the camera can go, up to `most`: until a wall, here or in the room beyond an opening.
func _reach(head: Vector3, away: Vector3, most: float) -> float:
	var far := head + away * (most + ELBOW)
	var way := _way_out(head, far)
	var turn: Vector3 = far if way.is_empty() else head.lerp(far, way["part"])
	var clear := _clear(head, turn)
	if not way.is_empty() and clear == INF:
		clear = head.distance_to(turn)
		var link := world.beyond(way["socket"])
		if not link.is_empty():
			var map: Transform3D = link["map"]
			clear += _clear(map * turn, map * far)
	return clampf(clear - ELBOW, 0.6, most)


## How far it is to a wall or a floor between two places, or INF. Gates and sleeves don't count: _way_out knows about openings.
func _clear(from: Vector3, to: Vector3) -> float:
	if from.distance_to(to) < 0.001:
		return INF
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, [traveller.get_rid()]))
	return INF if hit.is_empty() else from.distance_to(hit["position"])


## The opening of the active room that a straight line goes out by: {"socket", "part": how far along}, or {}. (A traveller
## part way through one is still in this room, but beyond the opening already.)
func _way_out(from: Vector3, to: Vector3) -> Dictionary:
	for s: T4DSocket in world.graph.sockets_of(world.active):
		var inv := world.socket_frame(world.active, s.id).affine_inverse()
		var a := inv * from
		var b := inv * to
		if b.z <= 0.0:
			continue
		var part := 0.0 if a.z >= 0.0 else a.z / (a.z - b.z)
		var hit := a.lerp(b, part)
		if absf(hit.x) <= s.size.x * 0.5 and absf(hit.y) <= s.size.y * 0.5:
			return {"socket": s.id, "part": part}
	return {}


## 1 at a hole in the floor you could fall down, and while the camera follows you down it; 0 well away from one.
func _over_a_hole() -> float:
	var most := 0.0
	for s: T4DSocket in world.graph.sockets_of(world.active):
		if s.kind == "walk":
			continue
		var q := world.socket_frame(world.active, s.id).affine_inverse() * traveller.global_position
		var aside := Vector2(maxf(absf(q.x) - s.size.x * 0.5, 0.0), maxf(absf(q.y) - s.size.y * 0.5, 0.0)).length()
		if world.is_passable(s.id):
			most = maxf(most, 1.0 - smoothstep(0.0, 2.0, aside))
		elif not world.beyond(s.id).is_empty():          # just come down it
			most = maxf(most, 1.0 - smoothstep(DOWN_BOOM + 1.0, DOWN_BOOM + 5.0, -q.z))
	return most


## A live view in each opening the camera can see that leads somewhere now, nearest first.
func _show_beyond() -> void:
	var wanted := []
	for s: T4DSocket in world.graph.sockets_of(cam_room):
		var link := world.beyond(s.id, cam_room)
		var frame := world.socket_frame(cam_room, s.id)
		if link.is_empty() or world.graph.edge(cam_room, s.id).is_empty() or not T4DPortalView.in_sight(_cam, frame, s.size):
			continue
		wanted.append({"key": cam_room + "/" + s.id, "frame": frame, "size": s.size, "map": link["map"], "env": _env, "mist": _mist(link["habitat"]), "far": frame.origin.distance_squared_to(_cam.global_position)})
	wanted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["far"] < b["far"])
	T4DPortalView.share_out(_views, wanted, _cam, SHARE, cam_room != _was_in and _was_in != "")
	_was_in = cam_room


## The openings being drawn live, as "room/socket".
func live() -> Array:
	return _views.filter(func(v: T4DPortalView) -> bool: return v.key != "").map(func(v: T4DPortalView) -> String: return v.key)
