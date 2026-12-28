class_name T4DShape
extends RefCounted

## A habitat's space: cells of a cubic lattice joined face to face, like a Tetris piece, with openings in outer faces.

var cells: Array[Vector3i] = []
var pitch := 10.0
var _has := {}


static func make(cells_: Array, pitch_: float) -> T4DShape:
	var s := T4DShape.new()
	s.pitch = pitch_
	for c: Vector3i in cells_:
		s.cells.append(c)
		s._has[c] = true
	return s


func has(c: Vector3i) -> bool:
	return _has.has(c)


func cell_of(p: Vector3) -> Vector3i:
	return Vector3i((p / pitch).floor())


func centre_of(c: Vector3i) -> Vector3:
	return (Vector3(c) + Vector3.ONE * 0.5) * pitch


## What's wrong with this shape and these sockets, in words. Empty: nothing.
func problems(sockets: Array) -> PackedStringArray:
	var out: PackedStringArray = []
	if cells.is_empty():
		out.append("no cells")
		return out
	if _has.size() != cells.size():
		out.append("a cell is listed twice")
	var seen := {cells[0]: true}
	var queue: Array[Vector3i] = [cells[0]]
	while not queue.is_empty():
		var c: Vector3i = queue.pop_back()
		for d: Vector3i in T4DFrame.FACES.values():
			if has(c + d) and not seen.has(c + d):
				seen[c + d] = true
				queue.append(c + d)
	if seen.size() != _has.size():
		out.append("the cells aren't all joined face to face")
	var ids := {}
	var faces := {}
	for s: T4DSocket in sockets:
		if ids.has(s.id):
			out.append("socket %s is listed twice" % s.id)
		ids[s.id] = true
		if not T4DFrame.is_rigid(s.frame):
			out.append("socket %s is mirrored or stretched" % s.id)
		if s.face == "":
			continue
		if not has(s.cell):
			out.append("socket %s is on a cell that isn't there" % s.id)
		elif has(s.cell + (T4DFrame.FACES[s.face] as Vector3i)):
			out.append("socket %s is on an inside face" % s.id)
		var key := "%s%s" % [s.cell, s.face]
		for other: T4DSocket in faces.get(key, []):
			var gap := other.frame.affine_inverse() * s.frame.origin
			if absf(gap.x) < (s.size.x + other.size.x) * 0.5 and absf(gap.y) < (s.size.y + other.size.y) * 0.5:
				out.append("sockets %s and %s overlap" % [s.id, other.id])
		faces[key] = faces.get(key, []) + [s]
	return out


## Is there room at p for something `margin` across in every direction? In line with an opening counts, right through it.
func is_free(p: Vector3, margin: float, sockets: Array = []) -> bool:
	if _fits(p, margin):
		return true
	for s: T4DSocket in sockets:
		if s.in_line(p, margin, margin * 1.5):
			return true
	return false


func _fits(p: Vector3, margin: float) -> bool:
	for i in range(8):
		if not has(cell_of(p + Vector3(margin if i & 1 else -margin, margin if i & 2 else -margin, margin if i & 4 else -margin))):
			return false
	return true


## How far from a toward b you get before leaving the space (0..1).
func reach(a: Vector3, b: Vector3, margin: float, sockets: Array = [], step := 0.12) -> float:
	var m := Vector3.ONE * margin
	var c := cell_of(a - m)
	if has(c) and c == cell_of(a + m) and c == cell_of(b - m) and c == cell_of(b + m):
		return 1.0                                       # all in one cell: nothing can be in the way
	var n := maxi(1, int(ceil(a.distance_to(b) / step)))
	for k in range(1, n + 1):
		if not is_free(a.lerp(b, float(k) / n), margin, sockets):
			return float(k - 1) / n
	return 1.0


## Move level from a to b, sliding along walls instead of sticking to them.
func slide(a: Vector3, b: Vector3, margin: float, sockets: Array = []) -> Vector3:
	if is_free(b, margin, sockets):
		return b
	var along_x := Vector3(b.x, b.y, a.z)
	var along_z := Vector3(a.x, b.y, b.z)
	if is_free(along_x, margin, sockets):
		return along_x
	if is_free(along_z, margin, sockets):
		return along_z
	return Vector3(a.x, b.y, a.z)
