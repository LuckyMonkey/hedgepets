extends SceneTree

## The polycube demo a person opens (addons/tat4d/examples/polycube/poly_view.tscn), with nothing drawn: which web
## address opens it, that it builds its worlds only from a pack it fetches, the ride from the map's entry to its far
## end with the port ahead showing the next world before each crossing, what is kept while it rides, a pack that is
## not there, a link that goes down and comes back, and the three ways of looking. Pictures: tools/capture/capture_tat4d_poly.gd.
##   godot --headless --audio-driver Dummy --path . --script tools/checks/tat4d_poly_view_check.gd --fixed-fps 60
## Give it `-- <folder or address>` to read that pack; otherwise it writes the fixtures to a scratch folder and reads that.

const VIEW := "res://addons/tat4d/examples/polycube/poly_view.tscn"
const SIDE_DOOR := "res://scripts/garden/side_door.gd"
const Fixtures := preload("res://addons/tat4d/examples/polycube/poly_fixtures.gd")

var _failed := 0
var _checked := 0


func _init() -> void:
	call_deferred("_run")


func _want(ok: bool, what: String) -> void:
	_checked += 1
	if not ok:
		_failed += 1
		print("FAIL: ", what)


func _frames(n: int) -> void:
	for k in range(n):
		await process_frame


func _until(test: Callable, most: int) -> int:
	for k in range(most):
		if test.call():
			return k
		await process_frame
	return most


func _open(options: Dictionary) -> Node3D:
	var view: Node3D = (load(VIEW) as PackedScene).instantiate()
	view.options = options
	root.add_child(view)
	if not view.is_open and view.problem == "":
		await view.opened
	return view


func _run() -> void:
	_doors()
	var args := OS.get_cmdline_user_args()
	var packs: String = args[0] if args.size() > 0 else ""
	if packs == "":
		packs = OS.get_user_data_dir().path_join("tat4d_poly_view_check")
		var pack: Dictionary = Fixtures.pack()
		for path: String in pack["files"]:
			DirAccess.make_dir_recursive_absolute(packs.path_join(path).get_base_dir())
			FileAccess.open(packs.path_join(path), FileAccess.WRITE).store_buffer(pack["files"][path])
	var src := FileAccess.get_file_as_string(VIEW.replace(".tscn", ".gd"))
	_want(not src.contains("poly_fixtures") and not src.contains("piece_"), "the view knows the fixture worlds: they must come from the pack")

	# no pack there: says so, shows nothing, does not fall over
	var lost := await _open({"packs": packs + "_missing", "mode": "ride"})
	await _frames(5)
	_want(not lost.is_open and lost.problem.contains("catalog.json") and lost.readout.text.contains("could not be opened") and lost.status()["open"] == false, "a pack that is not there: %s" % lost.problem)
	lost.queue_free()
	await _frames(2)

	# the ride
	var view := await _open({"packs": packs, "mode": "ride", "map": "chain", "speed": "24"})
	_want(view.is_open and view.problem == "", "the pack did not open: %s" % view.problem)
	if not view.is_open:
		print("%d failed" % _failed)
		quit(1)
		return
	var s: Dictionary = view.status()
	_want(s["route"] == ["i1", "t1", "l1", "s1"] and s["world"] == "i1" and s["cube"] == "polydemo/i1:0,0,0" and is_equal_approx(s["length"], 240.0), "the ride is not the long way through chain: %s" % [s])
	_want(root.find_children("*", "Camera3D", true, false).size() == 2 and root.find_children("*", "SubViewport", true, false).size() == 1, "not one camera and one view through a port")
	for name: String in ["overview", "inspect", "ride", "pause", "map", "slow", "back"]:
		var b: Button = view.buttons[name]
		_want(b.is_visible_in_tree() and b.text != "" and b.size.y >= 80.0 and Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(b.get_global_rect()), "button %s is missing, small or off the screen: %s" % [name, b.get_global_rect()])
	var shown_before := {}                               # edge id -> the port showed the next world before the crossing
	var most_worlds := 0
	var most_full := 0
	var most_kept := 0
	var most_labels := 0
	var not_full := 0
	var nodes_early := 0
	var most_nodes := 0
	var label_seen := false
	var crossed := 0
	var frames := 0
	while not view.rider.done() and frames < 4000:
		await process_frame
		frames += 1
		if view.live_key != "":
			shown_before[view.live_key] = true
		if view.handovers > crossed:
			crossed = view.handovers
			var e: Dictionary = view.route["steps"].filter(func(st: Dictionary) -> bool: return st.has("cross"))[crossed - 1]["cross"]
			_want(shown_before.has(e["id"]), "crossing %d (%s) happened without the port having shown the next world first" % [crossed, e["id"]])
			_want(view.cam.global_position.distance_to((view._worlds[view.rider.world]["node"] as Node3D).global_transform * ((view.rider.pose()["pos"] as Vector3) + Vector3.UP * view.EYE)) < 0.01,
				"after crossing %d the camera is not where the rider is in the new world" % crossed)
		var res: T4DResidency = view.poly.residency
		var full := 0
		for k: String in res.resident:
			full += int(res.resident[k]["level"] == T4DResidency.FULL)
		most_full = maxi(most_full, full)
		most_kept = maxi(most_kept, res.resident.size())
		most_worlds = maxi(most_worlds, view._worlds.size())
		not_full += int(res.level_of(view._here) != T4DResidency.FULL and view.rider.travelled > 0.0)
		var labels := view.find_children("*", "Label3D", true, false).filter(func(l: Label3D) -> bool: return l.is_visible_in_tree())
		most_labels = maxi(most_labels, labels.size())
		for l: Label3D in labels:
			label_seen = label_seen or l.text.begins_with("i1:1,0,0:nz:0,-1\nport n: START and EXIT\nto k1:1,0,1:pz:0,-1")
		var nodes := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		most_nodes = maxi(most_nodes, nodes)
		if frames == 30:
			nodes_early = nodes
	s = view.status()
	_want(view.rider.done() and s["crossings"] == 3 and view.handovers == 3 and s["world"] == "s1" and s["cube"] == "polydemo/s1:2,0,0", "the ride did not arrive: %s" % [s])
	_want(most_worlds == 2, "more or fewer than two worlds were ever built at once: %d" % most_worlds)
	_want(most_full <= 2 and most_kept <= 4 and not_full == 0, "kept %d full cubes and %d in all; %d frames in a cube that was not full" % [most_full, most_kept, not_full])
	_want(label_seen, "the port to k1 never carried its address")
	_want(view.readout.text.contains("Arrived at polydemo/s1:2,0,0:px:0,-1 after 240 m and 3 crossings") and view.readout.text.contains("Cubes kept"), "the readout at the end:\n%s" % view.readout.text)
	_want(s["asked"] >= 20 and s["asked"] <= 45 and s["stats"]["failed"] == 0 and s["bytes_in"] > 10000 and s["bytes_in"] < 40204, "fetched %d files, %d bytes: the whole pack is 58 files, 40204 bytes" % [s["asked"], s["bytes_in"]])
	await _frames(10)
	var nodes_end := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_want(nodes_end <= nodes_early + 12, "nodes built up over the ride: %d near the start, %d at the end" % [nodes_early, nodes_end])
	print("ride: 240 m, 3 crossings, each port showed the next world first; %d files fetched (%d bytes of 40204); never more than %d worlds built, %d full cubes, %d cubes kept, %d labels; nodes %d near the start, %d at most, %d at the end" % [
		s["asked"], s["bytes_in"], most_worlds, most_full, most_kept, most_labels, nodes_early, most_nodes, nodes_end])

	# the three ways of looking, and another map
	view.set_mode("inspect")
	await _frames(5)
	var texts := view.find_children("*", "Label3D", true, false).filter(func(l: Label3D) -> bool: return l.is_visible_in_tree()).map(func(l: Label3D) -> String: return l.text)
	var def: T4DPolyDef = view.poly.map.def_of("s1")
	_want(texts.size() == def.cells.size() + def.nodes.size(), "one world: %d labels for %d cubes and %d nodes" % [texts.size(), def.cells.size(), def.nodes.size()])
	var ok := true
	for t: String in texts:
		ok = ok and T4DPolyAddress.parse(t.get_slice("\n", 0)) != null
	_want(ok and texts.any(func(t: String) -> bool: return t.contains("capped: nothing is placed against it")) and texts.any(func(t: String) -> bool: return t.contains(":in:c0")), "one world: a label does not start with an address, or a capped port or a junction is not labelled")
	view.set_mode("overview")
	await _frames(5)
	texts = view.find_children("*", "Label3D", true, false).filter(func(l: Label3D) -> bool: return l.is_visible_in_tree()).map(func(l: Label3D) -> String: return l.text)
	_want(texts.size() == 6 + 5 and texts.has("k1\n(piece_k)") and texts.has("i1/e both ways t1/w"), "the whole map: %s" % [texts])
	view.open_map("tower")
	await view.opened
	await _frames(5)
	texts = view.find_children("*", "Label3D", true, false).filter(func(l: Label3D) -> bool: return l.is_visible_in_tree()).map(func(l: Label3D) -> String: return l.text)
	_want(view.is_open and view.status()["route"].size() >= 3 and texts.has("o1/down one way to k1/up") and texts.has("i1/e both ways t1/w (by hand)"), "the tower map: %s" % [texts])
	for id: String in ["ring", "chain", "tower", "chain"]:
		view.open_map(id)
		await view.opened
		await _frames(3)
	var nodes_after := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	view.open_map("ring")
	await view.opened
	view.open_map("chain")
	await view.opened
	await _frames(3)
	_want(int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) <= nodes_after, "opening maps over and over builds nodes up: %d then %d" % [nodes_after, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	view.open_map("nowhere")
	await view.opened
	_want(not view.is_open and view.problem.contains("no map called nowhere"), "a map that is not in the pack: %s" % view.problem)
	view.queue_free()
	await _frames(3)

	# the link goes down at the first port: held there, in the world it was in, and it says why; mended, it goes on
	view = await _open({"packs": packs, "mode": "ride", "map": "chain", "speed": "40"})
	view.break_ahead(true)
	await _until(func() -> bool: return view.rider.waiting.contains("gave up"), 60000)   # the waits between tries are real seconds
	s = view.status()
	_want(view.rider.waiting.contains("gave up") and s["world"] == "i1" and s["cube"] == "polydemo/i1:3,0,0" and s["crossings"] == 0 and view.readout.text.contains("HELD at a gate") and s["kept"].get("i1|3,0,0", "") == "full",
		"with the link down the rider is not held, safe, at the last port of i1: %s" % [s])
	view.command("mend")
	await _until(func() -> bool: return view.rider.crossings >= 1, 20000)
	_want(view.rider.crossings >= 1 and view.rider.waiting == "", "after the link was mended the rider did not go on (%s)" % view.rider.waiting)
	view.queue_free()
	await _frames(3)
	print("looks: one world with every part addressed, the whole map, another map, a map that is not there; a dead link held the rider at the gate and mending let it through")
	print("PASS tat4d_poly_view_check (%d checks)" % _checked if _failed == 0 else "FAIL tat4d_poly_view_check: %d of %d checks failed" % [_failed, _checked])
	quit(1 if _failed > 0 else 0)


func _doors() -> void:
	if not FileAccess.file_exists(SIDE_DOOR):
		print("doors: not checked (no game here: the addon on its own)")
		return
	var door: GDScript = load(SIDE_DOOR)
	var poly: String = door.TAT4D_POLY
	_want(poly == VIEW, "the side door's polycube scene is not the view")
	for q: String in ["?tat4d=poly", "?tat4d=poly&map=ring", "?debug&tat4d=poly", "?map=tower&mode=ride&tat4d=poly"]:
		_want(door.scene_for(q) == VIEW, "%s does not open the polycube demo" % q)
	for q: String in ["", "?", "?tat4d=1", "?tat4d", "?tat4d=0", "?viewer", "?poly", "?tat4d=polycube", "?tat4d=POLY", "?start=blocks", "?debug", "?map=ring"]:
		_want(door.scene_for(q) != VIEW, "%s opens the polycube demo" % q)
	_want(door.scene_for("?tat4d=1") == door.TAT4D and door.scene_for("?tat4d") == door.TAT4D and door.scene_for("?tat4d=0") == "" and door.scene_for("?viewer") == door.VIEWER and door.scene_for("") == "",
		"the doors that were there before have moved")
	print("doors: 17 addresses; ?tat4d=poly opens the polycube demo and nothing else does; ?tat4d=1 and ?viewer are as they were")
