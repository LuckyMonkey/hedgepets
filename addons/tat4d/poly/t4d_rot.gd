class_name T4DRot
extends RefCounted

## The 24 ways a cube can be turned and still sit on the lattice (proper rotations only: never a mirror image).
## A turn is written as where the +x and +y axes go, as two face names: "pxpy" is no turn, "nzpy" is a quarter turn
## about +Y (x goes to -z). All of it is whole-number arithmetic, so a turned address is exact.

const AXES := {
	"px": Vector3i(1, 0, 0), "nx": Vector3i(-1, 0, 0), "py": Vector3i(0, 1, 0),
	"ny": Vector3i(0, -1, 0), "pz": Vector3i(0, 0, 1), "nz": Vector3i(0, 0, -1),
}
const NONE := "pxpy"
## Quarter turns about +Y, the ones that keep up as up: YAW[k] is k quarter turns (anticlockwise seen from above).
const YAW: Array[String] = ["pxpy", "nzpy", "nxpy", "pzpy"]


static func face_of(v: Vector3i) -> String:
	for f: String in AXES:
		if AXES[f] == v:
			return f
	return ""


static func cross(a: Vector3i, b: Vector3i) -> Vector3i:
	return Vector3i(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x)


static func dot(a: Vector3i, b: Vector3i) -> int:
	return a.x * b.x + a.y * b.y + a.z * b.z


static func is_turn(rot: String) -> bool:
	if rot.length() != 4 or not AXES.has(rot.substr(0, 2)) or not AXES.has(rot.substr(2, 2)):
		return false
	return dot(AXES[rot.substr(0, 2)], AXES[rot.substr(2, 2)]) == 0


## All 24, in a fixed order.
static func all() -> Array[String]:
	var out: Array[String] = []
	for a: String in AXES:
		for b: String in AXES:
			if is_turn(a + b):
				out.append(a + b)
	return out


## Where the three axes go: [image of +x, image of +y, image of +z].
static func images(rot: String) -> Array[Vector3i]:
	var ix: Vector3i = AXES[rot.substr(0, 2)]
	var iy: Vector3i = AXES[rot.substr(2, 2)]
	return [ix, iy, cross(ix, iy)]


## Turns a direction or a difference of positions.
static func vec(rot: String, v: Vector3i) -> Vector3i:
	var im := images(rot)
	return im[0] * v.x + im[1] * v.y + im[2] * v.z


## Turns a cell about the lattice origin: the cell that the turned cube lands on.
static func cell(rot: String, c: Vector3i) -> Vector3i:
	var d := vec(rot, c * 2 + Vector3i.ONE)              # its middle, in half cells
	return (d - Vector3i.ONE) / 2


static func face(rot: String, f: String) -> String:
	return face_of(vec(rot, AXES[f]))


static func basis(rot: String) -> Basis:
	var im := images(rot)
	return Basis(Vector3(im[0]), Vector3(im[1]), Vector3(im[2]))


## The turn that does `first` and then `then`.
static func compose(then: String, first: String) -> String:
	return face_of(vec(then, AXES[first.substr(0, 2)])) + face_of(vec(then, AXES[first.substr(2, 2)]))


static func inverse(rot: String) -> String:
	for r: String in all():
		if compose(r, rot) == NONE:
			return r
	return ""


## The two directions that span a face, as T4DFrame.of_face has them: [right, up]. Up is +Y on a wall and +Z on a
## floor or a ceiling; right = up x out.
static func span(f: String) -> Array[Vector3i]:
	var out: Vector3i = AXES[f]
	var up := Vector3i(0, 1, 0) if out.y == 0 else Vector3i(0, 0, 1)
	return [cross(up, out), up]


## A place on a face (lane u right, v up, counted from the middle) as a whole-number direction in the face's plane.
static func lane_vec(f: String, lane: Vector2i) -> Vector3i:
	var s := span(f)
	return s[0] * lane.x + s[1] * lane.y


## ...and back: the lane on face `f` that a direction in its plane is.
static func lane_of(f: String, v: Vector3i) -> Vector2i:
	var s := span(f)
	return Vector2i(dot(v, s[0]), dot(v, s[1]))


## The lane a port lands on when its cube is turned (its face becomes face(rot, f)).
static func lane(rot: String, f: String, l: Vector2i) -> Vector2i:
	return lane_of(face(rot, f), vec(rot, lane_vec(f, l)))


## Quarter turns (0..3) about the face's outward normal between the turned frame of face `f` and the frame its new face
## has of its own. 0 on a wall turned about +Y; it matters for floors, ceilings and tumbled pieces.
static func roll(rot: String, f: String) -> int:
	var turned_up := vec(rot, span(f)[1])
	var s := span(face(rot, f))
	if turned_up == s[1]:
		return 0
	if turned_up == -s[0]:
		return 1
	if turned_up == -s[1]:
		return 2
	return 3
