class_name RockFactory
extends RefCounted

## Very-low-poly rocks. The mesh never grows new detail during a variation: a handful of points is
## fractured in place, nudged once, then hulled. Grain and cracks belong in rock.gdshader.

const ROLES := ["wall_stone", "cap_stone", "stepping_stone", "boulder", "cobble", "scree", "ledge", "outcrop"]
const DATA_PATH := "res://data/rocks.json"
static var _cache := {}
static var _archetypes := {}
static var _rock_shader: Shader

static func archetypes() -> Dictionary:
	if _archetypes.is_empty() and FileAccess.file_exists(DATA_PATH):
		var parsed = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
		if parsed is Dictionary:
			_archetypes = parsed
	return _archetypes

static func archetype(role: String) -> Dictionary:
	var key := "weathered_boulder" if role == "boulder" else role
	var data: Dictionary = archetypes().get(key, archetypes().get("weathered_boulder", {})).duplicate(true)
	return data

static func make(spec: Dictionary) -> ArrayMesh:
	var role := str(spec.get("role", "boulder"))
	var data := archetype(role)
	data["role"] = role
	for k in spec:
		if k != "role" and k != "at" and k != "yaw": data[k] = spec[k]
	var size: Vector3 = spec.get("size", Vector3.ONE)
	var seed := int(spec.get("seed", 1))
	var qsize := (size / 0.03).round() * 0.03
	qsize = qsize.max(Vector3(0.03, 0.03, 0.03))
	var horizontal_min := minf(qsize.x, qsize.z)
	if role in ["wall_stone", "cap_stone", "stepping_stone"]:
		qsize.y = maxf(qsize.y, horizontal_min * 0.4)
	elif role in ["ledge", "outcrop"]:
		qsize.y = maxf(qsize.y, horizontal_min * 0.25)
	var key := BakeCache.key(["rock_factory_v4", role, qsize, seed, data])
	if _cache.has(key): return _cache[key]
	var baked = BakeCache.fetch(key)
	if baked != null:
		_cache[key] = baked
		return baked

	var max_triangles := int(data.get("max_triangles", 48))
	var points: Array = _build_points(data, qsize, seed, max_triangles)
	var mesh := _hull_mesh(points, Color.WHITE)
	var triangles := _triangle_count(mesh)
	# The cap is a contract, not a guideline. Reduce the point set if an unusual archetype edit breaks it.
	while triangles > max_triangles and points.size() > 8:
		points = points.slice(0, points.size() - 1)
		mesh = _hull_mesh(points, Color.WHITE)
		triangles = _triangle_count(mesh)
	if triangles > max_triangles:
		push_error("RockFactory: %s produced %d triangles; cap is %d" % [role, triangles, max_triangles])
	_cache[key] = mesh
	BakeCache.store(key, mesh)
	return mesh


static func material(tint: Color) -> ShaderMaterial:
	if _rock_shader == null: _rock_shader = load("res://shaders/rock.gdshader")
	var m := ShaderMaterial.new()
	m.shader = _rock_shader
	m.set_shader_parameter("tint", tint)
	return m


## Whether a node is one of these stones (its material came from material()).
static func is_stone(mi: MeshInstance3D) -> bool:
	var m := mi.material_override as ShaderMaterial
	return m != null and _rock_shader != null and m.shader == _rock_shader and mi.mesh != null


static var _merged_material: ShaderMaterial


## The one material every merged mesh of stones shares (see merge).
static func merged_material() -> ShaderMaterial:
	if _merged_material == null:
		_merged_material = ShaderMaterial.new()
		_merged_material.shader = load("res://shaders/rock_merged.gdshader")
		_merged_material.set_shader_parameter("tint", Color.WHITE)
	return _merged_material


## Stones that never move, as one mesh. Each stone has a material of its own (its tint), so merging by material
## (GardenProps.bake_static) made a mesh of every stone: a field wall was a draw for every stone and another for every
## outline. Here each vertex carries its stone's tint instead (rock_merged.gdshader reads it), and a wall is one draw
## that looks as it did. (Grain and lichen go by the node's origin, which bake_static had already made the group's.)
## `inv` takes world space to the space of the node the mesh will hang from.
static func merge(stones: Array, inv: Transform3D) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var tints := PackedFloat32Array()              # CUSTOM0: the stone's tint, three floats a vertex
	for mi: MeshInstance3D in stones:
		var xf: Transform3D = inv * mi.global_transform
		var turn := xf.basis.inverse().transposed()
		# (as written, not made linear: the Compatibility renderer, the only one this game uses, hands the shader a
		# source_color uniform unchanged, and a stone merged this way measures the same as one drawn alone)
		var tint: Color = (mi.material_override as ShaderMaterial).get_shader_parameter("tint")
		for surf in range(mi.mesh.get_surface_count()):
			var a := mi.mesh.surface_get_arrays(surf)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			var c = a[Mesh.ARRAY_COLOR]
			var index = a[Mesh.ARRAY_INDEX]
			var order: PackedInt32Array = index if index != null and not (index as PackedInt32Array).is_empty() else PackedInt32Array(range(v.size()))
			for i: int in order:
				vertices.append(xf * v[i])
				normals.append((turn * n[i]).normalized())
				colors.append((c as PackedColorArray)[i] if c != null and (c as PackedColorArray).size() == v.size() else Color.WHITE)
				tints.append(tint.r); tints.append(tint.g); tints.append(tint.b)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_CUSTOM0] = tints
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return mesh


static func triangle_count(role: String, seed := 1) -> int:
	var d := archetype(role)
	var aspect := _v3(d.get("aspect", [1.0, 1.0, 1.0]))
	return _triangle_count(make({"role": role, "size": aspect, "seed": seed}))


static func wall(from: Vector3, to: Vector3, height: float, seed: int) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var length := from.distance_to(to)
	var dir := (to - from).normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var x := 0.0
	var course := 0
	while x < length - 0.05:
		var h := minf(height * (0.38 + course * 0.09), height * 0.78)
		var slot := minf(rng.randf_range(0.65, 1.15), length - x)
		out.append({"role": "wall_stone", "size": Vector3(slot * 0.9, h * 0.9, rng.randf_range(0.28, 0.44)), "at": from + dir * (x + slot * 0.5) + Vector3(0, h * 0.5, 0), "yaw": rad_to_deg(atan2(-dir.z, dir.x)), "seed": rng.randi(), "course": course})
		x += slot * 0.94
		if x > length * (0.7 + course * 0.04):
			course += 1
			if course >= 4: break
	x = 0.0
	while x < length - 0.05:
		var slot := minf(rng.randf_range(0.75, 1.2), length - x)
		out.append({"role": "cap_stone", "size": Vector3(slot * 0.92, height * 0.18, rng.randf_range(0.42, 0.58)), "at": from + dir * (x + slot * 0.5) + Vector3(0, height * 0.86, 0), "yaw": rad_to_deg(atan2(-dir.z, dir.x)), "seed": rng.randi()})
		x += slot * 0.95
	return out


static func crossing(path_points: PackedVector3Array, width: float, seed := 1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in range(path_points.size()):
		out.append({"role": "stepping_stone", "size": Vector3(width * 0.72, width * 0.22, width * 0.56), "at": path_points[i], "seed": seed + i * 37})
	return out


static func scatter(area: AABB, density: float, role := "boulder", seed := 1) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in range(clampi(int(area.size.x * area.size.z * density), 0, 500)):
		var s := rng.randf_range(0.35, 1.0)
		out.append({"role": role, "size": Vector3(s, s * rng.randf_range(0.5, 0.78), s * rng.randf_range(0.7, 1.0)), "at": area.position + Vector3(rng.randf_range(0, area.size.x), 0, rng.randf_range(0, area.size.z)), "seed": rng.randi(), "sink": 0.16})
	return out


static func _build_points(data: Dictionary, size: Vector3, seed: int, max_triangles: int) -> Array:
	var count := clampi(int(data.get("hull_points", 12)), 10, 14)
	if max_triangles <= 16: count = 10
	var aspect := _v3(data.get("aspect", [1.0, 1.0, 1.0]))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var points: Array[Vector3] = []
	# Fibonacci sphere: even coverage keeps boulders chunky instead of making a pyramid from clustered points.
	const GOLDEN_ANGLE := 2.399963229728653
	for i in range(count):
		var y := 1.0 - 2.0 * (float(i) + 0.5) / float(count)
		var radius := sqrt(maxf(0.0, 1.0 - y * y))
		var a := GOLDEN_ANGLE * i + rng.randf_range(-0.10, 0.10)
		var jitter := rng.randf_range(0.95, 1.05)
		points.append(Vector3(cos(a) * radius * aspect.x, y * aspect.y, sin(a) * radius * aspect.z) * jitter)
	# 1. Structural fracture planes: project beyond-plane vertices, never add geometry.
	var planes := clampi(int(data.get("fracture_planes", 4)), 3, 6)
	var role := str(data.get("role", ""))
	for p in range(planes):
		var n := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.6, 0.6), rng.randf_range(-1, 1)).normalized()
		if role in ["wall_stone", "cap_stone"]: n.y = rng.randf_range(-0.12, 0.12)
		elif role == "stepping_stone": n = Vector3(rng.randf_range(-0.3, 0.3), 1, rng.randf_range(-0.3, 0.3)).normalized()
		elif role in ["ledge", "outcrop"]: n.y = rng.randf_range(-0.16, 0.28)
		# Only the outer 10–25% may be projected: broad fracture facets, never shards.
		# depth measured along this plane's own direction (the ellipsoid's reach that way), so a cut takes 10-25%
		var reach := Vector3(n.x * aspect.x, n.y * aspect.y, n.z * aspect.z).length()
		var d := rng.randf_range(0.75, 0.9) * reach
		for i in points.size():
			var over := points[i].dot(n) - d
			if over > 0.0: points[i] -= n * over
	# 2. One broad coherent nudge, capped by the archetype's displacement budget.
	var displacement := minf(minf(float(data.get("deformation", 0.05)), float(data.get("max_displacement", 0.08))), 0.08)
	for i in points.size():
		var p := points[i]
		var broad := Vector3(sin(p.x * 1.7 + seed), cos(p.z * 1.3 + seed * 0.7), sin((p.x + p.z) * 1.1 + seed * 0.31))
		var nudge := broad * (displacement * 0.45)
		points[i] = (p + nudge).clamp(-aspect * 1.08, aspect * 1.08)
	# 3. Weathering: at most three sharp crown points are pulled inward, no new triangles.
	var weathering := clampf(float(data.get("weathering", 0.2)), 0.0, 0.35)
	for i in range(mini(3, points.size())):
		var index := (seed + i * 5) % points.size()
		points[index] = points[index].lerp(Vector3.ZERO, weathering * 0.08)
	# `size` is the box the rock fills: the aspect shaped the cuts; scale the result back into that box
	return points.map(func(p: Vector3) -> Vector3: return Vector3(p.x / aspect.x * size.x * 0.5, p.y / aspect.y * size.y * 0.5, p.z / aspect.z * size.z * 0.5))


static func _hull_mesh(points: Array, tint: Color) -> ArrayMesh:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var eps := 0.00001
	var hull_centre := Vector3.ZERO
	for point in points: hull_centre += point
	hull_centre /= maxf(points.size(), 1)
	for a in range(points.size()):
		for b in range(a + 1, points.size()):
			for c in range(b + 1, points.size()):
				var normal: Vector3 = (points[b] - points[a]).cross(points[c] - points[a])
				if normal.length_squared() < eps: continue
				# Reject slivers before they can become a visible facet. The point budget remains unchanged.
				var extent: float = points[a].distance_to(points[b]) + points[b].distance_to(points[c]) + points[c].distance_to(points[a])
				if normal.length() < extent * extent * 0.012: continue
				var side := 0
				var valid := true
				for j in points.size():
					if j == a or j == b or j == c: continue
					var s := signf(normal.dot(points[j] - points[a]))
					if absf(s) < 0.001: continue
					if side == 0: side = int(s)
					elif int(s) != side:
						valid = false
						break
				if not valid or side == 0: continue
				var va: Vector3 = points[a]
				var vb: Vector3 = points[c] if side > 0 else points[b]
				var vc: Vector3 = points[b] if side > 0 else points[c]
				var face_normal: Vector3 = (vb - va).cross(vc - va).normalized()
				var face_centre := (va + vb + vc) / 3.0
				if face_normal.dot(face_centre - hull_centre) <= 0.0:
					var swap := vb
					vb = vc
					vc = swap
					face_normal = (vb - va).cross(vc - va).normalized()
				assert(face_normal.dot(face_centre - hull_centre) > 0.0)
				var base := vertices.size()
				# Godot's front faces wind clockwise seen from outside: (va, vc, vb) with the outward normal
				vertices.append(va); vertices.append(vc); vertices.append(vb)
				normals.append(face_normal); normals.append(face_normal); normals.append(face_normal)
				colors.append(tint); colors.append(tint); colors.append(tint)
	var arrays := []; arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Geometry is returned standing on the ground; callers apply sink/placement in world space.
	var bottom := mesh.get_aabb().position.y
	if absf(bottom) > 0.0001:
		var adjusted := PackedVector3Array()
		for vertex in vertices: adjusted.append(vertex - Vector3(0, bottom, 0))
		arrays[Mesh.ARRAY_VERTEX] = adjusted
		mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


static func _triangle_count(mesh: ArrayMesh) -> int:
	if mesh == null or mesh.get_surface_count() == 0: return 0
	return mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() / 3


static func _v3(value: Variant) -> Vector3:
	if value is Vector3: return value
	return Vector3(float(value[0]), float(value[1]), float(value[2]))
