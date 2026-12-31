class_name T4DWalkWorld
extends Node3D

## A fitted map that somebody walks in. The pieces stand where the map puts them, in one space (a map with "rules":
## "walk" has no joins that space could not hold), and only the cubes near the traveller exist: the one they are in and
## those one doorway away. Each cube is one node with one body: a floor, four walls with a gap at every doorway, and
## whatever its file puts in it. A doorway has a gate that is shut until the cube beyond is really there, floor and all.
##
## A host calls follow() with where the traveller is, every physics frame. It can paint the cubes itself: `dress` is
## func(node: Node3D, info: Dictionary) and may be awaited; without it they are painted plainly.
##   info: {"key", "world", "cube", "def", "corner": the cube's corner in the world's own metres, "pitch",
##          "doors": T4DDoors.of(...), "items", "rails": [ids], "stations": [node ids]}
## The node's own space is the piece's, turned as the piece is, with its origin at the cube's lowest corner.

signal entered(key: String, from: String)
signal cube_ready(key: String)
signal cube_gone(key: String)

const WALL := 0.5                        # each cube has its own half of a wall: two cubes, one metre
const WALL_HEIGHT := 9.0                 # nobody here can jump
const COMMIT := 1.0                      # how far past a doorway the traveller is in the next cube (more than a wall and a body)
const FADE := 0.45                       # seconds a gate takes to rise or sink
const TRACK := 0.12                      # the rails lie this far above the floor

var poly: T4DPolyWorld
var map: T4DPolyMap
var dress := Callable()
var doors := {}                          # "world|x,y,z" -> its doorways
var stations := []                       # every one on the map, in order of address: see _find_stations
var here := ""
var problem := ""
var entries := 0                         # cubes gone into
var times := []                          # one for each cube built: {"key", "build_ms", "ready_ms", "nodes"}
var _cubes := {}                         # key -> {"node", "body", "gates": {door id: {...}}, "ready", "asked"}
var _at := {}                            # cell of the map -> key
var _building := false


func open(source: T4DPackSource, map_id: String) -> String:
	if poly == null:
		poly = T4DPolyWorld.new()
		poly.keeper = T4DNearResidency
		add_child(poly)
		poly.cube_changed.connect(func(_k: String) -> void: _sync())
	close()
	problem = await poly.open(source, map_id)
	if problem == "" and poly.map.rules != "walk":
		problem = "map %s is not one to walk in (its rules are not \"walk\")" % map_id
	if problem != "":
		return problem
	map = poly.map
	for w: String in map.where:
		for c: Vector3i in map.def_of(w).cells:
			doors[T4DDoors.key(w, c)] = T4DDoors.of(map, w, c)
			_at[T4DRot.cell(map.where[w]["rot"], c) + (map.where[w]["at"] as Vector3i)] = T4DDoors.key(w, c)
	_find_stations()
	var way_in: Dictionary = map.entries[0]
	here = T4DDoors.key(way_in["world"], map.def_of(way_in["world"]).ports[way_in["port"]]["cell"])
	_feed()
	return ""


func close() -> void:
	for k: String in _cubes.keys():
		_drop(k, true)
	map = null
	here = ""
	entries = 0
	times = []
	doors = {}
	stations = []
	_at = {}


## A good place to begin: inside the way in, looking along `dir`.
func start() -> Dictionary:
	var e: Dictionary = map.entries[0]
	for d: Dictionary in doors[T4DDoors.key(e["world"], map.def_of(e["world"]).ports[e["port"]]["cell"])]:
		if d["id"] == e["port"]:
			var f: Transform3D = d["frame"]
			return {"pos": f * Vector3(1.8, -(d["size"] as Vector2).y * 0.5, -9.0), "dir": -f.basis.z}   # far enough in for a camera to stand behind you
	return {}


func pitch() -> float:
	return map.def_of(map.where.keys()[0]).pitch


## The cell of the map somebody with their feet here is in (feet sink a millimetre into a floor, so it asks higher up).
func cell_of(pos: Vector3) -> Vector3i:
	return Vector3i(((pos + Vector3.UP) / pitch()).floor())


## The cube of the map that fills this place, or "" (whether or not it is loaded).
func key_at(pos: Vector3) -> String:
	return _at.get(cell_of(pos), "")


func place_of(world: String) -> Transform3D:
	return T4DFit.placement(map.where[world])


## Where a rail's place is on the ground of the map (rails run through the middle of the doorways; the track lies under them).
func on_track(world: String, pos: Vector3) -> Vector3:
	var p := place_of(world) * pos
	p.y = floorf(p.y / pitch()) * pitch() + TRACK
	return p


func is_ready_cube(k: String) -> bool:
	return _cubes.has(k) and _cubes[k]["ready"]


func loaded() -> Array:
	return _cubes.keys()


func node_of(k: String) -> Node3D:
	return _cubes[k]["node"] if _cubes.has(k) else null


## Why nobody may go into this cube yet, or "".
func why_shut(world: String, cube: Vector3i) -> String:
	var k := T4DDoors.key(world, cube)
	if is_ready_cube(k):
		return ""
	var why := poly.residency.why_shut(world, cube)
	return why if why != "" else "still being built"


func gate_is_shut(k: String, door_id: String) -> bool:
	return not _cubes.has(k) or _cubes[k]["gates"][door_id]["shut"]


## Tell it where the traveller is. Returns the cube they have just gone into, or "".
func follow(pos: Vector3) -> String:
	if map == null:
		return ""
	var into := ""
	var k := key_at(pos)
	if k != here and is_ready_cube(k) and _outside(pos, here) >= COMMIT and (poly.residency as T4DNearResidency).neighbours(here).has(k):
		var from := here
		here = k
		into = k
		entries += 1
		_feed()
		entered.emit(k, from)
	poly.tick()
	_set_gates()
	return into


## How far a place is outside a cube, level (0 inside).
func _outside(pos: Vector3, k: String) -> float:
	var w := k.get_slice("|", 0)
	var cell: Vector3i = T4DRot.cell(map.where[w]["rot"], T4DPlacement.cube_of(k)) + (map.where[w]["at"] as Vector3i)
	var q := (pos - (Vector3(cell) + Vector3.ONE * 0.5) * pitch()).abs() - Vector3.ONE * pitch() * 0.5
	return maxf(maxf(q.x, q.z), 0.0)


func _feed() -> void:
	poly.move_to(here.get_slice("|", 0), T4DPlacement.cube_of(here))
	_sync()


func _sync() -> void:
	if map == null:
		return
	var wanted: Dictionary = poly.residency.wanted
	for k: String in _cubes.keys():
		if not wanted.has(k):
			_drop(k)
	_build_next()


func _drop(k: String, now := false) -> void:
	var rec: Dictionary = _cubes[k]
	_cubes.erase(k)
	rec["ready"] = false
	var node: Node3D = rec["node"]
	if node.is_inside_tree():                            # (one still being built is let go when its builder is done)
		if now:
			node.queue_free()
		else:                                            # out of use at once; out of sight when the gate before it has risen
			node.create_tween().tween_callback(node.queue_free).set_delay(FADE)
	cube_gone.emit(k)


## One cube at a time, the one the traveller is in first.
func _build_next() -> void:
	if _building:
		return
	for k: String in poly.residency.wanted:
		if not _cubes.has(k) and poly.residency.level_of(k) == T4DResidency.FULL:
			_building = true
			await _build(k)
			_building = false
			if map != null:
				_build_next()
			return


func _build(k: String) -> void:
	var t0 := Time.get_ticks_usec()
	var w := k.get_slice("|", 0)
	var cube := T4DPlacement.cube_of(k)
	var def := map.def_of(w)
	var corner := Vector3(cube) * def.pitch
	var node := Node3D.new()
	node.name = k.replace("|", "_").replace(",", "_")
	node.transform = place_of(w) * Transform3D(Basis.IDENTITY, corner)
	var body := StaticBody3D.new()
	body.name = "Body"
	node.add_child(body)
	var rec := {"node": node, "body": body, "gates": {}, "ready": false}
	_cubes[k] = rec
	var info := {"key": k, "world": w, "cube": cube, "def": def, "corner": corner, "pitch": def.pitch, "doors": doors[k],
		"items": poly.residency.resident[k]["items"], "rails": [], "stations": []}
	for rid: String in def.rails:
		if def.cube_of_rail(rid) == cube:
			info["rails"].append(rid)
	for s: Dictionary in stations:
		if s["key"] == k:
			info["stations"].append(s["node"])
	_solid(body, info)
	for d: Dictionary in doors[k]:
		rec["gates"][d["id"]] = _gate(node, body, d, corner)
	if dress.is_valid():
		await dress.call(node, info)
	else:
		T4DPlainCube.paint(node, info)
	var spent := (Time.get_ticks_usec() - t0) / 1000.0
	if not is_same(_cubes.get(k), rec):                             # nobody wants it any more
		node.free()
		return
	add_child(node)
	await get_tree().physics_frame                       # its body is in the space after the step that follows
	await get_tree().physics_frame
	if not is_same(_cubes.get(k), rec):
		return
	var why := _no_floor(node, info)
	if why != "":
		push_error("%s has no floor %s" % [k, why])
		return
	rec["ready"] = true
	times.append({"key": k, "build_ms": spent, "ready_ms": (Time.get_ticks_usec() - t0) / 1000.0, "nodes": 1 + node.find_children("*", "", true, false).size()})
	_set_gates()
	cube_ready.emit(k)


func _no_floor(node: Node3D, info: Dictionary) -> String:
	for d: Dictionary in info["doors"]:
		var f: Transform3D = d["local"]
		if T4DProbe.ground_under(node, f * Vector3(0, 0.5 - (d["size"] as Vector2).y * 0.5, -COMMIT) - (info["corner"] as Vector3), 1.0) < 0.0:
			return "inside %s" % d["id"]
	return ""


# ------------------------------------------------------------------ what you bump into
## The blocks one wall is made of, in the face's own frame (+Z out), with a gap for each doorway: [[lowest, highest], ...].
static func wall_blocks(face: String, info: Dictionary) -> Array:
	var h: float = info["pitch"] * 0.5
	var frame := T4DFrame.of_face(info["cube"], face, info["pitch"])
	var gaps := []
	for d: Dictionary in info["doors"]:
		if d["face"] == face:
			var c: Vector3 = frame.affine_inverse() * (d["local"] as Transform3D).origin
			gaps.append(Rect2(Vector2(c.x, c.y) - (d["size"] as Vector2) * 0.5, d["size"]))
	gaps.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)
	var out := []
	var x := -h
	for g: Rect2 in gaps:
		out.append([Vector3(x, -h, -WALL), Vector3(g.position.x, -h + WALL_HEIGHT, 0)])
		out.append([Vector3(g.position.x, -h, -WALL), Vector3(g.end.x, g.position.y, 0)])
		out.append([Vector3(g.position.x, g.end.y, -WALL), Vector3(g.end.x, -h + WALL_HEIGHT, 0)])
		x = g.end.x
	out.append([Vector3(x, -h, -WALL), Vector3(h, -h + WALL_HEIGHT, 0)])
	return out.filter(func(b: Array) -> bool: return b[1].x - b[0].x > 0.001 and b[1].y - b[0].y > 0.001)


## A block of wall as a box in the cube's node: [where its middle is, its size].
static func block_in_cube(face: String, block: Array, info: Dictionary) -> Array:
	var frame := T4DFrame.of_face(info["cube"], face, info["pitch"])
	var at: Vector3 = frame * ((block[0] + block[1]) * 0.5) - (info["corner"] as Vector3)
	return [Transform3D(frame.basis, at), block[1] - block[0]]


static func _solid(body: StaticBody3D, info: Dictionary) -> void:
	var p: float = info["pitch"]
	_shape(body, _box(Vector3(p, 1.0, p)), Transform3D(Basis.IDENTITY, Vector3(p * 0.5, -0.5, p * 0.5)))
	for face: String in ["px", "nx", "pz", "nz"]:
		for b: Array in wall_blocks(face, info):
			var at := block_in_cube(face, b, info)
			_shape(body, _box(at[1]), at[0])
	for it: Dictionary in info["items"]:
		var s: Vector3 = it["size"]
		var shape: Shape3D
		match it["type"]:
			"pillar":
				shape = CylinderShape3D.new()
				shape.radius = maxf(s.x, s.z) * 0.5
				shape.height = s.y
			"ball":
				shape = SphereShape3D.new()
				shape.radius = maxf(s.x, maxf(s.y, s.z)) * 0.5
			_:
				shape = _box(s)
		_shape(body, shape, Transform3D(Basis.IDENTITY, it["at"]))


static func _box(size: Vector3) -> BoxShape3D:
	var s := BoxShape3D.new()
	s.size = size
	return s


static func _shape(body: StaticBody3D, shape: Shape3D, at: Transform3D) -> int:
	var id := body.create_shape_owner(body)
	body.shape_owner_set_transform(id, at)
	body.shape_owner_add_shape(id, shape)
	return id


# ------------------------------------------------------------------ gates
func _gate(node: Node3D, body: StaticBody3D, door: Dictionary, corner: Vector3) -> Dictionary:
	var size: Vector2 = door["size"]
	var frame: Transform3D = door["local"]
	frame.origin -= corner
	var id := _shape(body, _box(Vector3(size.x, size.y, WALL)), frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, -WALL * 0.5)))
	var mesh := MeshInstance3D.new()                     # it rises out of the ground and sinks back into it
	mesh.name = "Gate_" + str(door["id"])
	var box := BoxMesh.new()
	box.size = Vector3(size.x, size.y, WALL * 0.6)
	mesh.mesh = box
	mesh.material_override = T4DPlainCube.material(Color("7d8f6a") if door["to"] != "" else Color("6d6a60"))
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh.transform = frame * Transform3D(Basis.IDENTITY, Vector3(0, 0, -WALL * 0.5))
	node.add_child(mesh)
	return {"owner": id, "mesh": mesh, "shut": true, "rest": mesh.position, "tall": size.y, "tween": null}


## A gate stands open while the cube beyond is ready. One you may only come in by opens only for somebody on the other
## side of it, and is not shut until they are well clear of it (COMMIT).
func _set_gates() -> void:
	for k: String in _cubes:
		for d: Dictionary in doors[k]:
			var open: bool = is_ready_cube(d["to"]) if d["to"] != "" else (d["from"] != "" and here == d["from"])
			var g: Dictionary = _cubes[k]["gates"][d["id"]]
			if g["shut"] == open:
				g["shut"] = not open
				(_cubes[k]["body"] as StaticBody3D).shape_owner_set_disabled(g["owner"], open)
				_move_gate(g)


static func _move_gate(g: Dictionary) -> void:
	var mesh: MeshInstance3D = g["mesh"]
	if g["tween"] != null:
		(g["tween"] as Tween).kill()
	var to: Vector3 = g["rest"] - (Vector3.ZERO if g["shut"] else Vector3.UP * (g["tall"] + 0.05))
	if not mesh.is_inside_tree():
		mesh.position = to
		mesh.visible = g["shut"]
		return
	mesh.visible = true
	var t := mesh.create_tween()
	t.tween_property(mesh, "position", to, FADE).set_trans(Tween.TRANS_SINE)
	t.tween_callback(func() -> void: mesh.visible = g["shut"])
	g["tween"] = t


# ------------------------------------------------------------------ stations
## [{"key": its cube, "world", "node", "name", "address", "track": on the rails, "pad": where to stand, "dir"}]
func _find_stations() -> void:
	stations = []
	var worlds: Array = map.where.keys()
	worlds.sort()
	for w: String in worlds:
		var def := map.def_of(w)
		var ids: Array = def.nodes.keys()
		ids.sort()
		for id: String in ids:
			var n: Dictionary = def.nodes[id]
			if n.get("station", "") == "":
				continue
			var dir: Vector3 = place_of(w).basis * (n["dir"] as Vector3)
			var track := on_track(w, n["pos"])
			var pad := track + dir.cross(Vector3.UP).normalized() * 3.0
			pad.y = track.y - TRACK
			stations.append({"key": T4DDoors.key(w, n["cell"]), "world": w, "node": id, "name": n["station"], "address": def.address_of(id, w).text(), "track": track, "pad": pad, "dir": dir})


## The station within `reach` metres of a place, or {}.
func station_near(pos: Vector3, reach := 2.5) -> Dictionary:
	for s: Dictionary in stations:
		if s["key"] == here and Vector2(pos.x - s["pad"].x, pos.z - s["pad"].z).length() <= reach:
			return s
	return {}


func station_at(address: String) -> Dictionary:
	for s: Dictionary in stations:
		if s["address"] == address:
			return s
	return {}


## The way by rail between two stations (T4DPolyMap.ride), or {}.
func line(from: Dictionary, to: Dictionary) -> Dictionary:
	return map.ride(T4DPolyAddress.parse(from["address"]), T4DPolyAddress.parse(to["address"]))
