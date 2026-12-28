extends SceneTree

## The habitat addon (addons/tat4d) on its own, with two bare rooms and no game: the maths of an opening, shapes and joins
## that must be turned down, and a traveller going back and forth a hundred times.
##   godot --headless --audio-driver Dummy --path . --script tools/checks/tat4d_check.gd

var _failed := 0


func _init() -> void:
	call_deferred("_run")


func _want(ok: bool, what: String) -> void:
	if not ok:
		_failed += 1
		print("FAIL: ", what)


func _run() -> void:
	_maths()
	_shapes()
	_joins()
	await _travel()
	print("PASS tat4d_check" if _failed == 0 else "%d failed" % _failed)
	quit(1 if _failed > 0 else 0)


func _maths() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for k in range(200):
		var a := Transform3D(Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU), Vector3(rng.randf(), rng.randf(), rng.randf()) * 50.0)
		var b := Transform3D(Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU), Vector3(rng.randf(), rng.randf(), rng.randf()) * 50.0)
		var m := T4DFrame.between(a, b)
		_want(T4DFrame.is_rigid(m), "a join isn't a pure turn")
		_want((m * a.origin).distance_to(b.origin) < 0.001, "the middles of the openings don't meet")
		_want((m.basis * a.basis.z).distance_to(-b.basis.z) < 0.001, "out of one isn't into the other")
		_want((m.basis * a.basis.y).distance_to(b.basis.y) < 0.001, "up isn't up")
		var p := Vector3(rng.randf(), rng.randf(), rng.randf()) * 9.0
		_want((T4DFrame.between(b, a) * (m * p)).distance_to(p) < 0.002, "there and back isn't where it was")
	var hole := T4DFrame.of_face(Vector3i.ZERO, "ny", 10.0)
	var sky := T4DFrame.of_face(Vector3i(3, 2, 1), "py", 10.0)
	_want((T4DFrame.between(hole, sky).basis * Vector3(1, -9, 0)).distance_to(Vector3(1, -9, 0)) < 0.001, "falling through a floor isn't falling from a ceiling")
	_want(not T4DFrame.is_rigid(Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)), "a mirrored frame was let through")
	_want(not T4DFrame.is_rigid(Transform3D(Basis.from_scale(Vector3(1, 2, 1)), Vector3.ZERO)), "a stretched frame was let through")
	print("maths: 200 random joins, there and back, floor to ceiling")


func _door(id: String, c: Vector3i, f: String, kind := "walk") -> T4DSocket:
	return T4DSocket.on_face(id, c, f, 10.0, Vector2(4, 4), Vector2.ZERO, kind)


func _shapes() -> void:
	var l := T4DShape.make([Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(2, 0, 1)], 10.0)
	_want(l.problems([_door("a", Vector3i(0, 0, 0), "nx")]).is_empty(), "a good L was turned down")
	_want(not l.problems([_door("a", Vector3i(0, 0, 0), "px")]).is_empty(), "a door on an inside face was let through")
	_want(not l.problems([_door("a", Vector3i(5, 0, 0), "px")]).is_empty(), "a door on a missing cell was let through")
	_want(not l.problems([_door("a", Vector3i(0, 0, 0), "nx"), _door("b", Vector3i(0, 0, 0), "nx")]).is_empty(), "two doors in one place were let through")
	_want(not T4DShape.make([Vector3i(0, 0, 0), Vector3i(2, 0, 0)], 10.0).problems([]).is_empty(), "a shape in two bits was let through")
	_want(not T4DShape.make([Vector3i(0, 0, 0), Vector3i(0, 0, 0)], 10.0).problems([]).is_empty(), "a doubled cell was let through")
	_want(l.is_free(Vector3(15, 5, 5), 0.5) and not l.is_free(Vector3(5, 5, 15), 0.5), "the L's inside is wrong")
	_want(not l.is_free(Vector3(-1, 5, 5), 0.5) and l.is_free(Vector3(-1, 5, 5), 0.5, [_door("a", Vector3i(0, 0, 0), "nx")]), "a door doesn't let you through")
	print("shapes: bad ones turned down")


func _joins() -> void:
	var g := T4DGraph.new()
	var one := T4DShape.make([Vector3i.ZERO], 10.0)
	for h: String in ["a", "b", "c", "d"]:
		_want(g.add(h, one, [_door("e", Vector3i.ZERO, "px"), _door("w", Vector3i.ZERO, "nx"), _door("down", Vector3i.ZERO, "ny", "fall")]).is_empty(), "couldn't add a habitat")
	_want(g.join_both("a", "e", "b", "w") == "" and g.join_both("b", "e", "c", "w") == "" and g.join_both("c", "e", "a", "w") == "", "couldn't join a loop")
	_want(g.join("a", "e", "d", "w") != "", "one opening leads to two places")
	_want(g.join("d", "e", "nowhere", "w") != "", "joined to a place that isn't there")
	_want(g.join("d", "down", "a", "e") != "", "a drop was joined to a doorway")
	_want(g.route("a", "c").size() == 1 and g.route("a", "d").is_empty(), "the way round a loop is wrong")
	_want(g.join_both("d", "e", "a", "w") != "" and g.edge("d", "e").is_empty(), "a failed two-way join left a one-way edge")
	g.set_open("a", "w", false)
	_want(g.edge("a", "w").is_empty() and g.route("a", "c").size() == 2, "a shut opening still leads somewhere")
	print("joins: a loop, a shut door, bad joins turned down")


func _travel() -> void:
	var g := T4DGraph.new()
	var one := T4DShape.make([Vector3i.ZERO], 10.0)
	g.add("here", one, [_door("out", Vector3i.ZERO, "px"), _door("hole", Vector3i.ZERO, "ny", "fall")])
	g.add("there", one, [_door("in", Vector3i.ZERO, "pz"), _door("sky", Vector3i.ZERO, "py", "fall")])
	g.join_both("here", "out", "there", "in")
	g.join("here", "hole", "there", "sky")
	var w := T4DWorld.new()
	w.graph = g
	w.builder = func(_h: String) -> Node3D: return Node3D.new()
	root.add_child(w)
	var why := []
	w.refused.connect(func(_e: String, reason: String) -> void: why.append(reason))
	await w.open("here")
	var p := w.node_of("here").global_position + Vector3(5, 5, 5)
	_want(w.travel(p, p + Vector3(9, 0, 0)).is_empty() and why.size() == 1 and w.active == "here", "went into a habitat that isn't built")
	await w.prepare()
	_want(w.travel(p, p + Vector3(9, 0, 9)).is_empty(), "went through the wall beside the opening")
	_want(w.travel(p, p + Vector3(5.4, 0, 0)).is_empty(), "crossed before it was through")
	var v := Vector3(3, 0, 0.5)
	var nodes := 0
	for k in range(100):
		var out := w.active == "here"
		var from: Vector3 = w.node_of(w.active).global_position + Vector3(5, 5, 5)
		var dir := Vector3.RIGHT if out else Vector3.BACK
		var speed := v.length()
		var step := w.travel(from, from + dir * 7.0)
		_want(not step.is_empty(), "crossing %d didn't happen" % k)
		if step.is_empty():
			break
		var landed: Vector3 = (step["map"] as Transform3D) * (from + dir * 7.0) - w.node_of(w.active).global_position
		v = (step["map"] as Transform3D).basis * v
		_want(one.is_free(landed, 0.3), "crossing %d landed outside the room (%s)" % [k, landed])
		_want(absf(v.length() - speed) < 0.001, "crossing %d changed the speed" % k)
		_want(w.travel(landed, landed).is_empty(), "crossing %d happened twice" % k)
		await w.prepare()
		await process_frame
		if k == 1:
			nodes = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	_want(w.crossings == 100 and w.active == "here", "a hundred crossings didn't end where they began")
	_want(Performance.get_monitor(Performance.OBJECT_NODE_COUNT) <= nodes, "nodes built up: %d, was %d" % [Performance.get_monitor(Performance.OBJECT_NODE_COUNT), nodes])
	_want(v.distance_to(Vector3(3, 0, 0.5)) < 0.01, "fifty round trips turned the traveller: %s" % v)
	p = w.node_of("here").global_position + Vector3(5, 5, 5)
	var fall := w.travel(p, p + Vector3(0, -40, 0))          # far past the plane in one step
	_want(not fall.is_empty() and w.active == "there", "fell through the floor and arrived nowhere")
	_want(w.travel(p, p).is_empty() and g.edge("there", "sky").is_empty() and not w.beyond("sky").is_empty(), "the way in from above isn't one way")
	print("travel: 100 crossings, %d habitats kept, one fall" % w.residents().size())
