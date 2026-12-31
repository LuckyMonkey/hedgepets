extends Node3D

## The polycube model made to be looked at. Nothing of any game is used, and no world is built in: a map is opened
## from a cube pack fetched while this runs (a folder, or an address beside the web build), and cubes arrive as the
## camera needs them.
##
## Three ways of looking:
##   overview   the whole map as it fits together: every world a group of giant translucent cubes, with its rails
##   inspect    one world from outside, every cube, port, seam and junction labelled with its address
##   ride       the camera follows the rails from the map's entry to the far end. The port ahead shows the next world
##              before you are in it (a live view through it: one at a time), and going through hands the camera over
##
## Options (the page's query on the web, `-- key=value` at a desk, or `options` set before it enters the tree):
##   map=chain|ring|tower   mode=overview|inspect|ride   speed=<m/s>   slow=<seconds added to every fetch>
##   packs=<folder or address of the pack>
## On the web the page can read window.tat4d_poly and may set window.tat4d_poly_cmd to one of
## "overview", "inspect", "ride", "pause", "go", "map:<id>", "slow:<seconds>", "break", "mend".
##   godot --path . res://addons/tat4d/examples/polycube/poly_view.tscn -- packs=/path/to/polydemo map=ring

const SLOT := 2000.0                     # worlds stand this far apart, one above the other: further than the camera sees
const EYE := 2.2                         # how far above the rail the riding camera is
const LIVE_WITHIN := 56.0                # a port this close ahead (metres of rail) gets the one live view
const SKY := Color(0.83, 0.87, 0.91)
const INK := Color(0.13, 0.12, 0.10)
const PAPER := Color(0.96, 0.94, 0.88, 0.92)
const STATE_COLOURS := {
	"full": Color(0.55, 0.80, 0.60, 0.13), "preview": Color(0.98, 0.76, 0.30, 0.16), "loading": Color(0.40, 0.62, 1.0, 0.20),
	"failed": Color(1.0, 0.30, 0.25, 0.26), "shell": Color(0.62, 0.64, 0.70, 0.09),
}
const FLOW_COLOURS := {"both": Color(0.20, 0.70, 0.35), "in": Color(0.20, 0.45, 0.95), "out": Color(0.95, 0.55, 0.15), "capped": Color(0.45, 0.45, 0.48)}
const FLOW_WORDS := {"both": "START and EXIT", "in": "START only", "out": "EXIT only"}
const MAP_IDS := ["chain", "ring", "tower"]

var options := {}
var poly: T4DPolyWorld
var source: T4DPackSource
var rider: T4DRailRider
var route := {}
var mode := "overview"
var map_id := "chain"
var speed := 7.0
var paused := false
var is_open := false
var problem := ""
var readout: Label
var buttons := {}
var cam: Camera3D
var live_key := ""                       # the edge the live view is showing, or ""
var handovers := 0
var last := "Nothing yet."
var _env: Environment
var _portal: T4DPortalView
var _worlds := {}                        # world -> {"node", "slot", "shell", "items": {type: MultiMeshInstance3D}}
var _atlas: Node3D
var _labels: Node3D
var _labelled := ""
var _look := Vector3.FORWARD
var _behind := ""
var _here := ""
var _told := ""
var _clock := 0.0
var _since := 0.0
var _spin := 0.6
var _mats := {}
var _stills := {}                        # edge id -> MeshInstance3D: a plain surface in a port nobody is drawing a view for

signal opened


func _ready() -> void:
	_read_options()
	_build_looking()
	source = T4DPackSource.new()
	source.base = str(options.get("packs", _default_packs()))
	source.slow = float(options.get("slow", 0.0))
	add_child(source)
	poly = T4DPolyWorld.new()
	add_child(poly)
	poly.cube_changed.connect(_on_cube_changed)
	_portal = T4DPortalView.new()
	add_child(_portal)
	mode = str(options.get("mode", "overview"))
	speed = float(options.get("speed", speed))
	open_map(str(options.get("map", "chain")))


func _read_options() -> void:
	var pairs: PackedStringArray = OS.get_cmdline_user_args()
	if OS.has_feature("web"):
		pairs = str(JavaScriptBridge.eval("location.search")).trim_prefix("?").split("&", false)
	for pair: String in pairs:
		if pair.contains("=") and not options.has(pair.get_slice("=", 0)):
			options[pair.get_slice("=", 0)] = pair.get_slice("=", 1)


func _default_packs() -> String:
	if OS.has_feature("web"):
		return str(JavaScriptBridge.eval("new URL('tat4d_packs/polydemo/', location.href).href"))
	return ProjectSettings.globalize_path("res://").path_join("deploy/web/tat4d_packs/polydemo")


## Open another map of the same pack (or the same one again). Everything built for the last one is let go.
func open_map(id: String) -> void:
	is_open = false
	map_id = id
	rider = null
	route = {}
	handovers = 0
	live_key = ""
	_portal.rest()
	for w: String in _worlds.keys():
		_drop_world(w)
	if _atlas != null:
		_atlas.queue_free()
		_atlas = null
	_clear_labels()
	last = "Opening map %s from %s" % [id, source.base]
	await get_tree().process_frame                       # so that whoever asked can wait for `opened`, however fast the pack answers
	problem = await poly.open(source, id)
	if problem != "":
		last = "The pack could not be opened: %s. Nothing is shown. Tap the map button to try again." % problem
		print("tat4d poly: ", last)
		opened.emit()
		return
	var m := poly.map
	var start := m.address(m.entries[0]["world"], m.entries[0]["port"])
	route = m.route(start, m.farthest_port(start))
	rider = T4DRailRider.new(m, route)
	_look = Vector3.ZERO
	_here = ""
	_behind = ""
	_build_atlas()
	is_open = true
	last = "Map %s is open: %d worlds, %d joins. The ride is %d m through %s." % [id, m.where.size(), m.edges.size(), roundi(route["length"]), ", ".join(route["worlds"])]
	print("tat4d poly: ", last)
	set_mode(mode)
	opened.emit()


func set_mode(to: String) -> void:
	mode = to if ["overview", "inspect", "ride"].has(to) else "overview"
	if mode == "inspect" and rider != null:              # start side on to the longer way of the world
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for c: Vector3i in poly.map.def_of(rider.world).cells:
			lo = lo.min(Vector3(c))
			hi = hi.max(Vector3(c))
		_spin = 0.35 if hi.x - lo.x >= hi.z - lo.z else PI * 0.5 + 0.35
	_labelled = ""
	if _atlas != null:
		_atlas.visible = mode == "overview"
	for w: String in _worlds:
		(_worlds[w]["node"] as Node3D).visible = mode != "overview"
	if mode == "overview":
		_portal.rest()
		live_key = ""


func command(text: String) -> void:
	if text.begins_with("map:"):
		open_map(text.trim_prefix("map:"))
	elif text.begins_with("slow:"):
		source.slow = float(text.trim_prefix("slow:"))
	elif text == "pause":
		paused = true
	elif text == "go":
		paused = false
	elif text == "break":
		break_ahead(true)
	elif text == "mend":
		break_ahead(false)
		poly.residency.retry()
	else:
		set_mode(text)


## Make the files of the next world on the route fail to arrive (or mend them): to see a gate stay shut.
func break_ahead(on: bool) -> void:
	source.broken = {}
	if not on or rider == null:
		return
	var next := rider.next_crossing()
	if next.is_empty():
		return
	var def := poly.map.def_of(next["edge"]["to"])
	for k: String in def.files:
		source.broken[def.files[k]["full"]["path"]] = true


func leave() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("location.href = location.pathname")
		return
	var main := str(ProjectSettings.get_setting("application/run/main_scene", ""))
	if main != "" and main != scene_file_path:
		get_tree().change_scene_to_file(main)
	else:
		get_tree().quit()


func _process(delta: float) -> void:
	_clock += delta
	_since += delta
	var beat := _since >= 0.3
	if beat:
		_since = 0.0
	if OS.has_feature("web") and beat:
		var cmd: Variant = JavaScriptBridge.eval("(function(){var c = window.tat4d_poly_cmd || ''; window.tat4d_poly_cmd = ''; return c})()")
		if cmd is String and cmd != "":
			command(cmd)
	if is_open:
		if beat:
			poly.tick()
		_step(minf(delta, 0.1))
	_say()


func _step(delta: float) -> void:
	var m := poly.map
	var p := rider.pose()
	var k := T4DResidency.key(p["world"], p["cube"])
	if k != _here:
		_behind = _here
		_here = k
	poly.move_to(p["world"], p["cube"], m.cubes_ahead(route, rider.step, rider.s), _behind)
	_keep_worlds()
	if mode == "ride" and not paused and not rider.done() and poly.residency.level_of(_here) == T4DResidency.FULL:
		var gate := func(world: String, cube: Vector3i, _e: Dictionary) -> String: return poly.residency.why_shut(world, cube)
		for ev: Dictionary in rider.advance(speed * delta, gate):
			if ev.has("crossed"):
				var e: Dictionary = ev["crossed"]
				_look = (ev["map"] as Transform3D).basis * _look
				handovers += 1
				last = "Crossing %d: out of %s through %s, into %s. The camera was handed over; what the port showed is now around you." % [
					handovers, e["from"], m.address(e["from"], e["from_port"]).text(), m.address(e["to"], e["to_port"]).text()]
				print("tat4d poly: ", last)
				_keep_worlds()
		if rider.done():
			last = "Arrived at %s after %d m and %d crossings." % [m.farthest_port(m.address(m.entries[0]["world"], m.entries[0]["port"])).text(), roundi(rider.travelled), rider.crossings]
			print("tat4d poly: ", last)
	_aim(delta)
	_label_now()


## Build the world the rider is in and the one beyond the next port on its route; let any other go.
func _keep_worlds() -> void:
	var want := [rider.world]
	var next := rider.next_crossing()
	if not next.is_empty():
		want.append(next["edge"]["to"])
	for w: String in _worlds.keys():
		if not want.has(w):
			_drop_world(w)
	for w: String in want:
		if not _worlds.has(w):
			var used := {}
			for o: String in _worlds:
				used[_worlds[o]["slot"]] = true
			var slot := 0
			while used.has(slot):
				slot += 1
			var built := _build_world(w, true)
			(built["node"] as Node3D).position = Vector3(0, slot * SLOT, 0)
			(built["node"] as Node3D).visible = mode != "overview"
			built["slot"] = slot
			_worlds[w] = built
			add_child(built["node"])
			_fill(w)


func _drop_world(w: String) -> void:
	(_worlds[w]["node"] as Node3D).queue_free()
	_worlds.erase(w)
	for id: String in _stills.keys():
		if not is_instance_valid(_stills[id]) or id.begins_with(w + "/"):
			_stills.erase(id)


func _on_cube_changed(key: String) -> void:
	var w := key.get_slice("|", 0)
	if _worlds.has(w):
		_fill(w)
	_labelled = ""


func _state(key: String) -> String:
	var s := poly.residency.state_of(key)
	if s.begins_with("failed"):
		return "failed"
	if s == "loading" or s.begins_with("waiting"):
		return "loading" if poly.residency.level_of(key) == T4DResidency.SHELL else "preview"
	return s if STATE_COLOURS.has(s) else "shell"


## Colour a world's cubes by what is here of each, and put in the things of the cubes that have arrived.
func _fill(w: String) -> void:
	var built: Dictionary = _worlds[w]
	var def := poly.map.def_of(w)
	var shell: MultiMesh = (built["shell"] as MultiMeshInstance3D).multimesh
	var things := {"box": [], "pillar": [], "ball": []}
	for i in range(def.cells.size()):
		var key := T4DResidency.key(w, def.cells[i])
		shell.set_instance_color(i, STATE_COLOURS[_state(key)])
		if poly.residency.resident.has(key):
			for it: Dictionary in poly.residency.resident[key]["items"]:
				things[it["type"]].append([Transform3D(Basis.from_scale(it["size"]), Vector3(def.cells[i]) * def.pitch + (it["at"] as Vector3)), it["color"]])
	for type: String in things:
		var mm: MultiMesh = (built["items"][type] as MultiMeshInstance3D).multimesh
		mm.instance_count = things[type].size()
		for n in range(things[type].size()):
			mm.set_instance_transform(n, things[type][n][0])
			mm.set_instance_color(n, things[type][n][1])


func _mat(kind: String) -> Material:
	if not _mats.has(kind):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		if kind == "glass":
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		elif kind == "line":
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		else:
			m.roughness = 1.0
		_mats[kind] = m
	return _mats[kind]


func _multi(mesh: Mesh, kind: String, count: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = _mat(kind)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


static func _strip(st: SurfaceTool, a: Vector3, b: Vector3, side: Vector3, colour: Color) -> void:
	st.set_color(colour)
	for v: Vector3 in [a - side, a + side, b + side, a - side, b + side, b - side]:
		st.add_vertex(v)


## One world, around its own origin: its cubes as glass, their floors and edges, its rails, and a frame round every
## port. Seven things to draw however many cubes it has; three more once things have arrived to stand in it.
func _build_world(w: String, with_things: bool) -> Dictionary:
	var m := poly.map
	var def := m.def_of(w)
	var node := Node3D.new()
	node.name = w
	var glass := BoxMesh.new()
	glass.size = Vector3.ONE * (def.pitch - 0.06)
	var shell := _multi(glass, "glass", def.cells.size())
	var slab := BoxMesh.new()
	slab.size = Vector3(def.pitch - 0.4, 0.08, def.pitch - 0.4)
	var floors := _multi(slab, "solid", def.cells.size())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_LINES)
	for i in range(def.cells.size()):
		var c := Vector3(def.cells[i]) * def.pitch
		shell.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, c + Vector3.ONE * def.pitch * 0.5))
		shell.multimesh.set_instance_color(i, STATE_COLOURS["shell"])
		floors.multimesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, c + Vector3(def.pitch * 0.5, 0.04, def.pitch * 0.5)))
		floors.multimesh.set_instance_color(i, Color(0.78, 0.78, 0.74) if (def.cells[i].x + def.cells[i].y + def.cells[i].z) % 2 == 0 else Color(0.70, 0.71, 0.68))
		st.set_color(Color(0.22, 0.24, 0.30))
		for axis in range(3):
			for corner in range(4):
				var a := Vector3.ZERO
				a[(axis + 1) % 3] = def.pitch * (corner & 1)
				a[(axis + 2) % 3] = def.pitch * (corner >> 1)
				var b := a
				b[axis] = def.pitch
				st.add_vertex(c + a)
				st.add_vertex(c + b)
	var edges := MeshInstance3D.new()
	edges.mesh = st.commit()
	edges.material_override = _mat("line")
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for rid: String in def.rails:
		var r: Dictionary = def.rails[rid]
		var colour := Color(0.85, 0.25, 0.55) if r["one_way"] else Color(0.15, 0.20, 0.55)
		var was: Vector3 = def.on_rail(rid, 0.0)["pos"]
		for n in range(1, 13):
			var at: Dictionary = def.on_rail(rid, r["length"] * n / 12.0)
			var dir: Vector3 = at["dir"]
			var side := dir.cross(Vector3.UP)
			if side.length() < 0.1:
				side = dir.cross(Vector3.RIGHT)
			side = side.normalized() * 0.12
			_strip(st, was, at["pos"], side, colour)
			_strip(st, was, at["pos"], side.cross(dir).normalized() * 0.12, colour)
			was = at["pos"]
	var rails := MeshInstance3D.new()
	rails.mesh = st.commit()
	rails.material_override = _mat("line")
	var bar := BoxMesh.new()
	var frames := _multi(bar, "line", def.ports.size() * 4)
	var ports: Array = def.ports.keys()
	ports.sort()
	for i in range(ports.size()):
		var s := def.socket_of(ports[i])
		var flow: String = def.ports[ports[i]]["flow"]
		var led := not m.edge(w, ports[i]).is_empty() or m.why_capped(w, ports[i]) == ""
		for side in range(4):
			var along := side < 2
			var off := (s.size.y if along else s.size.x) * 0.5 * (1.0 if side % 2 == 0 else -1.0)
			var t := s.frame * Transform3D(Basis.from_scale(Vector3(s.size.x + 0.3, 0.3, 0.3) if along else Vector3(0.3, s.size.y + 0.3, 0.3)), Vector3(0, off, 0) if along else Vector3(off, 0, 0))
			frames.multimesh.set_instance_transform(i * 4 + side, t)
			frames.multimesh.set_instance_color(i * 4 + side, FLOW_COLOURS[flow] if led else FLOW_COLOURS["capped"])
	for n: Node in [floors, edges, rails, frames, shell]:
		node.add_child(n)
	var items := {}
	if with_things:
		var pillar := CylinderMesh.new()
		pillar.top_radius = 0.5
		pillar.bottom_radius = 0.5
		pillar.height = 1.0
		pillar.radial_segments = 12
		pillar.rings = 1
		var ball := SphereMesh.new()
		ball.radius = 0.5
		ball.height = 1.0
		ball.radial_segments = 12
		ball.rings = 6
		var meshes := {"box": BoxMesh.new(), "pillar": pillar, "ball": ball}
		for type: String in meshes:
			items[type] = _multi(meshes[type], "solid", 0)
			node.add_child(items[type])
	return {"node": node, "slot": -1, "shell": shell, "items": items}


## The whole map as it fits together: every world placed where the map says, and a name over each.
func _build_atlas() -> void:
	var m := poly.map
	_atlas = Node3D.new()
	_atlas.name = "atlas"
	add_child(_atlas)
	var worlds: Array = m.where.keys()
	worlds.sort()
	for i in range(worlds.size()):
		var w: String = worlds[i]
		var built := _build_world(w, false)
		var node: Node3D = built["node"]
		node.transform = T4DFit.placement(m.where[w])
		var def := m.def_of(w)
		var tint := Color.from_hsv(float(i) / worlds.size(), 0.55, 0.95, 0.22)
		var middle := Vector3.ZERO
		for c in range(def.cells.size()):
			(built["shell"] as MultiMeshInstance3D).multimesh.set_instance_color(c, tint)
			middle += (Vector3(def.cells[c]) + Vector3.ONE * 0.5) * def.pitch / def.cells.size()
		_atlas.add_child(node)
		_atlas.add_child(_label(node.transform * (middle + Vector3.UP * def.pitch * 0.62), "%s\n(%s)" % [w, def.id], 28, Color(tint, 1.0).darkened(0.55)))
	for k: String in m.edges:
		var e: Dictionary = m.edges[k]
		var at: Vector3 = T4DFit.placement(m.where[e["from"]]) * m.def_of(e["from"]).nodes[e["from_port"]]["pos"]
		var back := m.edge(e["to"], e["to_port"])
		if back.is_empty() or e["from"] < e["to"]:
			_atlas.add_child(_label(at + Vector3.UP * 3.0, "%s/%s %s %s/%s%s" % [e["from"], e["from_port"], "one way to" if back.is_empty() else "both ways", e["to"], e["to_port"], " (by hand)" if e["kind"] == "link" else ""], 15, INK))
	_atlas.visible = mode == "overview"


func _label(at: Vector3, text: String, size: int, colour: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.position = at
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0011
	l.font_size = size
	l.outline_size = 10
	l.modulate = colour
	l.outline_modulate = Color(1, 1, 1, 0.92)
	l.render_priority = 2
	return l


func _clear_labels() -> void:
	if _labels != null:
		_labels.queue_free()
	_labels = null
	_labelled = ""


## Addresses, written on the world the rider is in: every part of it when inspecting, the cube it is in when riding.
func _label_now() -> void:
	if mode == "overview" or not _worlds.has(rider.world):
		_clear_labels()
		return
	var m := poly.map
	var w := rider.world
	var p := rider.pose()
	var want := "%s %s %s" % [mode, w, "" if mode == "inspect" else str(p["cube"])]
	if want == _labelled:
		return
	_clear_labels()
	_labelled = want
	_labels = Node3D.new()
	(_worlds[w]["node"] as Node3D).add_child(_labels)
	var def := m.def_of(w)
	for c: Vector3i in def.cells:
		if mode == "inspect" or c == p["cube"]:
			var key := T4DResidency.key(w, c)
			var state := poly.residency.state_of(key)
			_labels.add_child(_label((Vector3(c) + Vector3(0.5, 0.86, 0.5)) * def.pitch, "%s\n%s" % [T4DPolyAddress.make(w, c).text(), "outline only" if state == "not wanted" else state.to_upper()], 20, INK))
	var ids: Array = def.nodes.keys()
	ids.sort()
	for id: String in ids:
		var n: Dictionary = def.nodes[id]
		if mode != "inspect" and not (n["cells"] as Array).has(p["cube"]):
			continue
		var text := def.address_of(id, w).text()         # without the universe: there is only one on the screen
		var colour := INK
		var lift := 1.2
		if n["kind"] == "port":
			var flow: String = def.ports[id]["flow"]
			var e := m.edge(w, id)
			var capped := m.why_capped(w, id)
			colour = FLOW_COLOURS["capped"].darkened(0.3) if capped != "" else FLOW_COLOURS[flow].darkened(0.35)
			lift = 3.2
			text += "\nport %s: %s" % [id, FLOW_WORDS[flow]]
			if capped != "":
				text += "\ncapped: " + capped
			elif not e.is_empty():
				text += "\nto " + m.def_of(e["to"]).address_of(e["to_port"], e["to"]).text()
			else:
				text += "\n(things arrive here)"
		elif n["kind"] == "seam":
			text += "\nseam"
			colour = Color(0.15, 0.20, 0.55)
		elif mode != "inspect":
			continue
		_labels.add_child(_label((n["pos"] as Vector3) + Vector3.UP * lift, text, 18 if n["kind"] == "port" else 13, colour))


func _aim(delta: float) -> void:
	var m := poly.map
	if mode == "overview":
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for w: String in m.where:
			var def := m.def_of(w)
			for c: Vector3i in def.cells:
				var mid: Vector3 = T4DFit.placement(m.where[w]) * ((Vector3(c) + Vector3.ONE * 0.5) * def.pitch)
				lo = lo.min(mid - Vector3.ONE * def.pitch * 0.5)
				hi = hi.max(mid + Vector3.ONE * def.pitch * 0.5)
		_spin += delta * 0.05
		var size := (hi - lo).length()
		var eye := (lo + hi) * 0.5 + Basis(Vector3.UP, _spin) * Vector3(0, 0.85, 0.75).normalized() * size * 0.95
		cam.far = size * 4.0
		cam.look_at_from_position(eye, (lo + hi) * 0.5)
		return
	if not _worlds.has(rider.world):
		return
	var here: Transform3D = (_worlds[rider.world]["node"] as Node3D).global_transform
	var p := rider.pose()
	cam.far = 600.0
	if mode == "inspect":
		var def := m.def_of(rider.world)
		var mid := Vector3.ZERO
		for c: Vector3i in def.cells:
			mid += (Vector3(c) + Vector3.ONE * 0.5) * def.pitch / def.cells.size()
		var reach := 0.0
		for c: Vector3i in def.cells:
			reach = maxf(reach, ((Vector3(c) + Vector3.ONE * 0.5) * def.pitch).distance_to(mid) + def.pitch * 0.87)
		_spin += delta * 0.05
		cam.look_at_from_position(here * (mid + Basis(Vector3.UP, _spin) * Vector3(0, 0.62, 0.78) * reach * 2.1), here * mid)
		_portal.rest()
		live_key = ""
		return
	var dir: Vector3 = p["dir"]
	var turned := _look.lerp(dir, clampf(delta * 3.0, 0.0, 1.0))
	_look = turned.normalized() if _look != Vector3.ZERO and turned.length() > 0.05 else dir
	var eye := here * ((p["pos"] as Vector3) + Vector3.UP * EYE)
	cam.look_at_from_position(eye, eye + _look, Vector3.UP if absf(_look.y) < 0.95 else Vector3.BACK)
	_show_beyond()


## The port ahead shows the world beyond it: the one live view. Any other port that leads somewhere is a plain surface.
func _show_beyond() -> void:
	var m := poly.map
	var next := rider.next_crossing()
	var showing := ""
	if not next.is_empty() and next["metres"] <= LIVE_WITHIN and _worlds.has(next["edge"]["to"]):
		var e: Dictionary = next["edge"]
		var from: Transform3D = (_worlds[e["from"]]["node"] as Node3D).global_transform
		var to: Transform3D = (_worlds[e["to"]]["node"] as Node3D).global_transform
		var s := m.def_of(e["from"]).socket_of(e["from_port"])
		var map := to * m.map_of(e) * from.affine_inverse()
		if T4DPortalView.is_through(cam.global_transform, from * s.frame):       # (the last centimetres: too near for a picture)
			cam.global_transform = map * cam.global_transform
			_portal.rest()
		elif T4DPortalView.in_sight(cam, from * s.frame, s.size):
			_portal.show_through(cam, from * s.frame, s.size, map, _env, 0.5)
		else:
			_portal.rest()                               # round a bend: nothing to draw until it comes into the picture
		showing = e["id"]
	else:
		_portal.rest()
	if showing != live_key:
		live_key = showing
		if showing != "":
			last = "The port ahead (%s) now shows %s, live, before you are in it." % [m.address(next["edge"]["from"], next["edge"]["from_port"]).text(), next["edge"]["to"]]
			print("tat4d poly: ", last)
	var w := rider.world
	var def := m.def_of(w)
	for port: String in def.ports:
		var e2 := m.edge(w, port)
		if e2.is_empty():
			continue
		var id: String = e2["id"]
		if not _stills.has(id):
			var s2 := def.socket_of(port)
			var still := T4DPortalView.still(s2.size, STATE_COLOURS["preview"].lightened(0.2))
			still.transform = T4DPortalView.facing_in(s2.frame)
			(_worlds[w]["node"] as Node3D).add_child(still)
			_stills[id] = still
		(_stills[id] as MeshInstance3D).visible = id != live_key


func _build_looking() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.9, 0.6, 0)
	add_child(sun)
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = SKY
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color.WHITE
	_env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	cam = Camera3D.new()
	cam.fov = 80.0
	cam.position = Vector3(0, 40, 80)
	add_child(cam)
	cam.make_current()
	var over := CanvasLayer.new()
	add_child(over)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var paper := StyleBoxFlat.new()
	paper.bg_color = PAPER
	paper.set_corner_radius_all(14)
	paper.set_content_margin_all(16)
	panel.add_theme_stylebox_override("panel", paper)
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE, Control.PRESET_MODE_MINSIZE, 12)
	over.add_child(panel)
	readout = Label.new()
	readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	readout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	readout.add_theme_color_override("font_color", INK)
	readout.add_theme_font_size_override("font_size", 24)
	panel.add_child(readout)
	var row := HFlowContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE, Control.PRESET_MODE_MINSIZE, 12)
	row.grow_vertical = Control.GROW_DIRECTION_BEGIN
	row.alignment = FlowContainer.ALIGNMENT_CENTER
	over.add_child(row)
	for b: Array in [["overview", "Whole map", func() -> void: set_mode("overview")], ["inspect", "One world", func() -> void: set_mode("inspect")], ["ride", "Ride", func() -> void: set_mode("ride")],
			["pause", "Pause", func() -> void: paused = not paused], ["map", "Map", func() -> void: open_map(MAP_IDS[(MAP_IDS.find(map_id) + 1) % MAP_IDS.size()])],
			["slow", "Link", func() -> void: source.slow = 0.0 if source.slow > 0.0 else 1.5], ["back", "< Back", leave]]:
		var btn := Button.new()
		btn.text = b[1]
		btn.custom_minimum_size = Vector2(150, 84)
		btn.add_theme_font_size_override("font_size", 26)
		btn.pressed.connect(b[2])
		row.add_child(btn)
		buttons[b[0]] = btn


## What is being drawn, as the engine counts it (zero when nothing is drawn at all, as in a headless run).
func weight() -> Dictionary:
	return {
		"draw_calls": int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"objects": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"primitives": int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"fps": int(Performance.get_monitor(Performance.TIME_FPS)),
	}


## Everything the readout says, as a table too (the page can read it on the web: window.tat4d_poly).
func status() -> Dictionary:
	var out := {"open": is_open, "problem": problem, "map": map_id, "mode": mode, "paused": paused, "last": last, "packs": source.base, "live": live_key, "handovers": handovers,
		"asked": source.asked, "bytes_in": source.bytes_in, "slow": source.slow, "weight": weight()}
	if not is_open:
		return out
	var p := rider.pose()
	var res := poly.residency
	var kept := {}
	for k: String in res.wanted:
		kept[k] = res.state_of(k)
	var next := rider.next_crossing()
	out.merge({"world": rider.world, "cube": T4DPolyAddress.make(p["world"], p["cube"], "", Vector2i.ZERO, poly.map.universe).text(), "travelled": snappedf(rider.travelled, 0.1), "length": snappedf(route["length"], 0.1),
		"crossings": rider.crossings, "done": rider.done(), "waiting": rider.waiting, "kept": kept, "stats": res.stats, "cache_bytes": res.cache_bytes(),
		"worlds_built": _worlds.keys(), "route": route["worlds"],
		"next": {} if next.is_empty() else {"from": poly.map.address(next["edge"]["from"], next["edge"]["from_port"]).text(), "to": poly.map.address(next["edge"]["to"], next["edge"]["to_port"]).text(), "metres": snappedf(next["metres"], 0.1)}})
	return out


func _say() -> void:
	var s := status()
	var lines := ["t@4D polycube demo. Map: %s. Pack: %s" % [map_id, source.base]]
	if is_open:
		var m := poly.map
		lines.append("%s. You are in world %s, cube %s." % [{"overview": "WHOLE MAP: %d worlds fitted, %d one-way joins" % [m.where.size(), m.edges.size()], "inspect": "ONE WORLD, every part with its address", "ride": "RIDE" + (" (paused)" if paused else "")}[mode], s["world"], s["cube"]])
		lines.append("Ridden %d of %d m; %d crossings.%s" % [roundi(s["travelled"]), roundi(s["length"]), s["crossings"], " HELD at a gate: the cube beyond is %s." % s["waiting"] if s["waiting"] != "" else ""])
		if not (s["next"] as Dictionary).is_empty():
			lines.append("Next port: %s to %s, in %d m.%s" % [s["next"]["from"], s["next"]["to"], roundi(s["next"]["metres"]), " It shows the next world live." if live_key != "" else ""])
		var kept: PackedStringArray = []
		for k: String in s["kept"]:
			kept.append("%s %s" % [k.replace("|", ":"), s["kept"][k]])
		lines.append("Cubes kept (%d): %s." % [kept.size(), ", ".join(kept)])
		lines.append("Fetched %d files, %d bytes; %d more from the cache; %d failed. Link: %s." % [s["asked"], s["bytes_in"], s["stats"]["cache_hits"], s["stats"]["failed"], "slow (%.1f s a file)" % source.slow if source.slow > 0.0 else "as it comes"])
	var wt: Dictionary = s["weight"]
	lines.append("Drawn: %d draw calls, %d objects, %d nodes, %d fps." % [wt["draw_calls"], wt["objects"], wt["nodes"], wt["fps"]])
	lines.append(last)
	readout.text = "\n".join(lines)
	if buttons.has("map"):
		(buttons["map"] as Button).text = "Map: %s" % map_id
		(buttons["slow"] as Button).text = "Link: slow" if source.slow > 0.0 else "Link: quick"
		(buttons["pause"] as Button).text = "Go on" if paused else "Pause"
	var now := JSON.stringify([s.get("cube", ""), s.get("crossings", 0), s["mode"], s["last"], s.get("kept", {}), s["live"], s["open"], int(_clock * 2.0)])
	if now != _told and OS.has_feature("web"):
		JavaScriptBridge.eval("window.tat4d_poly = %s" % JSON.stringify(s))
	_told = now
