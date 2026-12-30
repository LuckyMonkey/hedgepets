class_name T4DPlainCube
extends RefCounted

## How a cube of a walked map looks when nobody has anything better (T4DWalkWorld.dress): flat colours, and the track.
## The parts can be used one by one by a host that paints only some of it.

static var _mats := {}


static func material(c: Color) -> StandardMaterial3D:
	var k := c.to_html()
	if not _mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.roughness = 1.0
		_mats[k] = m
	return _mats[k]


static func paint(node: Node3D, info: Dictionary) -> void:
	var tint := Color.from_hsv(fposmod(hash((info["def"] as T4DPolyDef).id) * 0.137, 1.0), 0.22, 0.72)
	var p: float = info["pitch"]
	var even: bool = (info["cube"].x + info["cube"].z) % 2 == 0
	blocks(node, "Floor", [[Transform3D(Basis.IDENTITY, Vector3(p * 0.5, -0.05, p * 0.5)), Vector3(p, 0.1, p)]], tint.lightened(0.25 if even else 0.15))
	blocks(node, "Walls", walls(info), tint.darkened(0.15))
	track(node, info, Color("6b5138"))
	var by_look := {}
	for it: Dictionary in info["items"]:
		var k: String = it["type"] + (it["color"] as Color).to_html()
		by_look[k] = by_look.get(k, []) + [it]
	for k: String in by_look:
		for it: Dictionary in by_look[k]:
			var m := MeshInstance3D.new()
			var s: Vector3 = it["size"]
			match it["type"]:
				"pillar":
					m.mesh = CylinderMesh.new()
					m.mesh.top_radius = maxf(s.x, s.z) * 0.5
					m.mesh.bottom_radius = m.mesh.top_radius
					m.mesh.height = s.y
				"ball":
					m.mesh = SphereMesh.new()
					m.mesh.radius = maxf(s.x, maxf(s.y, s.z)) * 0.5
					m.mesh.height = m.mesh.radius * 2.0
				_:
					m.mesh = BoxMesh.new()
					m.mesh.size = s
			m.material_override = material(it["color"])
			m.position = it["at"]
			node.add_child(m)
	signs(node, info)


static func walls(info: Dictionary) -> Array:
	var out := []
	for face: String in ["px", "nx", "pz", "nz"]:
		for b: Array in T4DWalkWorld.wall_blocks(face, info):
			out.append(T4DWalkWorld.block_in_cube(face, b, info))
	return out


## Boxes of one colour, one thing to draw: [[where, size], ...] in the cube's node.
static func blocks(node: Node3D, name: String, list: Array, colour: Color) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.instance_count = list.size()
	for i in range(list.size()):
		mm.set_instance_transform(i, (list[i][0] as Transform3D).scaled_local(list[i][1]))
	var n := MultiMeshInstance3D.new()
	n.name = name
	n.multimesh = mm
	n.material_override = material(colour)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(n)
	return n


## Two rails and a sleeper every metre or so, along every rail of the cube.
static func track(node: Node3D, info: Dictionary, colour: Color) -> void:
	var def: T4DPolyDef = info["def"]
	var rails := []
	var sleepers := []
	for rid: String in info["rails"]:
		var long: float = def.rails[rid]["length"]
		var n := maxi(2, roundi(long / 1.2))
		var was := _on_floor(def, rid, 0.0, info)
		for i in range(1, n + 1):
			var now := _on_floor(def, rid, long * i / n, info)
			for side: float in [-0.5, 0.5]:
				var a := was * Vector3(side, 0, 0)
				var b := now * Vector3(side, 0, 0)
				rails.append([Transform3D(Basis.looking_at(b - a), (a + b) * 0.5 + Vector3(0, 0.1, 0)), Vector3(0.1, 0.08, a.distance_to(b) + 0.03)])
			sleepers.append([was.interpolate_with(now, 0.5) * Transform3D(Basis.IDENTITY, Vector3(0, 0.03, 0)), Vector3(1.6, 0.06, 0.26)])
			was = now
	blocks(node, "Rails", rails, colour.lightened(0.25))
	blocks(node, "Sleepers", sleepers, colour)


static func _on_floor(def: T4DPolyDef, rid: String, s: float, info: Dictionary) -> Transform3D:
	var at := def.on_rail(rid, s)
	var p: Vector3 = at["pos"] - (info["corner"] as Vector3)
	return Transform3D(Basis.looking_at(at["dir"]), Vector3(p.x, 0, p.z))


## A pad to stand on beside every station, and its name over it.
static func signs(node: Node3D, info: Dictionary, colour := Color("b89a6a")) -> void:
	var def: T4DPolyDef = info["def"]
	for id: String in info["stations"]:
		var n: Dictionary = def.nodes[id]
		var side: Vector3 = (n["dir"] as Vector3).cross(Vector3.UP).normalized()
		var at: Vector3 = (n["pos"] as Vector3) - (info["corner"] as Vector3)
		at = Vector3(at.x, 0, at.z) + side * 3.0
		var turn := Basis.looking_at(n["dir"])
		blocks(node, "Pad_" + id, [[Transform3D(turn, at + Vector3(0, 0.03, 0)), Vector3(3.2, 0.06, 5.0)], [Transform3D(turn, at + side * 1.4 + Vector3(0, 1.4, 0)), Vector3(0.16, 2.8, 0.16)]], colour)
		var l := Label3D.new()
		l.name = "Name_" + id
		l.text = n["station"]
		l.position = at + side * 1.4 + Vector3(0, 3.2, 0)
		l.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		l.pixel_size = 0.008
		l.font_size = 64
		l.outline_size = 16
		l.modulate = Color("fbf5e6")
		l.outline_modulate = Color("3a2e22")
		node.add_child(l)
