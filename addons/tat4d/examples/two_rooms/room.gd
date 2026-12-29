extends Node3D

## One bare room for the two-room fixture: a cube with a floor and four walls of its own colour and no roof. Every
## opening is a gap with a short sleeve outside it (floor, sides and an end), because the traveller changes habitat a
## little way past the opening and has to be standing on something until then. Every opening has a gate too: a plug
## that is shut whenever the opening doesn't lead anywhere you can go right now.

const PITCH := 10.0
const WALL := 0.4
const SLEEVE := 2.0
const GATE := 0.2

var title := ""
var body: StaticBody3D
var _gates := {}                         # socket id -> [CollisionShape3D, MeshInstance3D]
var _paint: StandardMaterial3D


## `solid` false builds it with its colliders out of the physics space, the way a habitat is while it's only loaded.
static func make(title_: String, colour: Color, sockets: Array, solid := true) -> Node3D:
	var room = new()
	room.title = title_
	room.name = title_
	room._paint = StandardMaterial3D.new()
	room._paint.albedo_color = colour
	room.body = StaticBody3D.new()
	room.body.collision_layer = 1 if solid else 0
	room.add_child(room.body)
	for face: String in ["ny", "px", "nx", "pz", "nz"]:
		room._side(T4DFrame.of_face(Vector3i.ZERO, face, PITCH), sockets.filter(func(s: T4DSocket) -> bool: return s.face == face))
	for s: T4DSocket in sockets:
		room._sleeve(s)
	return room


func make_solid() -> void:
	body.collision_layer = 1


func is_solid() -> bool:
	return body.collision_layer != 0


func is_shut(socket_id: String) -> bool:
	return not (_gates[socket_id][0] as CollisionShape3D).disabled


func set_shut(socket_id: String, shut: bool) -> void:
	if is_shut(socket_id) != shut:
		(_gates[socket_id][0] as CollisionShape3D).disabled = not shut
		(_gates[socket_id][1] as MeshInstance3D).visible = shut


## The block that plugs an opening while it is shut (for a host that wants to paint it or hang a sign on it).
func gate_mesh(socket_id: String) -> MeshInstance3D:
	return _gates[socket_id][1]


## A wall (or the floor) with a gap for its opening, if it has one. One opening a side is all this fixture needs.
func _side(frame: Transform3D, holes: Array) -> void:
	var h := PITCH * 0.5
	if holes.is_empty():
		_box(frame, Vector3(-h, -h, 0), Vector3(h, h, WALL))
		return
	var s: T4DSocket = holes[0]
	var c := frame.affine_inverse() * s.frame.origin
	var w := s.size * 0.5
	_box(frame, Vector3(-h, -h, 0), Vector3(c.x - w.x, h, WALL))
	_box(frame, Vector3(c.x + w.x, -h, 0), Vector3(h, h, WALL))
	_box(frame, Vector3(c.x - w.x, -h, 0), Vector3(c.x + w.x, c.y - w.y, WALL))
	_box(frame, Vector3(c.x - w.x, c.y + w.y, 0), Vector3(c.x + w.x, h, WALL))


func _sleeve(s: T4DSocket) -> void:
	var w := s.size * 0.5
	_box(s.frame, Vector3(-w.x - WALL, -w.y - WALL, 0), Vector3(w.x + WALL, -w.y, SLEEVE))
	_box(s.frame, Vector3(-w.x - WALL, w.y, 0), Vector3(w.x + WALL, w.y + WALL, SLEEVE))
	_box(s.frame, Vector3(-w.x - WALL, -w.y, 0), Vector3(-w.x, w.y, SLEEVE))
	_box(s.frame, Vector3(w.x, -w.y, 0), Vector3(w.x + WALL, w.y, SLEEVE))
	_box(s.frame, Vector3(-w.x - WALL, -w.y - WALL, SLEEVE), Vector3(w.x + WALL, w.y + WALL, SLEEVE + WALL))
	_gates[s.id] = _box(s.frame, Vector3(-w.x, -w.y, 0), Vector3(w.x, w.y, GATE))


## A block from corner `a` to corner `b`, both in `frame`.
func _box(frame: Transform3D, a: Vector3, b: Vector3) -> Array:
	var size := b - a
	if size.x < 0.001 or size.y < 0.001 or size.z < 0.001:
		return []
	var where := Transform3D(frame.basis, frame * ((a + b) * 0.5))
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	(shape.shape as BoxShape3D).size = size
	shape.transform = where
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	mesh.mesh = BoxMesh.new()
	(mesh.mesh as BoxMesh).size = size
	mesh.material_override = _paint
	mesh.transform = where
	add_child(mesh)
	return [shape, mesh]
