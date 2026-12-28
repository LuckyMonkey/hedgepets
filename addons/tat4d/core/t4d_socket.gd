class_name T4DSocket
extends RefCounted

## An opening in a habitat: where it is (a frame, see T4DFrame), how big, and what kind of travel it is for.

var id := ""
var frame := Transform3D.IDENTITY
var size := Vector2(4, 4)
var kind := "walk"                       # both ends of a join must be the same kind
var cell := Vector3i.ZERO
var face := ""                           # "" for a socket that isn't on a lattice face


static func on_face(id_: String, cell_: Vector3i, face_: String, pitch: float, size_: Vector2, lane := Vector2.ZERO, kind_ := "walk") -> T4DSocket:
	var s := T4DSocket.new()
	s.id = id_
	s.cell = cell_
	s.face = face_
	s.size = size_
	s.kind = kind_
	s.frame = T4DFrame.of_face(cell_, face_, pitch, lane)
	return s


static func at(id_: String, frame_: Transform3D, size_: Vector2, kind_ := "walk") -> T4DSocket:
	var s := T4DSocket.new()
	s.id = id_
	s.frame = frame_
	s.size = size_
	s.kind = kind_
	return s


## Is p (habitat space) in line with the opening, `margin` in from its edges, and no more than `inside` metres in front?
func in_line(p: Vector3, margin := 0.0, inside := INF) -> bool:
	var q := frame.affine_inverse() * p
	return absf(q.x) <= size.x * 0.5 - margin and absf(q.y) <= size.y * 0.5 - margin and q.z >= -inside
