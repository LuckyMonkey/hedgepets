extends SceneTree

## What is in each world, and what the renderer is asked to draw: the garden, its 1:16 neighbourhood (the skybox), the
## woods, and the 1:16 land beyond them. Two kinds of numbers:
##  - a census of the scene tree (visible geometry nodes, mesh surfaces, MultiMesh instances, triangles, and the
##    groups of nodes that repeat one mesh + material: the candidates for merging). No display needed:
##      HEDGEPETS_FRESH=1 godot --headless --audio-driver Dummy --path . --script tools/perf/sky_mesh_census.gd
##  - with a real renderer (a window, or Xvfb + llvmpipe), per fixed camera pose: draw calls and primitives of the
##    place's viewport and of its skybox viewport, the median frame time standing still and while turning, and how
##    many frames the skybox was redrawn. Software frame times only compare one build with another on the same box.
##      xvfb-run ... godot --audio-driver Dummy --rendering-driver opengl3 --resolution 540x960 --disable-vsync \
##        --fixed-fps 60 --path . --script tools/perf/sky_mesh_census.gd
## CENSUS_OUT=file.json   CENSUS_SHOTS=dir (a PNG per pose, plus frames taken in the middle of a turn)
## CENSUS_PLACES=garden,woods   CENSUS_FRAMES=60   CENSUS_GROUPS=25 (how many repeat groups to print)
const SEED := 20261014

var _real := false
var _frames_n := 60
var _shots := ""
var _out := {}
var _tris := {}


func _init() -> void:
	call_deferred("_run")


func _frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _mesh_tris(m: Mesh) -> int:
	if m == null:
		return 0
	var id := m.get_instance_id()
	if not _tris.has(id):
		var t := 0
		for s in range(m.get_surface_count()):
			var a := m.surface_get_arrays(s)
			var idx = a[Mesh.ARRAY_INDEX]
			var verts = a[Mesh.ARRAY_VERTEX]
			if idx != null and not (idx as PackedInt32Array).is_empty():
				t += (idx as PackedInt32Array).size() / 3
			elif verts != null:
				t += (verts as PackedVector3Array).size() / 3
		_tris[id] = t
	return _tris[id]


func _mat_name(m: Material) -> String:
	if m == null:
		return "-"
	if m is ShaderMaterial and (m as ShaderMaterial).shader != null:
		return (m as ShaderMaterial).shader.resource_path.get_file()
	if m is BaseMaterial3D:
		return "std#" + (m as BaseMaterial3D).albedo_color.to_html(false)
	return m.get_class()


## The named thing a node belongs to: its highest named ancestor under `top`, numbering dropped (Bush3 -> Bush).
func _owner(n: Node, top: Node) -> String:
	var best := ""
	var k: Node = n
	while k != null and k != top:
		var nm := str(k.name)
		if nm.begins_with("@") and nm.count("@") == 2 and not nm.get_slice("@", 1) in ["Node3D", "MeshInstance3D", "MultiMeshInstance3D"]:
			nm = nm.get_slice("@", 1)                 # (a second "Rock" is named "@Rock@1234")
		if not nm.begins_with("@"):
			best = nm
		k = k.get_parent()
	if best == "":
		return "(unnamed)"
	var cut := best.rstrip("0123456789-_")
	return cut if cut != "" else best


## Everything drawn in `vp`'s own world under `top`.
func _census(label: String, top: Node, vp: Viewport) -> Dictionary:
	var nodes := 0
	var mesh_nodes := 0
	var surfaces := 0
	var mm_nodes := 0
	var mm_instances := 0
	var tris := 0
	var groups := {}                                  # mesh + material -> [count, tris each, sample path, mesh class, material]
	var by_mat := {}                                  # material -> [count of MeshInstance3D, surfaces]
	var owners := {}                                  # the named thing under `top` -> [geometry nodes, triangles, {materials}]
	for g: Node in top.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		if not gi.is_visible_in_tree() or gi.get_viewport() != vp:
			continue
		var own := _owner(gi, top)
		if not owners.has(own):
			owners[own] = [0, 0, {}]
		if gi is MeshInstance3D:
			var mesh: Mesh = (gi as MeshInstance3D).mesh
			if mesh == null:
				continue
			nodes += 1
			owners[own][0] += 1
			owners[own][1] += _mesh_tris(mesh)
			mesh_nodes += 1
			surfaces += mesh.get_surface_count()
			var t := _mesh_tris(mesh)
			tris += t
			var mat: Material = gi.material_override
			if mat == null and mesh.get_surface_count() > 0:
				mat = (gi as MeshInstance3D).get_active_material(0)
			var key := "%d/%d" % [mesh.get_instance_id(), mat.get_instance_id() if mat != null else 0]
			if not groups.has(key):
				groups[key] = [0, t, str(top.get_path_to(gi)), mesh.get_class(), _mat_name(mat)]
			groups[key][0] += 1
			var mk := mat.get_instance_id() if mat != null else 0
			owners[own][2][_mat_name(mat)] = int(owners[own][2].get(_mat_name(mat), 0)) + 1
			if not by_mat.has(mk):
				by_mat[mk] = [0, _mat_name(mat), str(top.get_path_to(gi))]
			by_mat[mk][0] += 1
		elif gi is MultiMeshInstance3D and (gi as MultiMeshInstance3D).multimesh != null:
			var mm := (gi as MultiMeshInstance3D).multimesh
			nodes += 1
			mm_nodes += 1
			var n := mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count
			owners[own][0] += 1
			owners[own][1] += _mesh_tris(mm.mesh) * n
			owners[own][2]["multimesh"] = int(owners[own][2].get("multimesh", 0)) + 1
			mm_instances += n
			surfaces += mm.mesh.get_surface_count() if mm.mesh != null else 0
			tris += _mesh_tris(mm.mesh) * n
	var repeats: Array = []
	var repeat_nodes := 0
	for k in groups:
		if groups[k][0] >= 2:
			repeats.append(groups[k])
			repeat_nodes += groups[k][0]
	repeats.sort_custom(func(a, b): return a[0] > b[0])
	var mats: Array = by_mat.values()
	mats.sort_custom(func(a, b): return a[0] > b[0])
	var row := {"geometry_nodes": nodes, "mesh_nodes": mesh_nodes, "surfaces": surfaces, "multimesh_nodes": mm_nodes,
		"multimesh_instances": mm_instances, "triangles": tris, "materials": by_mat.size(),
		"repeat_groups": repeats.size(), "nodes_in_repeat_groups": repeat_nodes}
	print("CENSUS %-14s %s" % [label, JSON.stringify(row)])
	var top_n := int(OS.get_environment("CENSUS_GROUPS")) if OS.get_environment("CENSUS_GROUPS") != "" else 25
	for r: Array in repeats.slice(0, top_n):
		print("CENSUS %-14s   x%-4d %-12s %-28s tris %-6d %s" % [label, r[0], r[3], r[4], r[1], r[2]])
	for r: Array in mats.slice(0, top_n):
		if r[0] >= 3:
			print("CENSUS %-14s   material %-28s on %d mesh nodes, e.g. %s" % [label, r[1], r[0], r[2]])
	var names: Array = owners.keys()
	names.sort_custom(func(a, b): return owners[a][0] > owners[b][0])
	for k: String in names.slice(0, top_n):
		var kinds: Dictionary = owners[k][2]
		var kn: Array = kinds.keys()
		kn.sort_custom(func(a, b): return kinds[a] > kinds[b])
		var what := ""
		for m: String in kn.slice(0, 4):
			what += "%s x%d  " % [m, kinds[m]]
		print("CENSUS %-14s   owner %-26s nodes %-4d tris %-7d %s" % [label, k, owners[k][0], owners[k][1], what])
	row["top_repeats"] = repeats.slice(0, top_n)
	return row


func _info(vp: Viewport, kind: int) -> int:
	return RenderingServer.viewport_get_render_info(vp.get_viewport_rid(), RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, kind)


## Frame time, draw calls and primitives at the current pose: still, then while `turn` moves the camera each frame.
func _pose(label: String, vp: Viewport, sky: MiniatureSky, turn: Callable) -> Dictionary:
	if not _real:
		return {}
	await _frames(20)
	if _shots != "":
		root.get_texture().get_image().save_png(_shots.path_join(label + ".png"))
	var row := {}
	for phase in ["still", "turning"]:
		var us: Array = []
		var draws := 0
		var prims := 0
		var sky_draws := 0
		var sky_prims := 0
		var redraws0 := sky.redraws
		var last := Time.get_ticks_usec()
		for i in range(_frames_n):
			if phase == "turning":
				turn.call(i)
			await process_frame
			var now := Time.get_ticks_usec()
			us.append(float(now - last))
			last = now
			draws = maxi(draws, _info(vp, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
			prims = maxi(prims, _info(vp, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
			sky_draws = maxi(sky_draws, _info(sky.view, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME))
			sky_prims = maxi(sky_prims, _info(sky.view, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME))
			if phase == "turning" and _shots != "" and i == _frames_n / 2:
				root.get_texture().get_image().save_png(_shots.path_join(label + "_turning.png"))
		us.sort()
		row[phase] = {"p50_ms": snappedf(us[us.size() / 2] / 1000.0, 0.1), "p90_ms": snappedf(us[us.size() * 9 / 10] / 1000.0, 0.1),
			"draws": draws, "prims": prims, "sky_draws": sky_draws, "sky_prims": sky_prims, "sky_redraws": sky.redraws - redraws0}
		print("POSE %-18s %-8s %s" % [label, phase, JSON.stringify(row[phase])])
	return row


func _garden_view(g: Node, target: Vector3, yaw_deg: float, dist: float, elev_deg := 49.5) -> void:
	g._target = target
	g._goal_target = target
	g._yaw = deg_to_rad(yaw_deg)
	g._goal_yaw = g._yaw
	g._elev = deg_to_rad(elev_deg)
	g._goal_elev = g._elev
	g._distance = dist
	g._goal_distance = dist
	g._place_camera()


func _run() -> void:
	_real = DisplayServer.get_name() != "headless"
	_shots = OS.get_environment("CENSUS_SHOTS")
	if _shots != "":
		DirAccess.make_dir_recursive_absolute(_shots)
	if OS.get_environment("CENSUS_FRAMES") != "":
		_frames_n = int(OS.get_environment("CENSUS_FRAMES"))
	var places: PackedStringArray = (OS.get_environment("CENSUS_PLACES") if OS.get_environment("CENSUS_PLACES") != "" else "garden,woods").split(",")
	OS.set_environment("HEDGEPETS_FRESH", "1")
	OS.set_environment("HEDGEPETS_HOUR", "16.5")
	seed(SEED)
	Motion.speed = 0.0
	var g: Node = (load("res://garden.tscn") as PackedScene).instantiate()
	root.add_child(g)
	g.set_process_input(false)
	g.set_process_unhandled_input(false)
	while not g.is_built:
		await process_frame
	var quality := root.get_node_or_null("Quality")
	if quality != null:
		quality.enabled = false
	await _frames(45)
	_out["renderer"] = RenderingServer.get_video_adapter_name()
	_out["display"] = DisplayServer.get_name()
	_out["size"] = var_to_str(root.get_visible_rect().size)
	print("CENSUS renderer %s / %s / %s" % [_out["renderer"], _out["display"], _out["size"]])
	if places.has("garden"):
		var hood: MiniatureSky = g.neighborhood
		_out["garden"] = _census("garden", g, root)
		_out["neighbourhood"] = _census("neighbourhood", hood.view, hood.view)
		var poses := {"garden_overview": [Vector3(0, 0, -0.8), 0.0, 12.5], "garden_south": [Vector3(0.0, 0, 9.0), 180.0, 15.0],
			"garden_street": [Vector3(0.0, 0, 16.0), 180.0, 24.0], "garden_low_south": [Vector3(0.0, 0, 4.0), 180.0, 9.0, 12.0],
			"garden_low_west": [Vector3(0.0, 0, 0.0), 90.0, 12.0, 14.0]}
		for name: String in poses:
			var v: Array = poses[name]
			_garden_view(g, v[0], v[1], v[2], v[3] if v.size() > 3 else 49.5)
			_out[name] = await _pose(name, root, hood, func(_i: int) -> void:
				g._yaw += deg_to_rad(1.5)
				g._goal_yaw = g._yaw
				g._place_camera())
	if places.has("woods"):
		var woods: Node = g.woods
		woods.build_now()
		woods.enter()
		await _frames(90)
		woods.set_process_unhandled_input(false)
		var land: MiniatureSky = woods.land
		_out["woods"] = _census("woods", woods, root)
		_out["land"] = _census("land", land.view, land.view)
		var looks := {
			"trailhead": Vector3(1, 0, 0.6),
			"fork": Vector3(0.4, 0, -1),
			"ridge": Vector3(woods.VIEW_DIR.x, 0, woods.VIEW_DIR.y),
			"pines": Vector3(woods.PINES_VIEW.x, 0, woods.PINES_VIEW.y),
			"lookout": Vector3(woods.OAK_VIEW.x, 0, woods.OAK_VIEW.y),
		}
		for id: String in looks:
			var d: Vector3 = looks[id]
			woods._at = {"lookout": "oak"}.get(id, id)
			woods._yaw = woods._heading_of(d.normalized())
			woods._goal_yaw = woods._yaw
			woods._pitch = deg_to_rad(-9.0) if id == "lookout" else deg_to_rad(-6.0)
			woods._refresh_finds()
			woods._settle(Vector3.INF)
			await _frames(25)
			_out["woods_" + id] = await _pose("woods_" + id, root, land, func(_i: int) -> void:
				woods._yaw += deg_to_rad(1.5)
				woods._goal_yaw = woods._yaw)
	var path := OS.get_environment("CENSUS_OUT")
	if path != "":
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(JSON.stringify(_out, "  ") + "\n")
		f.close()
	print("CENSUS done")
	quit(0)
