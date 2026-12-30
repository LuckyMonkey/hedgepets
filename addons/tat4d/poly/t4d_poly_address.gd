class_name T4DPolyAddress
extends RefCounted

## The name of a part of a world made of giant cubes: which world (habitat), which cube, which face, which port.
##
##   [universe/]world:cube[:face:port]        woods/oak1:1,0,0:px:0,-1
##
## - `world` is one polycube piece as placed in a map (the runbook's habitat instance); `universe` is the runbook's
##   world_id, and may be left off inside one universe.
## - `cube` is the cell in the world's own lattice, "x,y,z".
## - `face` is px nx py ny pz nz, or `in` for something inside the cube.
## - `port` on a face is its lane "u,v": whole steps right and up from the middle of the face ("0" is "0,0"). For `in`
##   it is the name of a junction.
##
## An address is always in the world's own frame. Turning or moving a world to fit it to a neighbour changes where it
## stands (its placement), never its addresses; placed() and unplaced() go between the two.

const ID_CHARS := "abcdefghijklmnopqrstuvwxyz0123456789_-"

var universe := ""
var world := ""
var cube := Vector3i.ZERO
var face := ""                           # "" names the whole cube
var lane := Vector2i.ZERO
var name := ""                           # for face "in"
var has_cube := false


static func make(world_: String, cube_: Vector3i, face_ := "", lane_ := Vector2i.ZERO, universe_ := "") -> T4DPolyAddress:
	var a := T4DPolyAddress.new()
	a.universe = universe_
	a.world = world_
	a.cube = cube_
	a.has_cube = true
	a.face = face_
	a.lane = lane_
	return a


static func inside(world_: String, cube_: Vector3i, name_: String, universe_ := "") -> T4DPolyAddress:
	var a := make(world_, cube_, "in", Vector2i.ZERO, universe_)
	a.name = name_
	return a


static func is_id(s: String) -> bool:
	if s == "" or s.length() > 64:
		return false
	for i in range(s.length()):
		if not ID_CHARS.contains(s[i]):
			return false
	return true


static func _ints(s: String, n: int) -> Array:
	var parts := s.split(",")
	if parts.size() != n:
		return []
	var out := []
	for p: String in parts:
		if not p.is_valid_int() or p.length() > 7:
			return []
		out.append(p.to_int())
	return out


## Reads the compact form. Returns null when it isn't one (why_not() says what is wrong with it).
static func parse(text: String) -> T4DPolyAddress:
	return null if why_not(text) != "" else _parse(text)


## What is wrong with a compact address, in words, or "".
static func why_not(text: String) -> String:
	if text.length() > 200:
		return "too long"
	var rest := text
	if rest.contains("/"):
		var cut := rest.find("/")
		if not is_id(rest.substr(0, cut)):
			return "the universe is not a plain name"
		rest = rest.substr(cut + 1)
	var parts := rest.split(":")
	if parts.size() > 4 or parts.size() == 3:
		return "wants world, world:cube or world:cube:face:port"
	if not is_id(parts[0]):
		return "the world is not a plain name"
	if parts.size() >= 2 and _ints(parts[1], 3).is_empty():
		return "the cube is not three whole numbers"
	if parts.size() == 4:
		if parts[2] == "in":
			if not is_id(parts[3]):
				return "the junction is not a plain name"
		elif not T4DRot.AXES.has(parts[2]):
			return "the face is not one of px nx py ny pz nz in"
		elif parts[3] != "0" and _ints(parts[3], 2).is_empty():
			return "the port is not a lane (two whole numbers)"
	return ""


static func _parse(text: String) -> T4DPolyAddress:
	var a := T4DPolyAddress.new()
	var rest := text
	if rest.contains("/"):
		a.universe = rest.substr(0, rest.find("/"))
		rest = rest.substr(rest.find("/") + 1)
	var parts := rest.split(":")
	a.world = parts[0]
	if parts.size() >= 2:
		var c := _ints(parts[1], 3)
		a.cube = Vector3i(c[0], c[1], c[2])
		a.has_cube = true
	if parts.size() == 4:
		a.face = parts[2]
		if a.face == "in":
			a.name = parts[3]
		elif parts[3] != "0":
			var l := _ints(parts[3], 2)
			a.lane = Vector2i(l[0], l[1])
	return a


## The compact form. parse(text()) gives the same address back.
func text() -> String:
	var s := world if universe == "" else universe + "/" + world
	if not has_cube:
		return s
	s += ":%d,%d,%d" % [cube.x, cube.y, cube.z]
	if face == "in":
		s += ":in:" + name
	elif face != "":
		s += ":%s:%d,%d" % [face, lane.x, lane.y]
	return s


## The long form of the runbook (3.1), for debug tools: tat4d://woods/instance/oak1/cell/1,0,0/face/px/lane/0,-1
func uri() -> String:
	var s := "tat4d://%s/instance/%s" % [universe if universe != "" else "-", world]
	if has_cube:
		s += "/cell/%d,%d,%d" % [cube.x, cube.y, cube.z]
	if face == "in":
		s += "/in/" + name
	elif face != "":
		s += "/face/%s/lane/%d,%d" % [face, lane.x, lane.y]
	return s


func same(o: T4DPolyAddress) -> bool:
	return o != null and text() == o.text()


func copy() -> T4DPolyAddress:
	return _parse(text())


## The same spot named from the cube on the other side of the face. Between two cubes of one world both names are
## good and canonical() picks one; on an outer face the other name is in no cube of this world.
func twin() -> T4DPolyAddress:
	if face == "" or face == "in":
		return copy()
	var out: Vector3i = T4DRot.AXES[face]
	var other := T4DRot.face_of(-out)
	return make(world, cube + out, other, T4DRot.lane_of(other, T4DRot.lane_vec(face, lane)), universe)


## Of the two names of a spot on a face, the one on the positive side (px, py or pz).
func canonical() -> T4DPolyAddress:
	return twin() if face.begins_with("n") else copy()


## Where this address is on the map once its world has been turned by `rot` and moved by `at` cubes: a name in the
## map's own lattice. The world's name is kept so that the answer says whose part it is; it is not an address to keep.
func placed(rot: String, at: Vector3i) -> T4DPolyAddress:
	var a := copy()
	a.cube = T4DRot.cell(rot, cube) + at
	if face != "" and face != "in":
		a.face = T4DRot.face(rot, face)
		a.lane = T4DRot.lane(rot, face, lane)
	return a


## The other way: from a spot on the map to the address in a world placed with `rot` and `at`.
func unplaced(rot: String, at: Vector3i) -> T4DPolyAddress:
	var a := copy()
	a.cube = cube - at
	return a.placed(T4DRot.inverse(rot), Vector3i.ZERO)
