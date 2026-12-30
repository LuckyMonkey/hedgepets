extends SceneTree

## Walking and riding in worlds made of giant cubes (addons/tat4d/runtime/t4d_walk_world.gd and the walkabout example),
## with nothing drawn. Each part prints PASS or FAIL and what it measured:
##   placement  what a map somebody walks in must keep to, and what each refusal says
##   seams      every pair of doors of every two pieces, joined with the first piece turned each of the four ways, and
##              ridden through: the largest jump in place and heading at a border and between any two steps
##   walk       on foot with a body through every doorway of both maps, there and back: which cubes are there, the floor,
##              walls that hold, gates, what a cube costs
##   stations   boarding and getting off only at one, a ride between every two, a cart held at a gate, a one-way door
##   doors      which web address opens it (only where the game is there)
##   game       the game's own view of it: a hedgepet walks through three cubes dressed with the game's art, and what those cost
##   godot --headless --audio-driver Dummy --path . --script tools/checks/tat4d_walk_check.gd --fixed-fps 60
## Give it `-- placement seams` to run only those parts.

const VIEW := "res://addons/tat4d/examples/walkabout/walk_view.tscn"
const SIDE_DOOR := "res://scripts/garden/side_door.gd"
const Fixtures := preload("res://addons/tat4d/examples/walkabout/walk_fixtures.gd")
const FPS := 60.0

var _failed := 0
var _checked := 0
var _part_failed := 0
var _part_checked := 0
var _defs := {}
var _packs := ""


func _init() -> void:
	call_deferred("_run")


func _want(ok: bool, what: String) -> void:
	_checked += 1
	_part_checked += 1
	if not ok:
		_failed += 1
		_part_failed += 1
		if _part_failed <= 12:
			print("  FAIL: ", what)


func _part(name: String, note: String) -> void:
	print("%s %s: %d checks%s. %s" % ["PASS" if _part_failed == 0 else "FAIL", name, _part_checked, "" if _part_failed == 0 else ", %d failed" % _part_failed, note])
	_part_failed = 0
	_part_checked = 0


func _run() -> void:
	var pack: Dictionary = Fixtures.pack()
	_want((pack["problems"] as PackedStringArray).is_empty(), "the fixture pack has problems: %s" % [pack["problems"]])
	_packs = OS.get_user_data_dir().path_join("tat4d_walk_check")
	for path: String in pack["files"]:
		DirAccess.make_dir_recursive_absolute(_packs.path_join(path).get_base_dir())
		FileAccess.open(_packs.path_join(path), FileAccess.WRITE).store_buffer(pack["files"][path])
		if path.ends_with("habitat.json"):
			var def := T4DPolyDef.from_dict(T4DPack.parse(pack["files"][path]))
			_defs[def.id] = def
	if DirAccess.dir_exists_absolute("res://deploy/web/tat4d_packs/walkabout"):
		for path: String in pack["files"]:
			_want(FileAccess.get_file_as_bytes("res://deploy/web/tat4d_packs/walkabout/" + path) == pack["files"][path], "the pack on disk is not what the fixtures give: %s" % path)
	var only := OS.get_cmdline_user_args()
	for part: Array in [["placement", _placement], ["seams", _seams], ["walk", _walk], ["stations", _stations], ["one_way", _one_way], ["doors", _doors], ["game", _game]]:
		if only.is_empty() or only.has(part[0]):
			await (part[1] as Callable).call()
	print("PASS tat4d_walk_check (%d checks)" % _checked if _failed == 0 else "FAIL tat4d_walk_check: %d of %d checks failed" % [_failed, _checked])
	quit(1 if _failed > 0 else 0)


func _at(world: String, def: String, rot: String, at: Array) -> Dictionary:
	return {"world": world, "definition": def, "rot": rot, "at": at}


func _map(placements: Array, defs := {}, more := {}) -> T4DPolyMap:
	var first: Dictionary = placements[0]
	var d := {"schema_version": 1, "map_id": "m", "graph_revision": "r", "rules": "walk", "placements": placements,
		"entry_points": [{"world": first["world"], "port": ((_defs if defs.is_empty() else defs)[first["definition"]] as T4DPolyDef).ports.keys()[0]}]}
	d.merge(more, true)
	return T4DPolyMap.from_dict(d, _defs if defs.is_empty() else defs, "test")


## A piece as the fixtures have it but for `change`, which is given its table.
func _odd(id: String, change: Callable) -> T4DPolyDef:
	var d: Dictionary = Fixtures.def_of(id).duplicate(true)
	d["cells"] = T4DPack.parse(FileAccess.get_file_as_bytes(_packs.path_join("defs/%s/habitat.json" % id)))["cells"]
	change.call(d)
	return T4DPolyDef.from_dict(d)


func _socket(d: Dictionary, id: String) -> Dictionary:
	for s: Dictionary in d["sockets"]:
		if s["id"] == id:
			return s
	return {}


# ------------------------------------------------------------------ 4: what is refused
func _placement() -> void:
	var said := []
	var refused := func(what: String, m: T4DPolyMap, words: Array) -> void:
		var all := "\n".join(m.problems)
		_want(m.problems.size() == 1 and words.all(func(w: String) -> bool: return all.contains(w)), "%s: wanted one refusal with %s, got: %s" % [what, words, all])
		said.append(all)
	for id: String in ["first", "turned"]:
		var m := T4DPolyMap.from_dict(T4DPack.parse(FileAccess.get_file_as_bytes(_packs.path_join("maps/%s.json" % id))), _defs)
		_want(m.problems.is_empty() and m.edges.size() == 4 and m.where.size() == 3, "map %s should be good: %s" % [id, m.problems])
	var long := _at("long1", "long", "pxpy", [0, 0, 0])
	_want(_map([long]).problems.is_empty(), "one piece alone should be good")
	refused.call("a door against a wall", _map([long, _at("corner1", "corner", "pxpy", [4, 0, -1])]), ["long1's door e (long1:3,0,0:px:0,-2)", "corner1:0,0,1", "a wall there and no door"])
	refused.call("overlap", _map([long, _at("tee1", "tee", "pxpy", [3, 0, 0])]), ["long1 and tee1 both fill cube 3,0,0"])
	refused.call("nothing between them", _map([long, _at("tee1", "tee", "pxpy", [6, 0, 0])]), ["tee1 cannot be reached", "long1's door e"])
	refused.call("tipped over", _map([long, _at("tee1", "tee", "pypz", [4, 0, 0])]), ["tee1 is tipped over", "vertical axis"])
	var tee := _at("tee1", "tee", "pxpy", [4, 0, 0])
	for change: Array in [["class", "crawl", ["different kinds of travel (walk and crawl)"]], ["aperture", [4, 6.4], ["different sizes (6.0 by 6.4 m and 4.0 by 6.4 m)"]], ["flow", "out", ["neither lets anybody through"]]]:
		var odd := _odd("tee", func(d: Dictionary) -> void: _socket(d, "w")[change[0]] = change[1])
		var one := _odd("long", func(d: Dictionary) -> void: _socket(d, "e")["flow"] = "out" if change[0] == "flow" else "both")
		_want(odd.problems.is_empty() and one.problems.is_empty(), "the odd pieces themselves: %s %s" % [odd.problems, one.problems])
		refused.call("doors that differ in " + change[0], _map([long, tee], {"long": one, "tee": odd}), ["long1's door e", "tee1's door w (tee1:0,0,0:nx:0,-2)"] + change[2])
	var high := _odd("long", func(d: Dictionary) -> void:
		_socket(d, "e")["lane"] = [0, -1])
	refused.call("a door off the floor", _map([long], {"long": high}), ["long1's door e", "starts 6.40 m above the floor"])
	var stacked := _odd("long", func(d: Dictionary) -> void:
		d["occupied_cells"].append([3, 1, 0])
		d["cells"].append({"cell": [3, 1, 0], "full": d["cells"][0]["full"], "preview": d["cells"][0]["preview"]}))
	_want(stacked.problems.is_empty(), "the stacked piece itself: %s" % [stacked.problems])
	refused.call("a cube nobody can walk to", _map([long], {"long": stacked}), ["long1:3,1,0 cannot be reached on foot"])
	refused.call("a join by hand", _map([long, _at("tee1", "tee", "pxpy", [9, 0, 0])], {}, {"links": [{"from": ["long1", "e"], "to": ["tee1", "w"], "both": true}]}), ["joined by hand", "nobody could walk"])
	refused.call("rules nobody knows", _map([long], {}, {"rules": "swim"}), ["rules this reader does not know: swim"])
	# the same map without the rules is only fitted, as before
	_want(_map([long, _at("corner1", "corner", "pxpy", [4, 0, -1])], {}, {"rules": ""}).problems.is_empty(), "a map without the rules was refused")
	_part("placement", "%d refusals, each one sentence. For example:\n    %s" % [said.size(), "\n    ".join(said)])


# ------------------------------------------------------------------ 2: rails across borders
func _seams() -> void:
	var rides := 0
	var borders := 0
	var gap := 0.0                                       # between the end of one rail and the start of the next, on the map
	var kink := 0.0
	var step_over := 0.0                                 # a step longer than it should be
	var bend := 0.0                                      # the most the heading turns in one step of 5 cm
	var turns := {}
	var stride := 0.05
	var ids: Array = _defs.keys()
	ids.sort()
	for a: String in ids:
		for pa: String in _defs[a].ports:
			for b: String in ids:
				for pb: String in _defs[b].ports:
					for q in range(4):
						var where := {"def": _defs[a], "rot": T4DRot.YAW[q], "at": Vector3i(2, 0, -3)}
						var to := T4DFit.snap(where, pa, _defs[b], pb)
						var m := _map([_at("a", a, T4DRot.YAW[q], [2, 0, -3]), _at("b", b, to["rot"], [to["at"].x, to["at"].y, to["at"].z])], {}, {"entry_points": [{"world": "a", "port": pa}]})
						var why := "\n".join(m.problems)
						if why.contains("both fill") or why.contains("wall there") or m.edges.size() > 2:
							continue                     # these two shapes get in each other's way by these doors
						_want(m.problems.is_empty() and m.edge("a", pa).get("to_port", "") == pb, "%s/%s turned %d to %s/%s: %s" % [a, pa, q, b, pb, why])
						if not m.problems.is_empty():
							continue
						turns["%d>%d" % [q, T4DRot.YAW.find(to["rot"])]] = true
						for from: String in _defs[a].ports:
							for goal: String in _defs[b].ports:
								if from == pa or goal == pb:
									continue
								var way := m.ride(m.address("a", from), m.address("b", goal))
								_want(not way.is_empty() and way["worlds"] == ["a", "b"], "no way to ride from %s/%s to %s/%s" % [a, from, b, goal])
								if way.is_empty():
									continue
								rides += 1
								var last := []
								var cube := ""
								for st: Dictionary in way["steps"]:
									if st.has("cross"):
										continue
									var ends := [_on_map(m, st, 0.0), _on_map(m, st, 1.0)]
									var k := T4DDoors.key(st["world"], m.def_of(st["world"]).cube_of_rail(st["rail"]))
									if not last.is_empty():
										gap = maxf(gap, last[0].distance_to(ends[0][0]))
										kink = maxf(kink, last[1].angle_to(ends[0][1]))
										borders += int(k != cube)
									cube = k
									last = ends[1]
								var rider := T4DRailRider.new(m, way)
								var was := rider.pose()
								while not rider.done():
									rider.advance(stride)
									var now := rider.pose()
									var p0: Vector3 = T4DFit.placement(m.where[was["world"]]) * was["pos"]
									var p1: Vector3 = T4DFit.placement(m.where[now["world"]]) * now["pos"]
									var d0: Vector3 = T4DFit.placement(m.where[was["world"]]).basis * was["dir"]
									var d1: Vector3 = T4DFit.placement(m.where[now["world"]]).basis * now["dir"]
									step_over = maxf(step_over, p0.distance_to(p1) - stride)
									bend = maxf(bend, d0.angle_to(d1))
									was = now
	_want(rides > 100 and turns.size() == 16, "only %d rides and %d of the 16 pairs of turns were tried" % [rides, turns.size()])
	_want(gap < 0.001 and kink < 0.001, "at a border a rail jumps %.5f m or kinks %.5f rad" % [gap, kink])
	_want(step_over < stride * 0.05 and bend < 0.02, "between steps of %.2f m the rider is %.5f m further than it should be, or turns %.4f rad" % [stride, step_over, bend])
	_part("seams", "%d rides over %d cube borders, %d pairs of turns; largest jump at a border %.6f m and %.6f degrees; in steps of 5 cm never more than %.6f m too far, never more than %.3f degrees of turn" % [
		rides, borders, turns.size(), gap, rad_to_deg(kink), maxf(step_over, 0.0), rad_to_deg(bend)])


func _on_map(m: T4DPolyMap, st: Dictionary, part: float) -> Array:
	var at := m.def_of(st["world"]).on_rail(st["rail"], (part if st["forward"] else 1.0 - part) * st["length"])
	var place := T4DFit.placement(m.where[st["world"]])
	return [place * (at["pos"] as Vector3), place.basis * ((at["dir"] as Vector3) * (1.0 if st["forward"] else -1.0))]


# ------------------------------------------------------------------ 1: on foot
func _open(options: Dictionary) -> Node3D:
	var view: Node3D = (load(options.get("scene", VIEW)) as PackedScene).instantiate()
	view.options = {"packs": _packs}.merged(options, true)
	view.steered = true
	root.add_child(view)
	if not view.is_open and view.problem == "":
		await view.opened
	return view


## Walk straight to a place. Returns the seconds it took, or -1.0 if they did not get there.
func _go(view: Node3D, to: Vector3, most := 20.0, each := Callable()) -> float:
	var w: T4DWalker = view.walker
	for n in range(int(most * FPS)):
		var d := to - w.global_position
		d.y = 0.0
		if d.length() < 0.15:
			w.wish = Vector3.ZERO
			return n / FPS
		w.wish = d.normalized() * minf(d.length() * 2.0, 1.0)
		await physics_frame
		if each.is_valid():
			each.call()
	w.wish = Vector3.ZERO
	return -1.0


func _middle(world: T4DWalkWorld, k: String) -> Vector3:
	var w := k.get_slice("|", 0)
	var p := world.place_of(w) * ((Vector3(T4DPlacement.cube_of(k)) + Vector3.ONE * 0.5) * world.pitch())
	return Vector3(p.x, 0, p.z)


## Every cube of a map, depth first and back again, as a list of doorways to go through: [[from, door, to], ...].
func _tour(world: T4DWalkWorld, k: String, seen: Dictionary, out: Array) -> void:
	seen[k] = true
	for d: Dictionary in world.doors[k]:
		if d["to"] != "" and not seen.has(d["to"]):
			out.append([k, d, d["to"]])
			_tour(world, d["to"], seen, out)
			for back: Dictionary in world.doors[d["to"]]:
				if back["to"] == k:
					out.append([d["to"], back, k])


func _walk() -> void:
	var notes := []
	var costs := []
	for id: String in ["first", "turned"]:
		var view := await _open({"map": id})
		_want(view.is_open, "map %s did not open: %s" % [id, view.problem])
		if not view.is_open:
			continue
		var world: T4DWalkWorld = view.world
		var walker: T4DWalker = view.walker
		var tour := []
		var seen := {}
		_tour(world, world.here, seen, tour)
		_want(seen.size() == 12 and tour.size() == 22, "%s: the tour is %d cubes and %d doorways" % [id, seen.size(), tour.size()])
		var saw := {"most": 0, "far": 0, "low": 0.0, "high": 0.0, "jump": 0.0, "was": walker.global_position, "nodes": 0, "empty": 0, "shut": 0}
		var look := func() -> void:
			saw["most"] = maxi(saw["most"], world.loaded().size())
			for k: String in world.loaded():
				if k != world.here and not (world.poly.residency as T4DNearResidency).neighbours(world.here).has(k):
					saw["far"] += 1
			saw["low"] = minf(saw["low"], walker.global_position.y)
			saw["high"] = maxf(saw["high"], walker.global_position.y)
			saw["jump"] = maxf(saw["jump"], walker.global_position.distance_to(saw["was"]))
			saw["was"] = walker.global_position
			saw["nodes"] = maxi(saw["nodes"], int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)))
			saw["empty"] += int(not world.is_ready_cube(world.here) or not world.is_ready_cube(world.key_at(walker.global_position)))
		_want(await _go(view, _middle(world, world.here), 20.0, look) >= 0.0, "%s: did not get to the middle of the first cube" % id)
		await _settle(30)
		var nodes_first := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		for t: Array in tour:
			var f: Transform3D = t[1]["frame"]
			var ok: bool = world.here == t[0]
			for p: Vector3 in [f * Vector3(0.6, 0, -4.0), f * Vector3(-0.6, 0, 4.0), _middle(world, t[2])]:
				var took := await _go(view, Vector3(p.x, 0, p.z), 20.0, look)
				ok = ok and took >= 0.0
			_want(ok and world.here == t[2] and world.key_at(walker.global_position) == t[2], "%s: from %s by %s to %s: ended in %s at %s" % [id, t[0], t[1]["id"], t[2], world.here, walker.global_position])
			if world.here != t[2]:
				break
		await _settle(60)
		_want(saw["empty"] == 0, "%s: for %d frames they were in a cube that was not there" % [id, saw["empty"]])
		_want(saw["far"] == 0 and saw["most"] <= 4, "%s: up to %d cubes were loaded; %d times one that is not next to theirs" % [id, saw["most"], saw["far"]])
		_want(saw["low"] > -0.05 and saw["high"] < 0.3, "%s: their feet went from %.3f to %.3f m" % [id, saw["low"], saw["high"]])
		_want(saw["jump"] < 5.0 / FPS * 1.2, "%s: they moved %.3f m in one step" % [id, saw["jump"]])
		var nodes_last := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		_want(absi(nodes_last - nodes_first) <= 40, "%s: nodes went from %d to %d over the walk" % [id, nodes_first, nodes_last])
		# walls: push against the inside of every wall of the cube, beside the doorway and at shut gates
		var held := 0
		for f: String in ["px", "nx", "pz", "nz"]:
			var frame := T4DFrame.of_face(world.cell_of(walker.global_position), f, world.pitch())
			for aside: float in [0.0, 4.2, -9.0]:
				var door := (world.doors[world.here] as Array).filter(func(d: Dictionary) -> bool: return (d["frame"] as Transform3D).origin.distance_to(frame.origin - Vector3(0, 12.8, 0)) < 0.1)
				if aside == 0.0 and not door.is_empty() and door[0]["to"] != "":
					continue                             # an open doorway: nothing to hold
				walker.put(frame * Vector3(aside, -15.9, -2.0), -frame.basis.z)
				await _go(view, frame * Vector3(aside, -16.0, 6.0), 1.5, look)
				var q := frame.affine_inverse() * walker.global_position
				held += 1
				_want(q.z < -T4DWalkWorld.WALL - T4DWalker.RADIUS + 0.05 and q.z > -1.2, "%s: wall %s at %.1f did not hold: %.2f m from it" % [id, f, aside, q.z])
			saw["was"] = walker.global_position
		costs.append_array(world.times)
		notes.append("%s: 12 cubes, %d doorways walked, at most %d cubes there at once, %d walls and shut gates held, %d nodes in all at the start and %d at the end (%d at most)" % [id, tour.size(), saw["most"], held, nodes_first, nodes_last, saw["nodes"]])
		view.queue_free()
		await _settle(3)
	_part("walk", "; ".join(notes) + ".\n    a plain cube: " + _cost(costs))
	# gates, with a link so slow that they get to the door first
	var slow := await _open({"map": "first"})
	var world: T4DWalkWorld = slow.world
	slow.walker.walk_speed = 12.0
	await _settle(30)
	slow.source.slow = 6.0
	_want(await _go(slow, _middle(world, "long1|1,0,0") + Vector3(0, 0, 1)) >= 0.0 and world.here == "long1|1,0,0", "did not get to the second cube")
	var door: Dictionary = (world.doors[world.here] as Array).filter(func(d: Dictionary) -> bool: return d["id"] == "s12")[0]
	var f: Transform3D = door["frame"]
	await _go(slow, f * Vector3(1.0, 0, 3.0), 2.5)
	var stopped: float = (f.affine_inverse() * slow.walker.global_position).z
	_want(world.gate_is_shut(world.here, "s12") and stopped < 0.0 and world.entries == 1, "with the next cube still on its way the gate did not hold (%.2f m past it)" % stopped)
	var got := await _go(slow, f * Vector3(0, 0, 6.0), 20.0)
	_want(got > 0.5 and world.entries == 2 and world.here == "long1|2,0,0", "when it had come the way was not open (%s)" % world.here)
	slow.queue_free()
	await _settle(3)
	_part("gates", "a gate held %.2f m short of the doorway until the cube beyond had come, then let them through (%.1f s later)" % [-stopped, got])


func _cost(times: Array) -> String:
	var ms := times.map(func(t: Dictionary) -> float: return t["build_ms"])
	var ready := times.map(func(t: Dictionary) -> float: return t["ready_ms"])
	var nodes := times.map(func(t: Dictionary) -> int: return t["nodes"])
	ms.sort()
	ready.sort()
	nodes.sort()
	return "%d built; %d to %d nodes; built in %.1f ms (middle), %.1f ms (slowest); ready to stand on after %.0f ms (middle), %.0f ms (slowest)" % [ms.size(), nodes[0], nodes[-1], ms[ms.size() / 2], ms[-1], ready[ready.size() / 2], ready[-1]]


func _settle(n: int) -> void:
	for k in range(n):
		await physics_frame


# ------------------------------------------------------------------ 3: stations
func _stations() -> void:
	var notes := []
	for id: String in ["first", "turned"]:
		var view := await _open({"map": id})
		var world: T4DWalkWorld = view.world
		var walker: T4DWalker = view.walker
		_want(world.stations.size() == 3, "%s has %d stations" % [id, world.stations.size()])
		_want(walker.board(world.stations[0]["address"]).contains("only board at a station") and walker.on_foot(), "%s: they boarded in the middle of nowhere" % id)
		_want(walker.leave() == "you are on foot", "%s: they got off nothing" % id)
		var by_name := {}
		for s: Dictionary in world.stations:
			by_name[s["name"]] = s
		# to the first station on foot, along the doorways
		var path := _path(world, world.here, world.stations[0]["key"])
		for d: Dictionary in path:
			var f: Transform3D = d["frame"]
			for p: Vector3 in [f * Vector3(0, 0, -3), f * Vector3(0, 0, 3)]:
				await _go(view, Vector3(p.x, 0, p.z))
			await _go(view, _middle(world, d["to"]))
		await _go(view, world.stations[0]["pad"])
		_want(walker.can_board() == world.stations[0], "%s: they are not at %s" % [id, world.stations[0]["name"]])
		await _settle(3)
		await process_frame
		await process_frame
		_want(view.rides.get_children().filter(func(b: Node) -> bool: return not b.is_queued_for_deletion()).size() == 2, "%s: there is no button for each ride" % id)
		_want(walker.board(world.stations[0]["address"]).begins_with("you are at"), "%s: a ride to where they are" % id)
		_want(walker.board("nowhere:0,0,0:in:x").contains("no station"), "%s: a ride to nowhere" % id)
		var worst := 0.0
		var bent := 0.0
		var most := 0
		var empty := 0
		var trips := 0
		var metres := 0.0
		var refusals := 0
		for hop: Array in [[0, 1], [1, 2], [2, 0], [0, 2], [2, 1], [1, 0]]:
			var from: Dictionary = world.stations[hop[0]]
			var to: Dictionary = world.stations[hop[1]]
			var why: String = view.ride_to(to["address"])
			_want(why == "", "%s: from %s to %s: %s" % [id, from["name"], to["name"], why])
			if why != "":
				break
			while walker.mode == T4DWalker.BOARDING:
				await physics_frame
			var was := walker.global_position
			var face := walker.heading
			var length: float = walker.rider.route["length"]
			var passed := {}
			var n := 0
			while walker.mode == T4DWalker.RIDE and n < 6000:
				await physics_frame
				n += 1
				worst = maxf(worst, walker.global_position.distance_to(was) - walker.ride_speed / FPS)
				bent = maxf(bent, face.angle_to(walker.heading))
				was = walker.global_position
				face = walker.heading
				most = maxi(most, world.loaded().size())
				empty += int(not world.is_ready_cube(world.key_at(was)))
				if n % 40 == 20 and walker.station.is_empty() and walker.mode == T4DWalker.RIDE:
					refusals += 1
					_want(walker.leave().contains("only get off at a station") and walker.mode == T4DWalker.RIDE, "%s: they got off between stations" % id)
				if not walker.station.is_empty() and walker.station != from:
					passed[walker.station["name"]] = true
			while walker.mode == T4DWalker.LEAVING:
				await physics_frame
			await physics_frame
			_want(walker.on_foot() and walker.can_board() == to and walker.global_position.distance_to(to["pad"]) < 0.3 and world.here == to["key"], "%s: the ride to %s ended at %s in %s" % [id, to["name"], walker.global_position, world.here])
			_want(absf(walker_travel(walker, length) - length) < 0.05, "%s: the ride to %s was not its whole length" % [id, to["name"]])
			trips += 1
			metres += length
			await _settle(20)
			_want(walker.is_on_floor(), "%s: not standing at %s" % [id, to["name"]])
		_want(empty == 0 and most <= 4, "%s: riding, %d frames in a cube that was not there, up to %d cubes" % [id, empty, most])
		_want(worst < 0.002 and bent < 0.03, "%s: riding, a step %.4f m too long or a turn of %.4f rad in one frame" % [id, worst, bent])
		notes.append("%s: %d rides, %d m, at most %d cubes there; in one frame never more than %.4f m past what the speed gives, never more than %.2f degrees of turn; %d tries at getting off on the way refused" % [id, trips, roundi(metres), most, maxf(worst, 0.0), rad_to_deg(bent), refusals])
		if id == "first":
			await _get_off_half_way(view)
			await _held(view)
		view.queue_free()
		await _settle(3)
	_part("stations", "; ".join(notes) + "; one stop taken half way; a cart held at a gate went on when the cube came")


func walker_travel(w: T4DWalker, _length: float) -> float:
	return w.rider.travelled if w.rider != null else _length


func _path(world: T4DWalkWorld, from: String, to: String) -> Array:
	var came := {from: null}
	var open := [from]
	while not open.is_empty():
		var k: String = open.pop_front()
		for d: Dictionary in world.doors[k]:
			if d["to"] != "" and not came.has(d["to"]):
				came[d["to"]] = [k, d]
				open.append(d["to"])
	var out := []
	var k := to
	while came.get(k) != null:
		out.push_front(came[k][1])
		k = came[k][0]
	return out


## From wherever they are, a ride that passes a station: they get off there.
func _get_off_half_way(view: Node3D) -> void:
	var world: T4DWalkWorld = view.world
	var walker: T4DWalker = view.walker
	var at := walker.can_board()
	for to: Dictionary in world.stations:
		if to == at or walker.board(to["address"]) != "":
			continue
		if walker._stops.size() < 2:
			while not walker.on_foot():
				await physics_frame
			at = to
			continue
		while walker.mode != T4DWalker.RIDE or walker.station.is_empty() or walker.station == at:
			await physics_frame
		var half := walker.station
		_want(half != to, "the cart did not stop on its way")
		await process_frame
		await process_frame
		_want(walker.leave() == "", "they could not get off at %s" % half["name"])
		while not walker.on_foot():
			await physics_frame
		_want(walker.can_board() == half, "they got off at %s and are not there" % half["name"])
		return
	_want(false, "no ride passes a station")


## A ride while the files are slow: the cart waits at the border, in a cube that is there, and goes on.
func _held(view: Node3D) -> void:
	var world: T4DWalkWorld = view.world
	var walker: T4DWalker = view.walker
	world.poly.residency.budget["cache_bytes"] = 1       # nothing kept, so that every cube is fetched again
	view.source.slow = 9.0
	var at := walker.can_board()
	var to: Dictionary = world.stations.filter(func(s: Dictionary) -> bool: return s != at)[0]
	for s: Dictionary in world.stations:
		if s != at and world.line(at, s)["length"] > world.line(at, to)["length"]:
			to = s
	_want(walker.board(to["address"]) == "", "could not board for the slow ride")
	var held := 0
	var n := 0
	while not walker.on_foot() and n < 12000:
		await physics_frame
		n += 1
		if walker.held != "":
			held += 1
			if not world.is_ready_cube(world.here) or walker.pace != 0.0:
				_want(false, "held, and not standing still in a cube that is there")
	_want(held > 30 and walker.on_foot() and walker.can_board() == to, "a cart on a slow link: held for %d frames, arrived: %s" % [held, walker.can_board().get("name", "no")])


# ------------------------------------------------------------------ a door that lets people through one way only
func _one_way() -> void:
	var pieces: Array = Fixtures.pieces()
	for p: Dictionary in pieces:
		if p["def"]["definition_id"] == "tee":
			_socket(p["def"], "w")["flow"] = "in"
	var map: Dictionary = Fixtures.maps()[0]
	var pack: Dictionary = T4DPackWriter.build("oneway", "oneway-1", pieces, [map])
	_want((pack["problems"] as PackedStringArray).is_empty(), "the one-way pack: %s" % [pack["problems"]])
	var dir := _packs + "_oneway"
	for path: String in pack["files"]:
		DirAccess.make_dir_recursive_absolute(dir.path_join(path).get_base_dir())
		FileAccess.open(dir.path_join(path), FileAccess.WRITE).store_buffer(pack["files"][path])
	var view := await _open({"map": "first", "packs": dir})
	var world: T4DWalkWorld = view.world
	for d: Dictionary in _path(world, world.here, "tee1|0,0,0"):
		var f: Transform3D = d["frame"]
		await _go(view, f * Vector3(0, 0, -4))
		await _go(view, f * Vector3(0, 0, 4))
	_want(world.here == "tee1|0,0,0", "the one-way door did not let them in (%s)" % world.here)
	var back: Dictionary = (world.doors[world.here] as Array).filter(func(d: Dictionary) -> bool: return d["id"] == "w")[0]
	await _go(view, back["frame"] * Vector3(0, 0, 4), 4.0)
	_want(world.here == "tee1|0,0,0" and world.gate_is_shut("tee1|0,0,0", "w") and back["why"] == "it is only a way in", "the one-way door let them back out: in %s, shut %s, '%s'" % [world.here, world.gate_is_shut("tee1|0,0,0", "w"), back["why"]])
	view.queue_free()
	await _settle(3)
	_part("one way", "in by a door that is only a way in, and not out again")


# ------------------------------------------------------------------ the switch
func _doors() -> void:
	if not ResourceLoader.exists(SIDE_DOOR):
		return
	var door: GDScript = load(SIDE_DOOR)
	var walk: String = door.scene_for("?tat4d=walk")
	_want(walk != "" and ResourceLoader.exists(walk), "?tat4d=walk opens nothing")
	for q: String in ["", "?", "?viewer", "?tat4d=1", "?tat4d=0", "?tat4d=poly", "?tat4d=walks", "?walk", "?debug", "?v=2026.11.15b&debug"]:
		_want(door.scene_for(q) != walk, "%s opens the walk" % q)
	_want(door.scene_for("") == "" and door.scene_for("?debug") == "", "a plain address does not open the garden")
	_part("doors", "?tat4d=walk opens the walk and nothing else does")


func _game() -> void:
	if not ResourceLoader.exists(SIDE_DOOR):
		return
	var view := await _open({"scene": (load(SIDE_DOOR) as GDScript).scene_for("?tat4d=walk"), "map": "first"})
	var world: T4DWalkWorld = view.world
	_want(view.is_open and view.get("pet") != null, "the game's view did not open: %s" % view.problem)
	for d: Dictionary in _path(world, world.here, "long1|2,0,0"):
		var f: Transform3D = d["frame"]
		for p: Vector3 in [f * Vector3(0, 0, -4), f * Vector3(0, 0, 4)]:
			_want(await _go(view, p) >= 0.0, "the pet did not get to %s" % p)
	await _settle(120)
	_want(world.here == "long1|2,0,0" and world.is_ready_cube("long1|3,0,0") and view.walker.is_on_floor(), "the pet is in %s" % world.here)
	_part("game", "a pet walked through three cubes of the game's art. " + _cost(world.times))
	view.queue_free()
	await _settle(3)
