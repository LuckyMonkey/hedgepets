extends Node3D

## Two bare rooms and someone to walk between them, with nothing of any game in it. The rooms are the same cube, around
## the same origin, in two colours: amber's east door leads to teal's south door (and back), and the hole in amber's
## floor comes out of teal's ceiling, one way. The traveller is a physics body, so this is also where the addon's rule
## for "ready" is shown working for a host that needs colliders:
##
## - `world.ready_check` says a room is ready only when there is floor of its own under every way in (`_stands`);
## - an opening that isn't passable has its gate shut, so the traveller stops at it and nothing is asked of the world;
## - if the world refuses a crossing all the same, the traveller is put back where it last stood (`safe`).
##
## Play it: godot --path . res://addons/tat4d/examples/two_rooms/two_rooms.tscn  (WASD or arrows, Q and E to look round).
## Checked by tools/checks/tat4d_phase_a_check.gd, which sets `steer` instead of pressing keys.

signal opened
signal crossed(step: Dictionary)
signal turned_back(edge_id: String, why: String)

const Room := preload("room.gd")
const SPEED := 4.0
const PUSH := 30.0
const GRAVITY := 9.8
const TALL := 1.2
const WIDE := 0.4
const LOOKS := {"amber": Color(0.86, 0.62, 0.22), "teal": Color(0.16, 0.56, 0.56)}

var world: T4DWorld
var traveller: CharacterBody3D
var is_open := false
var slow := {}                           # habitat -> true: its builder waits (a slow load) until you erase it
var hollow := {}                         # habitat -> true: built without colliders until make_solid()
var gates_work := true                   # false: leave every gate open, as a host with a mistake in it would
var steer := Vector3.INF                 # walk to here (in the habitat you're in); INF: the keys
var safe: T4DAddress                     # the last place the traveller stood, inside the habitat it's in
var last_step := [Vector3.ZERO, Vector3.ZERO]            # the traveller's last move (global), for asking twice
var trace := []                          # every crossing and every turning back, in order
var tick := 0
var _why := []
var _look := 0.0
var _cam: Camera3D
var _label: Label


static func make_graph() -> T4DGraph:
	var g := T4DGraph.new()
	var cube := T4DShape.make([Vector3i.ZERO], Room.PITCH)
	var door := Vector2(4, 4)
	var hole := Vector2(3, 3)
	g.add("amber", cube, [
		T4DSocket.on_face("east", Vector3i.ZERO, "px", Room.PITCH, door, Vector2(0, -3)),
		T4DSocket.on_face("hole", Vector3i.ZERO, "ny", Room.PITCH, hole, Vector2(-3, -3), "fall")])
	g.add("teal", cube, [
		T4DSocket.on_face("south", Vector3i.ZERO, "pz", Room.PITCH, door, Vector2(0, -3)),
		T4DSocket.on_face("sky", Vector3i.ZERO, "py", Room.PITCH, hole, Vector2(3, -3), "fall")])
	g.join_both("amber", "east", "teal", "south")
	g.join("amber", "hole", "teal", "sky")
	return g


func _ready() -> void:
	world = T4DWorld.new()
	world.name = "Rooms"
	world.id = "two_rooms"
	world.graph = make_graph()
	world.builder = _make
	world.ready_check = _stands
	world.refused.connect(func(edge_id: String, why: String) -> void: _why = [edge_id, why])
	add_child(world)
	_build_traveller()
	_build_looking()
	await world.open("amber")
	safe = T4DAddress.make(world.id, "amber", Transform3D(Basis.IDENTITY, Vector3(5, TALL * 0.5, 5)))
	traveller.global_transform = world.placed(safe)
	is_open = true
	opened.emit()


func room(habitat: String) -> Node3D:
	return world.node_of(habitat)


func make_solid(habitat: String) -> void:
	hollow.erase(habitat)
	room(habitat).make_solid()


## Where the traveller is, in the habitat it's in.
func here() -> T4DAddress:
	return world.address_of(traveller.global_transform)


func _make(habitat: String) -> Node3D:
	while slow.has(habitat):
		await get_tree().physics_frame
	return Room.make(habitat, LOOKS[habitat], world.graph.sockets_of(habitat), not hollow.has(habitat))


## The rule for ready here: floor of the room's own under the middle and under where each opening sets you down.
func _stands(habitat: String, node: Node3D) -> String:
	if T4DProbe.ground_under(node, Vector3(5, 0.5, 5), 1.0) < 0.0:
		return "no floor"
	for s: T4DSocket in world.graph.sockets_of(habitat):
		var down := s.size.y * 0.5 - 0.5 if s.kind == "walk" else 0.0
		if T4DProbe.ground_under(node, s.frame * Vector3(0, -down, -T4DWorld.COMMIT), 1.0 if s.kind == "walk" else Room.PITCH + 1.0) < 0.0:
			return "no floor inside %s" % s.id
	return ""


func _physics_process(delta: float) -> void:
	if not is_open:
		return
	tick += 1
	world.prepare()
	_set_gates()
	var was := traveller.global_position
	var level := Vector3(traveller.velocity.x, 0, traveller.velocity.z).move_toward(_wish() * SPEED, PUSH * delta)
	traveller.velocity = level + Vector3.UP * (traveller.velocity.y - GRAVITY * delta)
	traveller.move_and_slide()
	last_step = [was, traveller.global_position]
	_why = []
	var step := world.travel(was, traveller.global_position)
	if not step.is_empty():
		_carry(step)
		_set_gates()                                     # the room it has just come into: its gates were last set when it was left
	elif not _why.is_empty():
		_put_back()
	elif traveller.is_on_floor() and (world.graph.habitats[world.active]["shape"] as T4DShape).is_free(here().pose.origin, WIDE):
		safe = here()
	_show()


## A gate on every opening of the room you are in that doesn't lead somewhere you can go right now.
func _set_gates() -> void:
	for s: T4DSocket in world.graph.sockets_of(world.active):
		room(world.active).set_shut(s.id, gates_work and not world.is_passable(s.id))


## Everything about the traveller that's a place or a direction goes through the opening with it.
func _carry(step: Dictionary) -> void:
	var map: Transform3D = step["map"]
	var edge: Dictionary = step["edge"]
	var note := {"tick": tick, "what": "crossed", "epoch": step["epoch"], "edge": edge["id"], "from": edge["from"], "to": edge["to"],
		"from_socket": edge["from_socket"], "to_socket": edge["to_socket"],
		"at_before": _local(edge["from"], traveller.global_position), "v_before": traveller.velocity}
	if steer != Vector3.INF:
		steer = room(edge["to"]).global_transform.affine_inverse() * (map * (room(edge["from"]).global_transform * steer))
	traveller.global_transform = (map * traveller.global_transform).orthonormalized()
	traveller.velocity = map.basis * traveller.velocity
	traveller.reset_physics_interpolation()
	_look += atan2(map.basis.z.x, map.basis.z.z)
	note["at_after"] = here().pose.origin
	note["v_after"] = traveller.velocity
	trace.append(note)
	crossed.emit(step)


## The world said no, and the traveller is past an opening with nowhere to be: back to where it last stood, standing still.
func _put_back() -> void:
	trace.append({"tick": tick, "what": "turned back", "edge": _why[0], "why": _why[1], "at_before": here().pose.origin, "at_after": safe.pose.origin})
	traveller.global_transform = world.placed(safe)
	traveller.velocity = Vector3.ZERO
	traveller.reset_physics_interpolation()
	steer = Vector3.INF
	turned_back.emit(_why[0], _why[1])


func _local(habitat: String, global: Vector3) -> Vector3:
	return room(habitat).global_transform.affine_inverse() * global


## Which way to walk (global, level): toward `steer`, or the keys as the camera sees them.
func _wish() -> Vector3:
	if steer != Vector3.INF:
		var to := room(world.active).global_transform * steer - traveller.global_position
		to.y = 0.0
		return to.normalized() if to.length() > 0.1 else Vector3.ZERO
	var k := Vector3(
		float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)), 0,
		float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	_look += (float(Input.is_key_pressed(KEY_Q)) - float(Input.is_key_pressed(KEY_E))) * 0.03
	return (Basis(Vector3.UP, _look) * k).normalized()


func _build_traveller() -> void:
	traveller = CharacterBody3D.new()
	traveller.name = "Traveller"
	traveller.collision_mask = 1 | Room.OUTSIDE
	var shape := CollisionShape3D.new()
	shape.shape = CapsuleShape3D.new()
	(shape.shape as CapsuleShape3D).radius = WIDE
	(shape.shape as CapsuleShape3D).height = TALL
	traveller.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = CapsuleMesh.new()
	(mesh.mesh as CapsuleMesh).radius = WIDE
	(mesh.mesh as CapsuleMesh).height = TALL
	traveller.add_child(mesh)
	add_child(traveller)


func _build_looking() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	add_child(sun)
	_cam = Camera3D.new()
	add_child(_cam)
	_label = Label.new()
	_label.position = Vector2(16, 16)
	var over := CanvasLayer.new()
	over.add_child(_label)
	add_child(over)


## The camera behind the traveller, and in words: where it is, how many crossings, and each opening open or shut (and why).
func _show() -> void:
	var back := Basis(Vector3.UP, _look) * Vector3(0, 3.0, 6.0)
	_cam.global_position = traveller.global_position + back
	_cam.look_at(traveller.global_position + Vector3.UP * 0.5)
	var lines := [here().uri(), "crossings: %d" % world.crossings]
	for s: T4DSocket in world.graph.sockets_of(world.active):
		var e := world.graph.edge(world.active, s.id)
		lines.append("%s: %s" % [s.id, "leads nowhere" if e.is_empty() else ("open to %s" % e["to"] if world.is_passable(s.id) else "shut: %s" % world.why_not_ready(e["to"]))])
	_label.text = "\n".join(lines)
