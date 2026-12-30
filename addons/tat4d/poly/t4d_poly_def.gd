class_name T4DPolyDef
extends RefCounted

## One world as it is authored: a polycube of giant cubes (the runbook's habitat definition), its ports on outer faces,
## and the rails that run inside its cubes from port to port. Read from plain data (habitat.json in a pack); nothing
## here draws or loads anything. `problems` says, in words, everything that is wrong with it; a definition with
## problems must not be used.
##
## Rail nodes are of three kinds, and each has an address:
##   port      on an outer face: a start, an exit or both (a T4DSocket in the old words)          w:1,0,0:px:0,-1
##   seam      on a face between two cubes of this world: where a rail goes from cube to cube      w:1,0,0:px:0,-1
##   junction  inside a cube, where rails meet                                                    w:1,0,0:in:hub
##             With a "dir" the rails leave it along that line, so a ride goes through it without a kink; with a
##             "station" (its name, which needs a dir) it is a place to get on and off.
## A rail is one edge between two nodes of the same cube, drawn as a curve that leaves a face square on.

const FLOWS := ["in", "out", "both"]     # in: a start (you may arrive here). out: an exit. both: either way.
const MAX_CELLS := 64
const MAX_PORTS := 256
const MAX_RAILS := 1024
const SAMPLES := 64

var id := ""
var revision := ""
var pitch := 16.0                        # what a definition that does not say gets; the walked worlds say 32
var lanes := 3
var cells: Array[Vector3i] = []
var shape: T4DShape
var ports := {}                          # id -> {id, cell, face, lane, flow, aperture, kind}
var nodes := {}                          # id -> {id, kind, cell, face, lane, pos, cells: [Vector3i], dir: Vector3, station: String, aperture (a seam's)}
var rails := {}                          # id -> {id, a, b, one_way, tags, cell, length, points: PackedVector3Array, along: PackedFloat32Array}
var files := {}                          # "x,y,z" -> {"full": {path, sha256, bytes}, "preview": {...}}
var problems: PackedStringArray = []
var _from := {}                          # node id -> [rail ids that touch it]


static func key(c: Vector3i) -> String:
	return "%d,%d,%d" % [c.x, c.y, c.z]


static func v3i(a: Variant) -> Variant:
	if a is Array and a.size() == 3 and _whole(a[0]) and _whole(a[1]) and _whole(a[2]):
		return Vector3i(int(a[0]), int(a[1]), int(a[2]))
	return null


static func _whole(x: Variant) -> bool:
	return (x is int or x is float) and float(x) == floorf(float(x)) and absf(float(x)) < 1.0e6


static func _num(x: Variant) -> bool:
	return (x is int or x is float) and absf(float(x)) < 1.0e6


func spacing() -> float:
	return pitch / lanes


## Where a spot on a face is, in the world's own metres.
func face_point(cell: Vector3i, face: String, lane: Vector2i) -> Vector3:
	return T4DFrame.of_face(cell, face, pitch, Vector2(lane) * spacing()).origin


func socket_of(port_id: String) -> T4DSocket:
	var p: Dictionary = ports[port_id]
	return T4DSocket.on_face(port_id, p["cell"], p["face"], pitch, p["aperture"], Vector2(p["lane"]) * spacing(), p["kind"])


func sockets() -> Array:
	var out := []
	for p: String in ports:
		out.append(socket_of(p))
	return out


func address_of(node_id: String, world: String, universe := "") -> T4DPolyAddress:
	var n: Dictionary = nodes[node_id]
	if n["kind"] == "junction":
		return T4DPolyAddress.inside(world, n["cell"], node_id, universe)
	var a := T4DPolyAddress.make(world, n["cell"], n["face"], n["lane"], universe)
	return a.canonical() if n["kind"] == "seam" else a


## The node an address names, or "" (a seam answers to either of its two names).
func node_at(a: T4DPolyAddress) -> String:
	if a.face == "in":
		return a.name if nodes.has(a.name) and nodes[a.name]["kind"] == "junction" and nodes[a.name]["cell"] == a.cube else ""
	for n: String in nodes:
		var d: Dictionary = nodes[n]
		if d["kind"] == "junction":
			continue
		var mine := T4DPolyAddress.make(a.world, d["cell"], d["face"], d["lane"], a.universe)
		if mine.same(a) or mine.twin().same(a):
			return n
	return ""


func port_at(cell: Vector3i, face: String, lane: Vector2i) -> String:
	for p: String in ports:
		var d: Dictionary = ports[p]
		if d["cell"] == cell and d["face"] == face and d["lane"] == lane:
			return p
	return ""


static func from_dict(d: Variant) -> T4DPolyDef:
	var def := T4DPolyDef.new()
	def._read(d)
	return def


func _bad(what: String) -> void:
	problems.append(what)


func _read(d: Variant) -> void:
	if not d is Dictionary:
		_bad("not a table")
		return
	if int(d.get("schema_version", 0)) != 1:
		_bad("schema_version is not 1")
	id = str(d.get("definition_id", ""))
	revision = str(d.get("revision", ""))
	if not T4DPolyAddress.is_id(id):
		_bad("definition_id is not a plain name")
	if not T4DPolyAddress.is_id(revision):
		_bad("revision is not a plain name")
	var p: Variant = d.get("lattice_pitch_m", 16)
	if not _num(p) or float(p) < 4.0 or float(p) > 1024.0:
		_bad("lattice_pitch_m must be 4 to 1024")
	else:
		pitch = float(p)
	var l: Variant = d.get("lanes", 3)
	if not _whole(l) or int(l) < 1 or int(l) > 15 or int(l) % 2 == 0:
		_bad("lanes must be an odd number, 1 to 15")
	else:
		lanes = int(l)
	var raw_cells: Variant = d.get("occupied_cells", [])
	if not raw_cells is Array or raw_cells.size() > MAX_CELLS:
		_bad("occupied_cells is missing or has more than %d" % MAX_CELLS)
		raw_cells = []
	for c: Variant in raw_cells:
		var v: Variant = v3i(c)
		if v == null:
			_bad("a cell is not three whole numbers")
		else:
			cells.append(v)
	shape = T4DShape.make(cells, pitch)
	_read_ports(d.get("sockets", []))
	if not problems.is_empty():
		return
	problems.append_array(shape.problems(sockets()))
	var rail: Variant = d.get("rail", {})
	if not rail is Dictionary:
		_bad("rail is not a table")
		return
	_read_nodes(rail.get("nodes", []))
	_read_rails(rail.get("edges", []))
	_read_files(d.get("cells", []))
	for port: String in ports:
		if not _from.has(port):
			_bad("port %s has no rail" % port)


func _read_ports(raw: Variant) -> void:
	if not raw is Array or raw.size() > MAX_PORTS:
		_bad("sockets is missing or has more than %d" % MAX_PORTS)
		return
	var half := (lanes - 1) / 2
	for s: Variant in raw:
		if not s is Dictionary:
			_bad("a socket is not a table")
			continue
		var sid := str(s.get("id", ""))
		var cell: Variant = v3i(s.get("cell"))
		var face := str(s.get("face", ""))
		var lane: Variant = s.get("lane", [0, 0])
		var ap: Variant = s.get("aperture", [4, 4])
		var flow := str(s.get("flow", "both"))
		var kind := str(s.get("class", "walk"))
		if not T4DPolyAddress.is_id(sid):
			_bad("a socket's id is not a plain name")
			continue
		if ports.has(sid):
			_bad("socket %s is listed twice" % sid)
			continue
		if cell == null or not T4DRot.AXES.has(face):
			_bad("socket %s has no good cell and face" % sid)
			continue
		if not (lane is Array and lane.size() == 2 and _whole(lane[0]) and _whole(lane[1]) and absi(int(lane[0])) <= half and absi(int(lane[1])) <= half):
			_bad("socket %s is on a lane the face doesn't have (lanes %d)" % [sid, lanes])
			continue
		if not (ap is Array and ap.size() == 2 and _num(ap[0]) and _num(ap[1]) and float(ap[0]) > 0.0 and float(ap[1]) > 0.0):
			_bad("socket %s has no good aperture" % sid)
			continue
		var la := Vector2i(int(lane[0]), int(lane[1]))
		var size := Vector2(float(ap[0]), float(ap[1]))
		if absf(la.x) * spacing() + size.x * 0.5 > pitch * 0.5 + 0.001 or absf(la.y) * spacing() + size.y * 0.5 > pitch * 0.5 + 0.001:
			_bad("socket %s hangs over the edge of its face" % sid)
			continue
		if not FLOWS.has(flow):
			_bad("socket %s: flow must be in, out or both" % sid)
			continue
		if not T4DPolyAddress.is_id(kind):
			_bad("socket %s: class is not a plain name" % sid)
			continue
		ports[sid] = {"id": sid, "cell": cell, "face": face, "lane": la, "flow": flow, "aperture": size, "kind": kind}
		nodes[sid] = {"id": sid, "kind": "port", "cell": cell, "face": face, "lane": la, "pos": face_point(cell, face, la), "cells": [cell]}


func _read_nodes(raw: Variant) -> void:
	if not raw is Array or raw.size() > MAX_RAILS:
		_bad("rail.nodes is not a list, or is too long")
		return
	var half := (lanes - 1) / 2
	for n: Variant in raw:
		if not n is Dictionary:
			_bad("a rail node is not a table")
			continue
		var nid := str(n.get("id", ""))
		var cell: Variant = v3i(n.get("cell"))
		if not T4DPolyAddress.is_id(nid) or nodes.has(nid):
			_bad("rail node %s: its id is not a plain name, or is used twice" % nid)
			continue
		if cell == null or not shape.has(cell):
			_bad("rail node %s is in a cube that isn't there" % nid)
			continue
		if n.has("face"):
			var face := str(n["face"])
			var lane: Variant = n.get("lane", [0, 0])
			if not T4DRot.AXES.has(face) or not (lane is Array and lane.size() == 2 and _whole(lane[0]) and _whole(lane[1]) and absi(int(lane[0])) <= half and absi(int(lane[1])) <= half):
				_bad("seam %s has no good face and lane" % nid)
				continue
			var other: Vector3i = cell + (T4DRot.AXES[face] as Vector3i)
			if not shape.has(other):
				_bad("seam %s is on an outer face: only a port can be there" % nid)
				continue
			var la := Vector2i(int(lane[0]), int(lane[1]))
			nodes[nid] = {"id": nid, "kind": "seam", "cell": cell, "face": face, "lane": la, "pos": face_point(cell, face, la), "cells": [cell, other], "aperture": Vector2(4, 4)}
			if n.has("aperture"):                        # the doorway round it, for worlds that are walked
				var ap: Variant = n["aperture"]
				if not (ap is Array and ap.size() == 2 and _num(ap[0]) and _num(ap[1]) and float(ap[0]) > 0.0 and float(ap[1]) > 0.0) \
						or absf(la.x) * spacing() + float(ap[0]) * 0.5 > pitch * 0.5 + 0.001 or absf(la.y) * spacing() + float(ap[1]) * 0.5 > pitch * 0.5 + 0.001:
					_bad("seam %s: its aperture is no size, or hangs over the edge of its face" % nid)
				else:
					nodes[nid]["aperture"] = Vector2(float(ap[0]), float(ap[1]))
		else:
			var at: Variant = n.get("at")
			if not (at is Array and at.size() == 3 and _num(at[0]) and _num(at[1]) and _num(at[2])):
				_bad("junction %s has no place" % nid)
				continue
			var local := Vector3(float(at[0]), float(at[1]), float(at[2]))
			if local.x < 0.0 or local.y < 0.0 or local.z < 0.0 or local.x > pitch or local.y > pitch or local.z > pitch:
				_bad("junction %s is outside its cube" % nid)
				continue
			nodes[nid] = {"id": nid, "kind": "junction", "cell": cell, "face": "in", "lane": Vector2i.ZERO, "pos": Vector3(cell) * pitch + local, "cells": [cell], "dir": Vector3.ZERO, "station": ""}
			if n.has("dir"):
				var dir: Variant = n["dir"]
				if not (dir is Array and dir.size() == 3 and _num(dir[0]) and _num(dir[1]) and _num(dir[2])) or Vector3(dir[0], dir[1], dir[2]).length() < 0.001:
					_bad("junction %s: its dir is not a direction" % nid)
				else:
					nodes[nid]["dir"] = Vector3(dir[0], dir[1], dir[2]).normalized()
			if n.has("station"):
				var title := str(n["station"]).strip_edges()
				if title == "" or title.length() > 40 or nodes[nid]["dir"] == Vector3.ZERO:
					_bad("station %s wants a name (40 letters at most) and a dir" % nid)
				else:
					nodes[nid]["station"] = title


## Which way a rail leaves a node when it runs inside `cell`: square in from a face, or straight at `toward` from a junction.
func _leave(node: Dictionary, cell: Vector3i, toward: Vector3) -> Vector3:
	if node["kind"] == "junction":
		var d: Vector3 = toward - node["pos"]
		if node["dir"] != Vector3.ZERO:
			return node["dir"] if d.dot(node["dir"]) >= 0.0 else -(node["dir"] as Vector3)
		return d.normalized() if d.length() > 0.001 else Vector3.ZERO
	var out := Vector3(T4DRot.AXES[node["face"]] as Vector3i)
	return -out if node["cell"] == cell else out


func _read_rails(raw: Variant) -> void:
	if not raw is Array or raw.size() > MAX_RAILS:
		_bad("rail.edges is not a list, or is too long")
		return
	for e: Variant in raw:
		if not e is Dictionary:
			_bad("a rail is not a table")
			continue
		var rid := str(e.get("id", ""))
		var a := str(e.get("a", ""))
		var b := str(e.get("b", ""))
		if not T4DPolyAddress.is_id(rid) or rails.has(rid):
			_bad("rail %s: its id is not a plain name, or is used twice" % rid)
			continue
		if not nodes.has(a) or not nodes.has(b) or a == b:
			_bad("rail %s does not join two nodes that are there" % rid)
			continue
		var cell: Variant = null
		for c: Vector3i in nodes[a]["cells"]:
			if (nodes[b]["cells"] as Array).has(c):
				cell = c
		if cell == null:
			_bad("rail %s leaves its cube: %s and %s share no cube" % [rid, a, b])
			continue
		var tags: Array = []
		for t: Variant in (e.get("tags", []) if e.get("tags", []) is Array else []):
			if T4DPolyAddress.is_id(str(t)):
				tags.append(str(t))
		var pa: Vector3 = nodes[a]["pos"]
		var pb: Vector3 = nodes[b]["pos"]
		var reach := minf(pa.distance_to(pb) * 0.4, pitch * 0.3)
		var points := PackedVector3Array([pa, pa + _leave(nodes[a], cell, pb) * reach, pb + _leave(nodes[b], cell, pa) * reach, pb])
		var along := PackedFloat32Array([0.0])
		var was := pa
		for i in range(1, SAMPLES + 1):
			var now := _bezier(points, float(i) / SAMPLES)
			along.append(along[i - 1] + was.distance_to(now))
			was = now
		rails[rid] = {"id": rid, "a": a, "b": b, "one_way": bool(e.get("one_way", false)), "tags": tags, "cell": cell,
			"length": along[SAMPLES], "points": points, "along": along}
		for n: String in [a, b]:
			_from[n] = _from.get(n, []) + [rid]


func _read_files(raw: Variant) -> void:
	if not raw is Array:
		_bad("cells is not a list")
		return
	for f: Variant in raw:
		var cell: Variant = v3i(f.get("cell")) if f is Dictionary else null
		if cell == null or not shape.has(cell) or files.has(key(cell)):
			_bad("a cube's files are listed for a cube that isn't there, or twice")
			continue
		var entry := {}
		for level: String in ["full", "preview"]:
			var why := T4DPack.entry_problem(f.get(level))
			if why != "":
				_bad("cube %s, %s file: %s" % [key(cell), level, why])
			else:
				entry[level] = f[level]
		if entry.size() == 2:
			files[key(cell)] = entry
	for c: Vector3i in cells:
		if not files.has(key(c)):
			_bad("cube %s has no files" % key(c))


static func _bezier(p: PackedVector3Array, t: float) -> Vector3:
	var u := 1.0 - t
	return p[0] * u * u * u + p[1] * 3.0 * u * u * t + p[2] * 3.0 * u * t * t + p[3] * t * t * t


static func _slope(p: PackedVector3Array, t: float) -> Vector3:
	var u := 1.0 - t
	return (p[1] - p[0]) * 3.0 * u * u + (p[2] - p[1]) * 6.0 * u * t + (p[3] - p[2]) * 3.0 * t * t


func rails_at(node_id: String) -> Array:
	return _from.get(node_id, [])


## A place on a rail, `s` metres from its `a` end: {pos, dir} in the world's own metres (dir points toward `b`).
func on_rail(rail_id: String, s: float) -> Dictionary:
	var r: Dictionary = rails[rail_id]
	var along: PackedFloat32Array = r["along"]
	s = clampf(s, 0.0, r["length"])
	var i := 1
	while i < SAMPLES and along[i] < s:
		i += 1
	var span := along[i] - along[i - 1]
	var t := (float(i - 1) + ((s - along[i - 1]) / span if span > 0.0 else 0.0)) / SAMPLES
	var pos := _bezier(r["points"], t)
	var ahead := _slope(r["points"], t)                  # exact, so a rail is square to its face at the very end
	return {"pos": pos, "dir": ahead.normalized() if ahead.length() > 0.0001 else Vector3.ZERO}


## The cube a point on a rail is in (a rail never leaves its cube).
func cube_of_rail(rail_id: String) -> Vector3i:
	return rails[rail_id]["cell"]


## The shortest way along the rails from one node to another inside this world:
## {"steps": [{rail, forward, length}], "length": metres}, or {} if there is none. A one-way rail is only taken a to b.
func route(from: String, to: String) -> Dictionary:
	if not nodes.has(from) or not nodes.has(to):
		return {}
	var best := {from: 0.0}
	var came := {}
	var open := [from]
	var done := {}
	while not open.is_empty():
		var at := ""
		for n: String in open:
			if at == "" or best[n] < best[at] or (best[n] == best[at] and n < at):
				at = n
		open.erase(at)
		if at == to:
			break
		done[at] = true
		for rid: String in rails_at(at):
			var r: Dictionary = rails[rid]
			var forward: bool = r["a"] == at
			if not forward and r["one_way"]:
				continue
			var next: String = r["b"] if forward else r["a"]
			var cost: float = best[at] + r["length"]
			if not done.has(next) and (not best.has(next) or cost < best[next]):
				best[next] = cost
				came[next] = {"rail": rid, "forward": forward, "length": r["length"], "from": at}
				if not open.has(next):
					open.append(next)
	if not best.has(to) or (from != to and not came.has(to)):
		return {}
	var steps := []
	var n := to
	while n != from:
		steps.push_front(came[n])
		n = came[n]["from"]
	return {"steps": steps, "length": best[to]}
