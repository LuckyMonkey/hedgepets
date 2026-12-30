extends SceneTree

## The polycube model of addons/tat4d/poly, with no game and nothing drawn: turns and addresses, world shapes and what
## must be turned down, rails and the ways along them, fitting worlds into maps (three maps of the same six pieces),
## routes across a map, the cube pack (written, read, tampered with) and which cubes are kept as a traveller moves.
## Every part prints PASS or FAIL with how many things it checked.
##   godot --headless --audio-driver Dummy --path . --script tools/checks/tat4d_poly_check.gd
## Give it `-- <folder>` to also compare the pack with one on disk (deploy/web/tat4d_packs/polydemo).

const Fixtures := preload("res://addons/tat4d/examples/polycube/poly_fixtures.gd")

var _failed := 0
var _checked := 0
var _part_failed := 0
var _part_checked := 0
var _parts_failed := 0
var _defs := {}
var _maps := {}
var _pack := {}


func _init() -> void:
	call_deferred("_run")


func _want(ok: bool, what: String) -> void:
	_checked += 1
	_part_checked += 1
	if not ok:
		_failed += 1
		_part_failed += 1
		print("  FAIL: ", what)


func _part(name: String, note: String) -> void:
	if _part_failed > 0:
		_parts_failed += 1
		print("FAIL %s: %d of %d checks failed. %s" % [name, _part_failed, _part_checked, note])
	else:
		print("PASS %s: %d checks. %s" % [name, _part_checked, note])
	_part_failed = 0
	_part_checked = 0


func _run() -> void:
	_turns()
	_addresses()
	_shapes()
	_rails()
	_fits()
	_routes()
	_packs()
	_residency()
	print("PASS tat4d_poly_check (%d checks in 8 parts)" % _checked if _failed == 0 else "FAIL tat4d_poly_check: %d of %d checks failed, in %d of 8 parts" % [_failed, _checked, _parts_failed])
	quit(1 if _failed > 0 else 0)


func _turns() -> void:
	var all := T4DRot.all()
	var seen := {}
	for r: String in all:
		var b := T4DRot.basis(r)
		seen[str(T4DRot.images(r))] = true
		_want(absf(b.determinant() - 1.0) < 0.0001, "%s is not a proper turn" % r)
		_want(T4DRot.compose(T4DRot.inverse(r), r) == T4DRot.NONE and T4DRot.compose(r, T4DRot.inverse(r)) == T4DRot.NONE, "%s has no inverse" % r)
	_want(all.size() == 24 and seen.size() == 24, "there are not 24 different turns (%d, %d)" % [all.size(), seen.size()])
	_want(not T4DRot.is_turn("pxnx") and not T4DRot.is_turn("pxpx") and not T4DRot.is_turn("up") and T4DRot.is_turn("nzpy"), "is_turn lets a bad turn through")
	for k in range(4):
		_want(T4DRot.basis(T4DRot.YAW[k]).is_equal_approx(Basis(Vector3.UP, k * PI * 0.5)), "YAW[%d] is not %d quarter turns about up" % [k, k])
	# a turned port is exactly where turning the world puts it, on every face and lane, for every turn
	var pitch := 16.0
	var step := pitch / 3.0
	var spots := 0
	var rolled := 0
	for r: String in all:
		for f: String in T4DRot.AXES:
			for cell: Vector3i in [Vector3i(0, 0, 0), Vector3i(2, -1, 3)]:
				for lane: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(-1, 1)]:
					var was := T4DFrame.of_face(cell, f, pitch, Vector2(lane) * step)
					var f2 := T4DRot.face(r, f)
					var now := T4DFrame.of_face(T4DRot.cell(r, cell), f2, pitch, Vector2(T4DRot.lane(r, f, lane)) * step)
					spots += 1
					_want((T4DRot.basis(r) * was.origin).distance_to(now.origin) < 0.001, "turn %s moves %s %s %s to the wrong spot" % [r, cell, f, lane])
					var roll := T4DRot.roll(r, f)
					rolled += int(roll != 0)
					_want((T4DRot.basis(r) * was.basis).is_equal_approx(now.basis * Basis(Vector3.BACK, roll * PI * 0.5)), "turn %s of face %s: roll %d is wrong" % [r, f, roll])
	for r: String in T4DRot.YAW:
		for f: String in ["px", "nx", "pz", "nz"]:
			_want(T4DRot.roll(r, f) == 0 and T4DRot.lane(r, f, Vector2i(1, -1)) == Vector2i(1, -1), "a wall turned about up (%s, %s) changed its lanes" % [r, f])
	_part("turns", "24 turns; %d turned ports land where the turned world puts them (%d of them rolled in their face)" % [spots, rolled])


func _addresses() -> void:
	var good := ["oak1", "oak1:1,0,0", "oak1:1,0,0:px:0,-1", "woods/oak1:1,0,0:px:0,-1", "woods/oak1:-2,3,10:ny:1,1", "k1:1,1,1:in:c3", "polydemo/i1:0,0,0:nx:0,-1"]
	for t: String in good:
		var a := T4DPolyAddress.parse(t)
		_want(a != null and a.text() == t, "%s did not read and write back the same (%s)" % [t, a.text() if a != null else "null"])
	_want(T4DPolyAddress.parse("oak1:1,0,0:px:0").text() == "oak1:1,0,0:px:0,0", "lane 0 is not the middle of the face")
	var bad := ["", "Oak1", "oak 1", "oak1:1,0", "oak1:1,0,0:px", "oak1:1,0,0:up:0,0", "oak1:1,0,0:px:a,b", "oak1:1,0,0:px:0,0:9", "a/b/c:0,0,0", "oak1:1.5,0,0",
		"oak1:1,0,0:in:Bad Name", "../oak1", "oak1:99999999,0,0"]
	for t: String in bad:
		_want(T4DPolyAddress.parse(t) == null and T4DPolyAddress.why_not(t) != "", "'%s' was read as an address" % t)
	var a := T4DPolyAddress.parse("woods/oak1:1,0,0:px:1,-1")
	_want(a.uri() == "tat4d://woods/instance/oak1/cell/1,0,0/face/px/lane/1,-1", "the long form is wrong: %s" % a.uri())
	_want(a.twin().text() == "woods/oak1:2,0,0:nx:-1,-1" and a.twin().twin().same(a), "the other name of a spot on a face is wrong: %s" % a.twin().text())
	_want(a.twin().canonical().same(a) and a.canonical().same(a), "canonical() does not pick the positive side")
	var n := 0
	for f: String in T4DRot.AXES:
		for lane: Vector2i in [Vector2i(0, 0), Vector2i(1, -1), Vector2i(-1, 0)]:
			var x := T4DPolyAddress.make("w", Vector3i(1, 2, 3), f, lane)
			var t := x.twin()
			n += 1
			_want(T4DFrame.of_face(x.cube, x.face, 16.0, Vector2(x.lane) * 4.0).origin.distance_to(T4DFrame.of_face(t.cube, t.face, 16.0, Vector2(t.lane) * 4.0).origin) < 0.001,
				"the two names of %s are not the same spot" % x.text())
	var kept := 0
	for r: String in T4DRot.all():
		for at: Vector3i in [Vector3i.ZERO, Vector3i(5, -2, 7)]:
			for t: String in ["w:1,0,0:px:1,-1", "w:0,2,-1:ny:0,1", "w:3,0,0", "w:1,1,1:in:c3"]:
				var x := T4DPolyAddress.parse(t)
				var p := x.placed(r, at)
				kept += 1
				_want(p.unplaced(r, at).same(x) and p.world == "w", "%s turned %s and moved %s did not come back (%s)" % [t, r, at, p.unplaced(r, at).text()])
	var moved := T4DPolyAddress.parse("w:1,0,0:px:0,-1").placed("nzpy", Vector3i(4, 0, 0))
	_want(moved.text() == "w:4,0,-2:nz:0,-1", "a quarter turn about up puts w:1,0,0:px:0,-1 at %s" % moved.text())
	_part("addresses", "%d read and written, %d refused, %d twins, %d placed and brought back unchanged" % [good.size(), bad.size(), n, kept])


func _def(id: String, change := Callable()) -> T4DPolyDef:
	var d: Dictionary = Fixtures.def_of(id).duplicate(true)
	d["cells"] = []
	for c: Array in d["occupied_cells"]:
		var e := {"path": "defs/x/cells/c.json", "sha256": "0".repeat(64), "bytes": 10}
		d["cells"].append({"cell": c, "full": e, "preview": e})
	if change.is_valid():
		change.call(d)
	return T4DPolyDef.from_dict(d)


func _refused(id: String, change: Callable, word: String) -> void:
	var def := _def(id, change)
	_want(not def.problems.is_empty() and "\n".join(def.problems).contains(word), "a bad world got through, or for the wrong reason (wanted '%s', got %s)" % [word, def.problems])


func _shapes() -> void:
	var ports := 0
	var rails := 0
	for id: String in Fixtures.SHAPES:
		var def := _def(id)
		_want(def.problems.is_empty(), "%s has problems: %s" % [id, def.problems])
		_want(def.cells.size() == 4 and def.pitch == 16.0 and def.lanes == 3, "%s is not four 16 m cubes with 3 lanes" % id)
		_want(def.ports.size() == (Fixtures.SHAPES[id][1] as Dictionary).size(), "%s lost a port" % id)
		ports += def.ports.size()
		rails += def.rails.size()
		for p: String in def.ports:
			var a := def.address_of(p, "w")
			_want(def.node_at(a) == p and def.node_at(T4DPolyAddress.parse(a.text())) == p, "%s: port %s is not found by its address %s" % [id, p, a.text()])
		for nid: String in def.nodes:
			var a := def.address_of(nid, "w")
			_want(def.node_at(a) == nid and (def.nodes[nid]["kind"] != "seam" or def.node_at(a.twin()) == nid), "%s: node %s is not found by its address %s" % [id, nid, a.text()])
	_want(_def("piece_k").cells.has(Vector3i(1, 1, 1)) and _def("piece_k").ports["up"]["flow"] == "in" and _def("piece_o").ports["down"]["flow"] == "out", "the shafts are not a start and an exit")
	var before := _checked
	_refused("piece_i", func(d: Dictionary) -> void: d["occupied_cells"][3] = [5, 0, 0]; d["cells"][3]["cell"] = [5, 0, 0]; d["sockets"] = d["sockets"].filter(func(s: Dictionary) -> bool: return s["id"] != "e"), "joined face to face")
	_refused("piece_i", func(d: Dictionary) -> void: d["occupied_cells"].append([0, 0, 0]), "listed twice")
	_refused("piece_i", func(d: Dictionary) -> void: d["occupied_cells"] = [], "no cells")
	_refused("piece_i", func(d: Dictionary) -> void: d["sockets"][0]["face"] = "nx"; d["sockets"][0]["cell"] = [1, 0, 0], "inside face")
	_refused("piece_i", func(d: Dictionary) -> void: d["sockets"].append(d["sockets"][0].duplicate()), "listed twice")
	_refused("piece_i", func(d: Dictionary) -> void: var s: Dictionary = d["sockets"][0].duplicate(); s["id"] = "again"; d["sockets"].append(s), "overlap")
	_refused("piece_i", func(d: Dictionary) -> void: d["sockets"][0]["lane"] = [2, 0], "lane the face doesn't have")
	_refused("piece_i", func(d: Dictionary) -> void: d["sockets"][0]["aperture"] = [4, 7], "hangs over the edge")
	_refused("piece_i", func(d: Dictionary) -> void: d["sockets"][0]["flow"] = "sideways", "flow must be")
	_refused("piece_i", func(d: Dictionary) -> void: d["sockets"][0]["cell"] = [9, 0, 0], "cell that isn't there")
	_refused("piece_i", func(d: Dictionary) -> void: d["lanes"] = 4, "odd number")
	_refused("piece_i", func(d: Dictionary) -> void: d["lattice_pitch_m"] = 2, "4 to 1024")
	_refused("piece_i", func(d: Dictionary) -> void: d["schema_version"] = 2, "schema_version")
	_refused("piece_i", func(d: Dictionary) -> void: d["definition_id"] = "Piece I", "plain name")
	_refused("piece_i", func(d: Dictionary) -> void: d["rail"]["nodes"].append({"id": "bad", "cell": [0, 0, 0], "face": "nx", "lane": [0, 0]}), "outer face")
	_refused("piece_i", func(d: Dictionary) -> void: d["rail"]["nodes"][0]["at"] = [8, 20, 8], "outside its cube")
	_refused("piece_i", func(d: Dictionary) -> void: d["rail"]["edges"].append({"id": "far", "a": "c0", "b": "c3"}), "share no cube")
	_refused("piece_i", func(d: Dictionary) -> void: d["rail"]["edges"].append({"id": "nowhere", "a": "c0", "b": "ghost"}), "two nodes that are there")
	_refused("piece_i", func(d: Dictionary) -> void: d["rail"]["edges"] = d["rail"]["edges"].filter(func(e: Dictionary) -> bool: return e["b"] != "w"), "port w has no rail")
	_refused("piece_i", func(d: Dictionary) -> void: d["cells"].pop_back(), "has no files")
	_refused("piece_i", func(d: Dictionary) -> void: d["cells"][0]["full"] = {"path": "../../etc/passwd.json", "sha256": "0".repeat(64), "bytes": 10}, "stay inside the pack")
	_part("shapes", "6 worlds (I, L, T, S, O and one on two levels), %d ports, %d rails; %d bad worlds turned down, each for its own reason" % [ports, rails, _checked - before])


func _rails() -> void:
	var i := _def("piece_i")
	var through := i.route("w", "e")
	_want(not through.is_empty() and through["steps"].size() == 8 and through["length"] > 63.9 and through["length"] < 66.0, "the long piece end to end is not 8 rails and about 64 m: %s" % through.get("length", -1.0))
	_want(i.route("w", "w").get("length", -1.0) == 0.0 and i.route("w", "ghost").is_empty(), "a route to itself or to nothing")
	var total := 0.0
	for s: Dictionary in through.get("steps", []):
		total += s["length"]
	_want(absf(total - through.get("length", 0.0)) < 0.001, "a route's length is not the sum of its rails")
	var o := _def("piece_o")
	_want(not o.route("w", "down").is_empty() and o.route("down", "w").is_empty(), "the shaft in piece_o's floor is not one way (out)")
	var k := _def("piece_k")
	_want(not k.route("up", "w").is_empty() and k.route("w", "up").is_empty(), "the shaft in piece_k's ceiling is not one way (in)")
	var round1 := o.route("w", "e")
	var round2 := o.route("e", "w")
	_want(not round1.is_empty() and absf(round1["length"] - round2["length"]) < 0.001, "across the square piece and back are different lengths")
	var samples := 0
	var seams := 0
	for id: String in Fixtures.SHAPES:
		var def := _def(id)
		for rid: String in def.rails:
			var r: Dictionary = def.rails[rid]
			_want((def.on_rail(rid, 0.0)["pos"] as Vector3).distance_to(def.nodes[r["a"]]["pos"]) < 0.001 and (def.on_rail(rid, r["length"])["pos"] as Vector3).distance_to(def.nodes[r["b"]]["pos"]) < 0.001,
				"%s rail %s does not start and end on its nodes" % [id, rid])
			var lo := Vector3(r["cell"] as Vector3i) * def.pitch - Vector3.ONE * 0.001
			var hi := lo + Vector3.ONE * (def.pitch + 0.002)
			var inside := true
			var even := true
			var was: Vector3 = def.on_rail(rid, 0.0)["pos"]
			for n in range(1, 33):
				var p: Vector3 = def.on_rail(rid, r["length"] * n / 32.0)["pos"]
				inside = inside and p.x >= lo.x and p.y >= lo.y and p.z >= lo.z and p.x <= hi.x and p.y <= hi.y and p.z <= hi.z
				even = even and absf(was.distance_to(p) - r["length"] / 32.0) < r["length"] / 32.0 * 0.2
				was = p
				samples += 1
			_want(inside, "%s rail %s leaves its cube" % [id, rid])
			_want(even, "%s rail %s is not paced evenly by metres" % [id, rid])
			for end: Array in [[r["a"], 0.0], [r["b"], r["length"]]]:
				var node: Dictionary = def.nodes[end[0]]
				if node["kind"] != "junction":
					var normal := Vector3(T4DRot.AXES[node["face"]] as Vector3i)
					_want(absf(absf((def.on_rail(rid, end[1])["dir"] as Vector3).dot(normal)) - 1.0) < 0.01, "%s rail %s does not meet face %s square on" % [id, rid, node["face"]])
		for nid: String in def.nodes:
			if def.nodes[nid]["kind"] == "seam":
				seams += 1
				var two := def.rails_at(nid)
				_want(two.size() == 2 and def.rails[two[0]]["cell"] != def.rails[two[1]]["cell"], "%s seam %s does not join rails of two cubes" % [id, nid])
				var d0: Vector3 = def.on_rail(two[0], def.rails[two[0]]["length"] if def.rails[two[0]]["b"] == nid else 0.0)["dir"]
				var d1: Vector3 = def.on_rail(two[1], def.rails[two[1]]["length"] if def.rails[two[1]]["b"] == nid else 0.0)["dir"]
				_want(absf(absf(d0.dot(d1)) - 1.0) < 0.01, "%s: the rail bends at seam %s" % [id, nid])
	_part("rails", "%d points on rails, all inside their cubes and evenly paced; %d seams crossed without a bend; two one-way shafts" % [samples, seams])


func _load() -> void:
	_pack = Fixtures.pack()
	if _pack["files"].is_empty():
		return
	var cat: Dictionary = T4DPack.read_catalog(_pack["files"]["catalog.json"])["catalog"]
	for e: Dictionary in cat["definitions"]:
		_defs[e["definition_id"]] = T4DPolyDef.from_dict(T4DPack.parse(_pack["files"][e["path"]]))
	for e: Dictionary in cat["maps"]:
		_maps[e["map_id"]] = T4DPolyMap.from_dict(T4DPack.parse(_pack["files"][e["path"]]), _defs, cat["world_id"])


func _pairs(map: T4DPolyMap) -> Array:
	var out := {}
	for k: String in map.edges:
		var e: Dictionary = map.edges[k]
		var two := [e["from"] + "/" + e["from_port"], e["to"] + "/" + e["to_port"]]
		two.sort()
		out["%s=%s" % two] = true
	var keys := out.keys()
	keys.sort()
	return keys


func _map_with(placements: Array, extra := {}) -> T4DPolyMap:
	var d := {"schema_version": 1, "map_id": "test", "graph_revision": "r", "placements": placements, "entry_points": [{"world": placements[0]["world"], "port": "w"}]}
	d.merge(extra)
	return T4DPolyMap.from_dict(d, _defs, "polydemo")


func _fits() -> void:
	_load()
	_want(_pack["problems"].is_empty() and _maps.size() == 3, "the fixture pack did not build: %s" % [_pack["problems"]])
	if _maps.size() != 3:
		_part("fitting", "not run")
		return
	var expect := {
		"chain": ["i1/e=t1/w", "i1/n=k1/s", "l1/e=s1/w", "l1/n=t1/s", "o1/w=t1/e"],
		"ring": ["i1/s=l1/e", "i1/w=o1/n", "l1/n=t1/w", "o1/e=t1/s", "o1/w=s1/e"],
		"tower": ["i1/e=t1/w", "i1/w=k1/e", "k1/s=l1/n", "k1/up=o1/down", "k1/w=t1/e", "o1/e=s1/w"],
	}
	var edges := {"chain": 10, "ring": 10, "tower": 11}
	var notes: PackedStringArray = []
	for id: String in ["chain", "ring", "tower"]:
		var m: T4DPolyMap = _maps[id]
		_want(m.problems.is_empty(), "map %s has problems: %s" % [id, m.problems])
		_want(_pairs(m) == expect[id], "map %s joins %s, not %s" % [id, _pairs(m), expect[id]])
		_want(m.edges.size() == edges[id], "map %s has %d one-way edges, not %d" % [id, m.edges.size(), edges[id]])
		var total_ports := 0
		for w: String in m.where:
			total_ports += m.def_of(w).ports.size()
			for p: String in m.def_of(w).ports:
				var led := not m.edge(w, p).is_empty()
				var arrives := false
				for k: String in m.edges:
					arrives = arrives or (m.edges[k]["to"] == w and m.edges[k]["to_port"] == p)
				_want(led or arrives or m.why_capped(w, p) != "", "map %s: port %s/%s is neither joined nor capped with a reason" % [id, w, p])
				_want(not ((led or arrives) and m.why_capped(w, p) != ""), "map %s: port %s/%s is both joined and capped" % [id, w, p])
		# walking through a fitted join is the same as walking across the map
		for k: String in m.edges:
			var e: Dictionary = m.edges[k]
			if e["kind"] == "fit":
				var across := T4DFit.placement(m.where[e["to"]]).affine_inverse() * T4DFit.placement(m.where[e["from"]])
				_want(m.map_of(e).is_equal_approx(across), "map %s: crossing %s does not land where the placements say" % [id, e["id"]])
		notes.append("%s %d joins of %d ports (%d capped), %d faces touching" % [id, _pairs(m).size(), total_ports, m.capped.size(), m.faces.size()])
	_want(_pairs(_maps["chain"]) != _pairs(_maps["ring"]) and _pairs(_maps["ring"]) != _pairs(_maps["tower"]) and _pairs(_maps["chain"]) != _pairs(_maps["tower"]), "the three maps are not three different maps")
	_want(_maps["ring"].def_of("o1") == _maps["chain"].def_of("o1") and _maps["tower"].def_of("o1") == _maps["chain"].def_of("o1"), "the maps do not share one definition of a piece")
	_want(_maps["tower"].edge("o1", "down").get("to", "") == "k1" and _maps["tower"].edge("k1", "up").is_empty(), "the fall from o1 into k1 is not one way")
	_want(_maps["tower"].edge("i1", "e").get("kind", "") == "link" and _maps["tower"].edge("t1", "w").get("to", "") == "i1", "the join written by hand is missing")
	_want(_maps["chain"].why_capped("s1", "e") == T4DFit.CAPS["open"] and _maps["tower"].why_capped("o1", "n") == T4DFit.CAPS["open"], "an open port has no reason")
	# the whole map turned any of the 24 ways is the same map: same joins by name
	var same := 0
	var rolled := 0
	for r: String in T4DRot.all():
		var turned := []
		for w: String in ["i1", "k1", "l1", "o1", "s1", "t1"]:
			var here: Dictionary = _maps["tower"].where[w]
			turned.append({"world": w, "definition": (here["def"] as T4DPolyDef).id, "rot": T4DRot.compose(r, here["rot"]), "at": [0, 0, 0]})
			var at := T4DRot.cell(r, here["at"])
			# a placed cube c stands at turn(c) + at; turning the lot turns both
			var first := T4DRot.cell(r, T4DRot.cell(here["rot"], Vector3i.ZERO) + (here["at"] as Vector3i)) - T4DRot.cell(T4DRot.compose(r, here["rot"]), Vector3i.ZERO)
			turned[-1]["at"] = [first.x, first.y, first.z]
		var m := _map_with(turned, {"entry_points": [{"world": "s1", "port": "e"}]})
		same += 1
		_want(m.problems.is_empty() and _pairs(m) == expect["tower"].filter(func(p: String) -> bool: return p != "i1/e=t1/w"), "the tower turned %s is a different map: %s %s" % [r, m.problems, _pairs(m)])
		for k: String in m.edges:
			var e: Dictionary = m.edges[k]
			_want(m.map_of(e).is_equal_approx(T4DFit.placement(m.where[e["to"]]).affine_inverse() * T4DFit.placement(m.where[e["from"]])), "tower turned %s: crossing %s lands in the wrong place" % [r, e["id"]])
	# a world turned on its own above another: the shaft still joins, and the crossing has to roll to match the map
	for q in range(1, 4):
		var o_at := Vector3i(1, 2, 1) - T4DRot.cell(T4DRot.YAW[q], Vector3i.ZERO)
		var m := _map_with([{"world": "k1", "definition": "piece_k", "rot": "pxpy", "at": [0, 0, 0]}, {"world": "o1", "definition": "piece_o", "rot": T4DRot.YAW[q], "at": [o_at.x, o_at.y, o_at.z]}])
		var e: Dictionary = m.edge("o1", "down")
		_want(m.problems.is_empty() and e.get("to", "") == "k1" and e.get("turn", 0) != 0, "piece_o turned %d quarter turns above piece_k: %s, edge %s" % [q, m.problems, e])
		if not e.is_empty():
			rolled += 1
			_want(m.map_of(e).is_equal_approx(T4DFit.placement(m.where["k1"]).affine_inverse() * T4DFit.placement(m.where["o1"])), "piece_o turned %d: the fall lands in the wrong place" % q)
			_want(not T4DFrame.between(m.def_of("o1").socket_of("down").frame, m.def_of("k1").socket_of("up").frame).is_equal_approx(m.map_of(e)), "piece_o turned %d: the roll made no difference" % q)
	var before := _checked
	var i0 := {"world": "i1", "definition": "piece_i", "rot": "pxpy", "at": [0, 0, 0]}
	_want("\n".join(_map_with([i0, {"world": "t1", "definition": "piece_t", "rot": "pxpy", "at": [3, 0, 0]}]).problems).contains("both fill cube"), "two worlds in one cube were allowed")
	_want("\n".join(_map_with([i0, i0]).problems).contains("placed twice"), "a world placed twice was allowed")
	_want("\n".join(_map_with([i0, {"world": "x1", "definition": "piece_x", "rot": "pxpy", "at": [9, 0, 0]}]).problems).contains("isn't there"), "a world of no definition was allowed")
	_want("\n".join(_map_with([i0, {"world": "t1", "definition": "piece_t", "rot": "pxnx", "at": [9, 0, 0]}]).problems).contains("turn"), "a turn that is no turn was allowed")
	var wall := _map_with([i0, {"world": "l1", "definition": "piece_l", "rot": "pxpy", "at": [4, 0, -1]}])
	_want(wall.problems.is_empty() and wall.edges.is_empty() and wall.why_capped("i1", "e") == T4DFit.CAPS["wall"] and wall.faces.size() == 1, "a port against a blank wall was not capped as a wall: %s" % [wall.problems])
	var falls := _map_with([{"world": "k1", "definition": "piece_k", "rot": "pxpy", "at": [0, 0, 0]}, {"world": "k2", "definition": "piece_k", "rot": "pxpy", "at": [0, 2, 0]}])
	_want(falls.problems.is_empty() and falls.edges.is_empty() and falls.why_capped("k1", "up") == T4DFit.CAPS["wall"] and falls.why_capped("k2", "up") == T4DFit.CAPS["open"], "a ceiling shaft under a blank floor: %s %s" % [falls.problems, falls.capped])
	var other: Dictionary = Fixtures.def_of("piece_t").duplicate(true)
	other["lattice_pitch_m"] = 32
	other["cells"] = T4DPack.parse(_pack["files"]["defs/piece_t/habitat.json"])["cells"]
	var mixed := T4DFit.fit({"piece_i": _defs["piece_i"], "piece_t": T4DPolyDef.from_dict(other)}, [i0, {"world": "t1", "definition": "piece_t", "rot": "pxpy", "at": [4, 0, 0]}])
	_want("\n".join(mixed["problems"]).contains("different lattice"), "worlds of two cube sizes were fitted together: %s" % [mixed["problems"]])
	for change: Array in [["class", "class", "crawl"], ["aperture", "size", [3, 3]], ["flow", "flow", "in"]]:
		var odd: Dictionary = Fixtures.def_of("piece_t").duplicate(true)
		odd["cells"] = T4DPack.parse(_pack["files"]["defs/piece_t/habitat.json"])["cells"]
		for s: Dictionary in odd["sockets"]:
			if s["id"] == "w":
				s[change[0]] = change[2]
		var idef: Dictionary = Fixtures.def_of("piece_i").duplicate(true)
		idef["cells"] = T4DPack.parse(_pack["files"]["defs/piece_i/habitat.json"])["cells"]
		if change[0] == "flow":
			for s: Dictionary in idef["sockets"]:
				if s["id"] == "e":
					s["flow"] = "in"
			for e: Dictionary in idef["rail"]["edges"]:
				e["one_way"] = false
		var f := T4DFit.fit({"piece_i": T4DPolyDef.from_dict(idef), "piece_t": T4DPolyDef.from_dict(odd)}, [i0, {"world": "t1", "definition": "piece_t", "rot": "pxpy", "at": [4, 0, 0]}])
		var caps := (f["capped"] as Array).filter(func(c: Dictionary) -> bool: return c["why"] == change[1])
		_want((f["problems"] as PackedStringArray).is_empty() and (f["joins"] as Array).is_empty() and caps.size() == 2, "ports that differ in %s were joined: %s %s" % [change[0], f["problems"], f["capped"]])
	var tower: Dictionary = T4DPack.parse(_pack["files"]["maps/tower.json"])
	var t2: Dictionary = tower.duplicate(true)
	t2["links"] = [{"from": ["k1", "w"], "to": ["s1", "e"], "both": true}]
	t2.erase("edges")
	_want("\n".join(T4DPolyMap.from_dict(t2, _defs).problems).contains("nothing against it"), "a join by hand on a port that is already joined was allowed")
	t2["links"] = [{"from": ["k1", "up"], "to": ["s1", "e"]}]
	_want(not T4DPolyMap.from_dict(t2, _defs).problems.is_empty(), "a join by hand out of a start-only port was allowed")
	var t3: Dictionary = tower.duplicate(true)
	t3["edges"].pop_back()
	_want("\n".join(T4DPolyMap.from_dict(t3, _defs).problems).contains("not what its placements"), "a map whose listed edges are wrong was accepted")
	var t4: Dictionary = tower.duplicate(true)
	t4["entry_points"] = []
	_want("\n".join(T4DPolyMap.from_dict(t4, _defs).problems).contains("no entry point"), "a map with no way in was accepted")
	_part("fitting", "%s; the tower turned %d ways is the same map; %d falls between worlds turned against each other needed a roll; %d bad maps and joins turned down" % ["; ".join(notes), same, rolled, _checked - before])


func _ride(map: T4DPolyMap, from: String, to: String, stride := 0.5) -> Dictionary:
	var route := map.route(T4DPolyAddress.parse(from), T4DPolyAddress.parse(to))
	var out := {"route": route, "jump": 0.0, "bend": 0.0, "crossings": 0, "steps": 0}
	if route.is_empty():
		return out
	var rider := T4DRailRider.new(map, route)
	var was := rider.pose()
	while not rider.done() and out["steps"] < 20000:
		var events := rider.advance(stride)
		var now := rider.pose()
		var carried: Vector3 = was["pos"]
		var heading: Vector3 = was["dir"]
		for ev: Dictionary in events:
			carried = (ev["map"] as Transform3D) * carried
			heading = (ev["map"] as Transform3D).basis * heading
			out["crossings"] += 1
		out["jump"] = maxf(out["jump"], carried.distance_to(now["pos"]))
		if not events.is_empty():                        # through a join: the heading carries straight on (seams are checked in _rails)
			out["bend"] = maxf(out["bend"], heading.angle_to(now["dir"]))
		was = now
		out["steps"] += 1
	out["travelled"] = rider.travelled
	out["world"] = rider.world
	return out


func _routes() -> void:
	if _maps.size() != 3:
		_part("routes", "not run")
		return
	var chain: T4DPolyMap = _maps["chain"]
	var r := chain.route(T4DPolyAddress.parse("i1:0,0,0:nx:0,-1"), T4DPolyAddress.parse("s1:2,0,0:px:0,-1"))
	_want(not r.is_empty() and r["worlds"] == ["i1", "t1", "l1", "s1"], "chain: the way from i1's west door to s1's east door goes through %s" % [r.get("worlds", [])])
	var sum := 0.0
	var crosses := 0
	for s: Dictionary in r.get("steps", []):
		sum += s.get("length", 0.0)
		crosses += int(s.has("cross"))
	_want(crosses == 3 and absf(sum - r.get("length", -1.0)) < 0.001 and sum > 236.0 and sum < 244.0, "chain: that way is %s m with %d crossings" % [sum, crosses])
	_want(chain.find(T4DPolyAddress.parse("i1:0,0,0:nx:0,-1")) == {"world": "i1", "node": "w"} and chain.find(T4DPolyAddress.parse("i1:0,0,0:px:0,-1")).get("node", "") == "s01"
		and chain.find(T4DPolyAddress.parse("i1:1,0,0:nx:0,-1")).get("node", "") == "s01", "an address does not find its port, or a seam by both its names")
	_want(chain.find(T4DPolyAddress.parse("nobody:0,0,0:nx:0,-1")).is_empty() and chain.route(T4DPolyAddress.parse("i1:0,0,0:nx:0,-1"), T4DPolyAddress.parse("i1:0,0,0:py:0,0")).is_empty(), "a route to a place that is not a node")
	var ahead := chain.cubes_ahead(r)
	_want(ahead.size() >= 12 and ahead[0]["world"] == "i1" and ahead[0]["cube"] == Vector3i(1, 0, 0) and ahead[0]["metres"] > 15.0 and ahead[0]["metres"] < 17.5 and ahead[3]["world"] == "t1",
		"chain: the cubes ahead are wrong: %s" % [ahead.slice(0, 4)])
	var rides := []
	for trip: Array in [["chain", "i1:0,0,0:nx:0,-1", "s1:2,0,0:px:0,-1"], ["chain", "k1:1,1,1:py:0,0", "o1:1,0,1:px:0,-1"], ["ring", "s1:0,0,1:nx:0,-1", "t1:1,0,0:nz:0,-1"],
			["ring", "i1:3,0,0:px:0,-1", "i1:0,0,0:in:c0"], ["tower", "s1:2,0,0:px:0,-1", "l1:1,0,2:px:0,-1"], ["tower", "o1:1,0,0:nz:0,-1", "t1:1,0,1:pz:0,-1"], ["tower", "t1:1,0,0:in:c1", "i1:1,0,0:nz:0,-1"]]:
		var ride := _ride(_maps[trip[0]], trip[1], trip[2])
		_want(not ride["route"].is_empty(), "%s: no way from %s to %s" % trip)
		if ride["route"].is_empty():
			continue
		_want(ride["jump"] < 0.51 and ride["bend"] < 0.2 and ride["crossings"] == ride["route"]["worlds"].size() - 1, "%s %s to %s: the rider jumped %.3f m or bent %.2f rad in one half-metre stride" % [trip[0], trip[1], trip[2], ride["jump"], ride["bend"]])
		_want(absf(ride["travelled"] - ride["route"]["length"]) < 0.01 and ride["world"] == ride["route"]["worlds"][-1], "%s %s: the ride is not as long as its route, or ends in the wrong world" % [trip[0], trip[1]])
		rides.append("%s %d m through %d" % [trip[0], roundi(ride["route"]["length"]), ride["route"]["worlds"].size()])
	var tower: T4DPolyMap = _maps["tower"]
	_want(tower.route(T4DPolyAddress.parse("k1:0,0,0:in:c0"), T4DPolyAddress.parse("o1:0,0,0:in:c0")).is_empty(), "tower: there is a way back up the shaft")
	var down := tower.route(T4DPolyAddress.parse("o1:0,0,0:in:c0"), T4DPolyAddress.parse("k1:1,1,1:in:c3"))
	_want(not down.is_empty() and down["worlds"] == ["o1", "k1"] and down["length"] < 20.0, "tower: the fall from o1 into k1 is not the short way down")
	var fall := T4DRailRider.new(tower, down)
	var before_fall := fall.pose()
	var events := fall.advance(down["length"] * 0.5 + 0.001)
	_want(events.size() == 1 and events[0].has("crossed") and ((events[0]["map"] as Transform3D).basis * Vector3.DOWN).is_equal_approx(Vector3.DOWN) and (before_fall["dir"] as Vector3).y < -0.5 and (fall.pose()["dir"] as Vector3).y < -0.9,
		"tower: falling out of o1's floor is not falling into k1's ceiling")
	var by_hand := tower.route(T4DPolyAddress.parse("i1:3,0,0:in:c3"), T4DPolyAddress.parse("t1:0,0,0:in:c0"))
	_want(not by_hand.is_empty() and by_hand["worlds"] == ["i1", "t1"] and by_hand["length"] < 20.0, "tower: the join written by hand is not the short way from i1 to t1 (%s)" % [by_hand.get("length", -1.0)])
	var ring: T4DPolyMap = _maps["ring"]
	var loop := ring.graph.route("i1", "t1")
	_want(loop.size() == 2 and ring.graph.neighbours("o1").size() == 3, "ring: the loop is not a loop (i1 to t1 in %d joins, o1 has %d neighbours)" % [loop.size(), ring.graph.neighbours("o1").size()])
	var held := T4DRailRider.new(chain, r)
	var stops := 0
	for n in range(400):
		for ev: Dictionary in held.advance(1.0, func(_w: String, _c: Vector3i, e: Dictionary) -> String: return "" if e.is_empty() else "shut for the test"):
			stops += int(ev.has("held"))
	_want(held.world == "i1" and held.crossings == 0 and stops > 300 and held.waiting == "shut for the test" and (held.pose()["pos"] as Vector3).distance_to(chain.def_of("i1").nodes["e"]["pos"]) < 0.001,
		"a rider at a shut gate did not wait on the port, in its own world")
	_part("routes", "%d rides, none jumping, none turned by a join (%s); a fall, a join by hand, a loop, and a shut gate held" % [rides.size(), ", ".join(rides)])


func _packs() -> void:
	var files: Dictionary = _pack["files"]
	_want(_pack["problems"].is_empty() and files.size() == 1 + 6 + 3 + 48, "the pack is %d files with %s" % [files.size(), _pack["problems"]])
	if files.is_empty():
		_part("pack", "not run")
		return
	var again: Dictionary = Fixtures.pack()["files"]
	var same := true
	var bytes := 0
	var biggest := 0
	for p: String in files:
		same = same and again.has(p) and again[p] == files[p]
		bytes += (files[p] as PackedByteArray).size()
		biggest = maxi(biggest, (files[p] as PackedByteArray).size())
		_want(T4DPack.path_problem(p) == "", "the writer made a path a reader would refuse: %s" % p)
	_want(same, "the pack is not the same bytes when made twice")
	var cat := T4DPack.read_catalog(files["catalog.json"])
	_want((cat["problems"] as PackedStringArray).is_empty() and cat["catalog"]["world_id"] == "polydemo" and cat["catalog"]["definitions"].size() == 6 and cat["catalog"]["maps"].size() == 3, "the catalog: %s" % [cat["problems"]])
	var verified := 0
	for list: String in ["definitions", "maps"]:
		for e: Dictionary in cat["catalog"][list]:
			verified += 1
			_want(T4DPack.verify(files[e["path"]], e) == "", "%s does not match its entry in the catalog" % e["path"])
	var items := 0
	var previews := 0
	for id: String in _defs:
		var def: T4DPolyDef = _defs[id]
		_want(def.problems.is_empty() and def.files.size() == 4, "%s read back from the pack has problems: %s" % [id, def.problems])
		for k: String in def.files:
			for level: String in ["full", "preview"]:
				var e: Dictionary = def.files[k][level]
				verified += 1
				_want(T4DPack.verify(files[e["path"]], e) == "", "%s does not match its entry" % e["path"])
				var cell := T4DPack.read_cell(files[e["path"]], def.pitch)
				_want((cell["problems"] as PackedStringArray).is_empty(), "%s: %s" % [e["path"], cell["problems"]])
				if level == "full":
					items += cell["items"].size()
				else:
					previews += cell["items"].size()
	var before := _checked
	var e0: Dictionary = (_defs["piece_i"] as T4DPolyDef).files["0,0,0"]["full"]
	var good: PackedByteArray = files[e0["path"]]
	var flipped := good.duplicate()
	flipped[flipped.size() / 2] = flipped[flipped.size() / 2] ^ 1
	_want(T4DPack.verify(flipped, e0) == "wrong hash", "one changed bit was not noticed")
	_want(T4DPack.verify(good.slice(0, good.size() - 1), e0).begins_with("wrong size") and T4DPack.verify(PackedByteArray(), e0).begins_with("wrong size"), "a short file was not noticed")
	_want(T4DPack.sha256("abc".to_utf8_buffer()) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad", "SHA-256 of abc is wrong")
	for path: Variant in ["../x.json", "/etc/x.json", "http://example.org/x.json", "a//b.json", "cells/x.gd", "cells/x.pck", "Cells/X.json", "", 7, "a/../../b.json", "res://x.json", "user://x.json"]:
		_want(T4DPack.path_problem(path) != "", "the path %s was accepted" % str(path))
	for entry: Variant in [null, {"path": "a.json"}, {"path": "a.json", "sha256": "xyz", "bytes": 3}, {"path": "a.json", "sha256": "A".repeat(64), "bytes": 3}, {"path": "a.json", "sha256": "a".repeat(64), "bytes": 0},
			{"path": "a.json", "sha256": "a".repeat(64), "bytes": 99999999}, {"path": "a.json", "sha256": "a".repeat(64), "bytes": 1.5}]:
		_want(T4DPack.entry_problem(entry) != "", "the entry %s was accepted" % str(entry))
	for cell: Array in [[{"type": "script", "at": [1, 1, 1], "size": [1, 1, 1]}, "not registered"], [{"type": "box", "at": [1, 1, 1], "size": [4, 1, 1]}, "outside its cube"],
			[{"type": "box", "at": [1, 1, 1], "size": [0, 1, 1]}, "outside its cube"], [{"type": "box", "at": [1, 1, 1], "size": [1, 1, 1], "color": "not a colour"}, "colour"], [{"type": "box", "at": "here", "size": [1, 1, 1]}, "place"]]:
		var read := T4DPack.read_cell(T4DPack.bytes_of({"schema_version": 1, "items": [cell[0]]}), 16.0)
		_want("\n".join(read["problems"]).contains(cell[1]) and read["items"].is_empty(), "a bad item got through: %s (%s)" % [cell[0], read["problems"]])
	var many := []
	for n in range(T4DPack.MAX_ITEMS + 1):
		many.append({"type": "box", "at": [1, 1, 1], "size": [1, 1, 1]})
	_want(not (T4DPack.read_cell(T4DPack.bytes_of({"schema_version": 1, "items": many}), 16.0)["problems"] as PackedStringArray).is_empty(), "a cube with too many items was accepted")
	_want(not (T4DPack.read_cell("not json".to_utf8_buffer(), 16.0)["problems"] as PackedStringArray).is_empty() and not (T4DPack.read_cell(T4DPack.bytes_of({"schema_version": 2, "items": []}), 16.0)["problems"] as PackedStringArray).is_empty(), "a file that is no cube file was accepted")
	var base: Dictionary = T4DPack.parse(files["catalog.json"])
	for change: Array in [["schema_version", 2], ["world_id", "Bad Name"], ["min_tat4d_version", "9.0.0"], ["min_tat4d_version", "soon"], ["definitions", []], ["maps", "none"]]:
		var c: Dictionary = base.duplicate(true)
		c[change[0]] = change[1]
		_want(not (T4DPack.read_catalog(T4DPack.bytes_of(c))["problems"] as PackedStringArray).is_empty(), "a catalog with %s = %s was accepted" % change)
	var twice: Dictionary = base.duplicate(true)
	twice["definitions"].append(twice["definitions"][0])
	_want("\n".join(T4DPack.read_catalog(T4DPack.bytes_of(twice))["problems"]).contains("listed twice"), "a catalog listing a definition twice was accepted")
	_want(not (T4DPack.read_catalog("[]".to_utf8_buffer())["problems"] as PackedStringArray).is_empty(), "a catalog that is a list was accepted")
	var refused := _checked - before
	var disk := "not compared with a pack on disk (no folder given)"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		var differ := 0
		var seen := 0
		for p: String in files:
			var on_disk := FileAccess.get_file_as_bytes(args[0].path_join(p))
			seen += 1
			differ += int(on_disk != files[p])
		_want(differ == 0, "%d of %d files in %s are not what the fixtures give (run tools/tat4d/write_poly_packs.gd)" % [differ, seen, args[0]])
		disk = "the %d files in %s are the same bytes" % [seen, args[0]]
	_part("pack", "%d files, %d bytes in all (largest %d); %d checked against their hashes; %d items in full and %d in previews; %d bad files, paths and entries refused; %s" % [files.size(), bytes, biggest, verified, items, previews, refused, disk])


## Rides a route with fetching. `fetch` is func(path: String, tick: int) -> [bytes, error]; `delay` ticks pass before an answer.
func _stream_ride(res: T4DResidency, route: Dictionary, fetch: Callable, delay: int, ticks: int, stride := 1.0) -> Dictionary:
	var map := res.map
	var rider := T4DRailRider.new(map, route)
	var gate := func(world: String, cube: Vector3i, _e: Dictionary) -> String: return res.why_shut(world, cube)
	var out := {"most_full": 0, "most_preview": 0, "most_resident": 0, "not_full_under_rider": 0, "held": 0, "ticks": 0, "over_jobs": 0, "rider": rider, "reasons": {}}
	var flying := []                                    # [due tick, job]
	var behind := ""
	var here := ""
	for tick in range(ticks):
		var p := rider.pose()
		var k := T4DResidency.key(p["world"], p["cube"])
		if k != here:
			behind = here
			here = k
		res.update(p["world"], p["cube"], map.cubes_ahead(route, rider.step, rider.s), behind)
		for job: Dictionary in res.jobs(tick * 0.1):
			flying.append([tick + delay, job])
		out["over_jobs"] += int(flying.size() > res.budget["jobs"])
		for f: Array in flying.duplicate():
			if f[0] <= tick:
				flying.erase(f)
				var got: Array = fetch.call(f[1]["path"], tick)
				res.fetched(f[1], got[0], got[1], tick * 0.1)
		var full := 0
		var preview := 0
		for key: String in res.resident:
			full += int(res.resident[key]["level"] == T4DResidency.FULL)
			preview += int(res.resident[key]["level"] == T4DResidency.PREVIEW)
		out["most_full"] = maxi(out["most_full"], full)
		out["most_preview"] = maxi(out["most_preview"], preview)
		out["most_resident"] = maxi(out["most_resident"], res.resident.size())
		if res.level_of(here) == T4DResidency.FULL:
			for ev: Dictionary in rider.advance(stride, gate):
				if ev.has("held"):
					out["held"] += 1
					out["reasons"][ev["why"].get_slice(":", 0)] = true
			var now := rider.pose()
			out["not_full_under_rider"] += int(res.level_of(T4DResidency.key(now["world"], now["cube"])) != T4DResidency.FULL)
		out["ticks"] = tick + 1
		if rider.done():
			break
	return out


func _residency() -> void:
	if _maps.size() != 3:
		_part("streaming", "not run")
		return
	var files: Dictionary = _pack["files"]
	var chain: T4DPolyMap = _maps["chain"]
	var route := chain.route(T4DPolyAddress.parse("i1:0,0,0:nx:0,-1"), T4DPolyAddress.parse("s1:2,0,0:px:0,-1"))
	var back := chain.route(T4DPolyAddress.parse("s1:2,0,0:px:0,-1"), T4DPolyAddress.parse("i1:0,0,0:nx:0,-1"))
	var plain := func(path: String, _tick: int) -> Array: return [files[path], ""]
	var res := T4DResidency.new(chain)
	var want := res.want("i1", Vector3i(3, 0, 0), [{"world": "t1", "cube": Vector3i(0, 0, 0), "metres": 8.0}, {"world": "t1", "cube": Vector3i(1, 0, 0), "metres": 24.0}, {"world": "t1", "cube": Vector3i(1, 0, 1), "metres": 40.0}])
	_want(want == {"i1|3,0,0": T4DResidency.FULL, "t1|0,0,0": T4DResidency.FULL, "t1|1,0,0": T4DResidency.PREVIEW, "t1|1,0,1": T4DResidency.PREVIEW}, "what is wanted at the end of i1 is %s" % [want])
	var at_hub := res.want("t1", Vector3i(1, 0, 0), [])
	_want(at_hub == {"t1|1,0,0": T4DResidency.FULL}, "in a cube with no ports that lead on, with no route: %s" % [at_hub])
	var at_door := res.want("i1", Vector3i(1, 0, 0), [])
	_want(at_door == {"i1|1,0,0": T4DResidency.FULL, "k1|1,0,1": T4DResidency.PREVIEW}, "beside a port, the first cube beyond it is not wanted as a preview: %s" % [at_door])
	var first := res.update("i1", Vector3i(0, 0, 0), chain.cubes_ahead(route))
	_want(first["load"] == ["i1|0,0,0", "i1|1,0,0", "i1|2,0,0"] and res.wanted["i1|2,0,0"] == T4DResidency.PREVIEW and res.state_of("i1|0,0,0") == "loading" and res.why_shut("i1", Vector3i(0, 0, 0)) == "loading" and res.why_shut("s1", Vector3i(2, 0, 0)) == "not asked for yet",
		"the first cubes asked for are %s" % [first["load"]])
	var ride := _stream_ride(res, route, plain, 3, 4000)
	var rider: T4DRailRider = ride["rider"]
	_want(rider.done() and rider.world == "s1" and rider.crossings == 3, "the streamed ride did not arrive (in %s after %d ticks, %d crossings)" % [rider.world, ride["ticks"], rider.crossings])
	_want(ride["most_full"] <= res.budget["full"] and ride["most_resident"] <= res.budget["full"] + res.budget["preview"], "more was kept than the budget: %d full, %d in all" % [ride["most_full"], ride["most_resident"]])
	_want(ride["not_full_under_rider"] == 0, "the rider was %d times in a cube that was not there in full" % ride["not_full_under_rider"])
	_want(ride["over_jobs"] == 0, "more fetches at once than the budget")
	_want(ride["held"] == 0, "with quick fetching the rider was held at a gate %d ticks: fetching ahead did not work" % ride["held"])
	var out_fetches: int = res.stats["fetches"]
	var out_bytes: int = res.stats["fetched_bytes"]
	_want(out_fetches >= 13 and out_fetches <= 30 and res.stats["failed"] == 0, "the ride out made %d fetches" % out_fetches)
	var ride_back := _stream_ride(res, back, plain, 3, 4000)
	_want((ride_back["rider"] as T4DRailRider).done() and res.stats["fetches"] <= out_fetches + 4 and res.stats["cache_hits"] >= 13, "the ride back fetched again what was in the cache (%d fetches then, %d now, %d cache hits)" % [out_fetches, res.stats["fetches"], res.stats["cache_hits"]])
	var slow_res := T4DResidency.new(chain)
	var slow := _stream_ride(slow_res, route, plain, 60, 6000)
	_want((slow["rider"] as T4DRailRider).done() and slow["held"] > 0 and slow["not_full_under_rider"] == 0 and slow["reasons"].has("loading"), "with slow fetching: arrived %s, held %d ticks, %s" % [(slow["rider"] as T4DRailRider).done(), slow["held"], slow["reasons"].keys()])
	var note := "out and back along chain (240 m each way): %d fetches (%d bytes) out, %d more back (%d from the cache); never more than %d full cubes and %d cubes in all; with quick fetching never held at a gate, with slow fetching held %d ticks and never in a cube that was not full" % [
		out_fetches, out_bytes, res.stats["fetches"] - out_fetches, res.stats["cache_hits"], maxi(ride["most_full"], ride_back["most_full"]), maxi(ride["most_resident"], ride_back["most_resident"]), slow["held"]]
	# a small cache: files are let go, the ride still works, and what is wanted is never let go
	var small := T4DResidency.new(chain)
	small.budget["cache_bytes"] = 6000
	var tight := _stream_ride(small, route, plain, 1, 4000)
	_want((tight["rider"] as T4DRailRider).done() and small.stats["evicted"] > 0 and small.stats["peak_cache_bytes"] < 6000 + 4 * 2500, "a small cache: arrived %s, %d let go, peak %d bytes" % [(tight["rider"] as T4DRailRider).done(), small.stats["evicted"], small.stats["peak_cache_bytes"]])
	# the network fails for a while: tries again later, not every tick, and arrives
	var flaky := T4DResidency.new(chain)
	var bad_path: String = (_defs["piece_t"] as T4DPolyDef).files["0,0,0"]["full"]["path"]
	var tries := []
	var sometimes := func(path: String, tick: int) -> Array:
		if path == bad_path:
			tries.append(tick)
			if tries.size() <= 3:
				return [PackedByteArray(), "no answer"]
		return [files[path], ""]
	var rough := _stream_ride(flaky, route, sometimes, 1, 6000)
	var gaps := []
	for n in range(1, tries.size()):
		gaps.append(tries[n] - tries[n - 1])
	_want((rough["rider"] as T4DRailRider).done() and tries.size() == 4 and gaps[0] >= 5 and gaps[1] >= 10 and gaps[2] >= 20 and rough["not_full_under_rider"] == 0 and rough["reasons"].has("waiting to try again (no answer)"),
		"a fetch that failed three times: tries at ticks %s, arrived %s, reasons %s" % [tries, (rough["rider"] as T4DRailRider).done(), rough["reasons"].keys()])
	# the wrong bytes: never used, never asked for again, the gate stays shut, and the rider is safe where it was
	var poisoned := T4DResidency.new(chain)
	var asked := [0]
	var wrong := func(path: String, _tick: int) -> Array:
		if path == bad_path:
			asked[0] += 1
			var b: PackedByteArray = (files[path] as PackedByteArray).duplicate()
			b[10] = b[10] ^ 1
			return [b, ""]
		return [files[path], ""]
	var stuck := _stream_ride(poisoned, route, wrong, 1, 1500)
	var stuck_rider: T4DRailRider = stuck["rider"]
	_want(not stuck_rider.done() and stuck_rider.world == "i1" and stuck_rider.crossings == 0 and asked[0] == 1 and stuck_rider.waiting == "failed: wrong hash" and stuck["not_full_under_rider"] == 0
		and poisoned.level_of("i1|3,0,0") == T4DResidency.FULL and poisoned.level_of("t1|0,0,0") == T4DResidency.PREVIEW and poisoned.state_of("t1|0,0,0") == "failed: wrong hash",
		"a cube with the wrong bytes: rider in %s, waiting '%s', asked %d times" % [stuck_rider.world, stuck_rider.waiting, asked[0]])
	# no answer, ever: gives up after TRIES and says so
	var dead := T4DResidency.new(chain)
	var never := func(path: String, _tick: int) -> Array: return [PackedByteArray(), "offline"] if path == bad_path else [files[path], ""]
	var lost := _stream_ride(dead, route, never, 1, 3000)
	_want(not (lost["rider"] as T4DRailRider).done() and (lost["rider"] as T4DRailRider).waiting.contains("gave up after %d tries" % T4DResidency.TRIES) and dead.stats["failed"] == T4DResidency.TRIES, "a cube that never arrives: waiting '%s', %d failures" % [(lost["rider"] as T4DRailRider).waiting, dead.stats["failed"]])
	_want(dead.state_of("t1|0,0,0").contains("gave up") and dead.retry() == 1 and dead.retry() == 0 and poisoned.retry() == 0, "retry() did not ask again for what was given up on, or asked for wrong bytes again")
	var mended := _stream_ride(dead, route, plain, 1, 4000)
	_want((mended["rider"] as T4DRailRider).done(), "after the link came back and retry(), the ride did not arrive")
	# an answer that comes after the traveller has gone elsewhere wakes nothing up
	var late := T4DResidency.new(chain)
	late.update("i1", Vector3i(0, 0, 0), [])
	var jobs := late.jobs(0.0)
	late.update("s1", Vector3i(2, 0, 0), [])
	var answer := late.fetched(jobs[0], files[jobs[0]["path"]], "", 0.1)
	_want(jobs.size() == 1 and answer["ready"].is_empty() and not late.resident.has("i1|0,0,0") and late.stats["stale"] == 1, "a late answer woke a cube nobody wants: %s" % [answer])
	late.update("i1", Vector3i(0, 0, 0), [])
	_want(late.level_of("i1|0,0,0") == T4DResidency.FULL and late.stats["cache_hits"] == 1, "...and its bytes were not kept for next time")
	var old := late.fetched({"sha256": jobs[0]["sha256"], "path": jobs[0]["path"], "gen": 0}, files[jobs[0]["path"]], "", 0.2)
	_want(old["why"] == "stale", "an answer to a job that is not running was taken")
	# two worlds of one definition share their files: one fetch feeds both
	var twins := _map_with([{"world": "i1", "definition": "piece_i", "rot": "pxpy", "at": [0, 0, 0]}, {"world": "i2", "definition": "piece_i", "rot": "pxpy", "at": [4, 0, 0]}])
	var shared := T4DResidency.new(twins)
	shared.budget["full"] = 4
	shared.update("i1", Vector3i(0, 0, 0), [{"world": "i2", "cube": Vector3i(0, 0, 0), "metres": 1.0}])
	var one := shared.jobs(0.0)
	var both := shared.fetched(one[0], files[one[0]["path"]], "", 0.0) if one.size() == 1 else {"ready": []}
	_want(twins.problems.is_empty() and one.size() == 1 and both["ready"].size() == 2 and shared.stats["fetches"] == 1, "two worlds of one definition: %d fetches for %d cubes" % [one.size(), both["ready"].size()])
	_part("streaming", note + "; a small cache let %d files go; a failing fetch was tried again after %s ticks; wrong bytes kept the gate shut; a dead link gave up after %d tries; a late answer woke nothing; one fetch fed two worlds" % [
		small.stats["evicted"], gaps, T4DResidency.TRIES])
