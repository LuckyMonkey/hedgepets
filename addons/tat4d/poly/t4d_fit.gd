class_name T4DFit
extends RefCounted

## Fitting worlds together like puzzle pieces. Each world is put on one shared lattice (the map) with a turn and a
## place; nothing may overlap. Where an outer face of one world lies against an outer face of another, the ports at the
## same spot on that face join. The same pieces placed differently give a different map.
##
## The answer is an ordinary list of one-way joins (the runbook's directed edges): fitting is a way of making the
## graph, not a second kind of world. Ports left without a join are capped, each with a reason.

const CAPS := {
	"open": "nothing is placed against it",
	"wall": "a cube is against it, with no port at this spot",
	"class": "the ports are for different kinds of travel",
	"size": "the openings are different sizes",
	"flow": "neither end lets anything through that way round",
}


## `defs`: definition id -> T4DPolyDef. `placements`: [{"world", "definition", "rot", "at": [x, y, z]}].
## Returns {"problems": [...], "where": {world: {def, rot, at}}, "faces": [...], "joins": [...], "capped": [...]}.
##   joins:  {a, a_port, b, b_port, a_to_b, b_to_a, turn, turn_back, spot}    (each pair once, a before b by name)
##   capped: {world, port, why}
##   faces:  {a, b, spot}     every pair of cube faces that touch between two worlds, ports or not
static func fit(defs: Dictionary, placements: Variant) -> Dictionary:
	var out := {"problems": PackedStringArray(), "where": {}, "faces": [], "joins": [], "capped": []}
	var bad: PackedStringArray = out["problems"]
	if not placements is Array or placements.is_empty() or placements.size() > 256:
		bad.append("placements is missing, empty or too long")
		return out
	var pitch := 0.0
	var lanes := 0
	for p: Variant in placements:
		if not p is Dictionary:
			bad.append("a placement is not a table")
			continue
		var world := str(p.get("world", ""))
		var at: Variant = T4DPolyDef.v3i(p.get("at"))
		var rot := str(p.get("rot", T4DRot.NONE))
		if not T4DPolyAddress.is_id(world) or out["where"].has(world):
			bad.append("world %s: not a plain name, or placed twice" % world)
		elif not defs.has(p.get("definition")):
			bad.append("world %s is of a definition that isn't there: %s" % [world, str(p.get("definition"))])
		elif at == null or not T4DRot.is_turn(rot):
			bad.append("world %s has no good place and turn" % world)
		else:
			var def: T4DPolyDef = defs[p["definition"]]
			if pitch == 0.0:
				pitch = def.pitch
				lanes = def.lanes
			if not def.problems.is_empty():
				bad.append("world %s: its definition %s has problems" % [world, def.id])
			elif def.pitch != pitch or def.lanes != lanes:
				bad.append("world %s is on a different lattice (pitch %s, lanes %d) from the first (%s, %d)" % [world, def.pitch, def.lanes, pitch, lanes])
			else:
				out["where"][world] = {"def": def, "rot": rot, "at": at}
	if not bad.is_empty():
		return out
	var filled := {}                                     # map cell -> world
	var worlds: Array = out["where"].keys()
	worlds.sort()
	for w: String in worlds:
		var here: Dictionary = out["where"][w]
		for c: Vector3i in (here["def"] as T4DPolyDef).cells:
			var m: Vector3i = T4DRot.cell(here["rot"], c) + (here["at"] as Vector3i)
			if filled.has(m):
				bad.append("%s and %s both fill cube %s of the map" % [filled[m], w, T4DPolyDef.key(m)])
			filled[m] = w
	if not bad.is_empty():
		return out
	var touching := {}
	for m: Vector3i in filled:
		for f: String in ["px", "py", "pz"]:
			var n: Vector3i = m + (T4DRot.AXES[f] as Vector3i)
			if filled.has(n) and filled[n] != filled[m]:
				var pair := [filled[m], filled[n]]
				out["faces"].append({"a": pair[0], "b": pair[1], "spot": "%s:%s" % [T4DPolyDef.key(m), f]})
				touching[pair[0] + "|" + pair[1]] = true
	var joined := {}
	for w: String in worlds:
		var here: Dictionary = out["where"][w]
		var def: T4DPolyDef = here["def"]
		var ids: Array = def.ports.keys()
		ids.sort()
		for pid: String in ids:
			if joined.has(w + "/" + pid):
				continue
			var port: Dictionary = def.ports[pid]
			var spot := T4DPolyAddress.make(w, port["cell"], port["face"], port["lane"]).placed(here["rot"], here["at"])
			var beyond := spot.twin()
			if not filled.has(beyond.cube):
				out["capped"].append({"world": w, "port": pid, "why": "open"})
				continue
			var other: String = filled[beyond.cube]
			var there: Dictionary = out["where"][other]
			var odef: T4DPolyDef = there["def"]
			var local := beyond.unplaced(there["rot"], there["at"])
			var oid := odef.port_at(local.cube, local.face, local.lane)
			if oid == "":
				out["capped"].append({"world": w, "port": pid, "why": "wall"})
				continue
			var oport: Dictionary = odef.ports[oid]
			var why := ""
			var a_to_b: bool = port["flow"] != "in" and oport["flow"] != "out"
			var b_to_a: bool = oport["flow"] != "in" and port["flow"] != "out"
			var turn := _turn(here, port, there, oport)
			var size: Vector2 = port["aperture"]
			if port["kind"] != oport["kind"]:
				why = "class"
			elif not size.is_equal_approx(oport["aperture"]) or (turn % 2 == 1 and not is_equal_approx(size.x, size.y)):
				why = "size"
			elif not a_to_b and not b_to_a:
				why = "flow"
			joined[other + "/" + oid] = true
			if why != "":
				out["capped"].append({"world": w, "port": pid, "why": why})
				out["capped"].append({"world": other, "port": oid, "why": why})
				continue
			out["joins"].append({"a": w, "a_port": pid, "b": other, "b_port": oid, "a_to_b": a_to_b, "b_to_a": b_to_a,
				"turn": turn, "turn_back": _turn(there, oport, here, port), "spot": "%s:%s:%d,%d" % [T4DPolyDef.key(spot.cube), spot.face, spot.lane.x, spot.lane.y]})
	return out


## Where to put a world so that its port lies against a port of one that is already placed: {"rot", "at"} (as a
## placement has them), or {} when no turn about the vertical axis does it (a door cannot meet a hole in a floor).
## It only says where: whether the two then join, and whether anything is in the way, is for the map to say.
static func snap(where: Dictionary, port_id: String, def: T4DPolyDef, def_port: String) -> Dictionary:
	var port: Dictionary = (where["def"] as T4DPolyDef).ports[port_id]
	var other: Dictionary = def.ports[def_port]
	var want := T4DPolyAddress.make("x", port["cell"], port["face"], port["lane"]).placed(where["rot"], where["at"]).twin()
	for rot: String in T4DRot.YAW:
		var got := T4DPolyAddress.make("x", other["cell"], other["face"], other["lane"]).placed(rot, Vector3i.ZERO)
		if got.face == want.face and got.lane == want.lane:
			return {"rot": rot, "at": want.cube - got.cube}
	return {}


## Where a placed world stands on the map, in metres: what carries its own space to the map's.
static func placement(where: Dictionary) -> Transform3D:
	var def: T4DPolyDef = where["def"]
	return Transform3D(T4DRot.basis(where["rot"]), Vector3(where["at"] as Vector3i) * def.pitch)


## Carries a pose at socket `from` to where it is at socket `to`, with the far socket's frame turned `turn` quarter
## turns about its own outward axis first (T4DFrame.between is turn 0).
static func between(from: Transform3D, to: Transform3D, turn: int) -> Transform3D:
	return to * Transform3D(Basis(Vector3.BACK, turn * PI * 0.5), Vector3.ZERO) * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO) * from.affine_inverse()


static func _frame(where: Dictionary, port: Dictionary) -> Transform3D:
	var def: T4DPolyDef = where["def"]
	return T4DFrame.of_face(port["cell"], port["face"], def.pitch, Vector2(port["lane"] as Vector2i) * def.spacing())


## The quarter turns that make walking through the join the same as walking across the map: with it, the crossing
## carries a traveller to exactly where the two placements say the far side is.
static func _turn(from_where: Dictionary, from_port: Dictionary, to_where: Dictionary, to_port: Dictionary) -> int:
	var want := (placement(to_where).affine_inverse() * placement(from_where)).basis
	for k in range(4):
		if between(_frame(from_where, from_port), _frame(to_where, to_port), k).basis.is_equal_approx(want):
			return k
	return 0
