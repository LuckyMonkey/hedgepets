extends "res://addons/tat4d/examples/walkabout/walk_view.gd"

## Walking about in worlds made of giant cubes, as a hedgepet, with the game's own woods in them. A test, not part of
## the game: only the web address /hedgepets/?tat4d=walk opens it (side_door.gd).
##
## The worlds, the walking, the rails and what is loaded are all the addon's (addons/tat4d/examples/walkabout and
## docs/TAT4D-POLYCUBE.md, section 13). This only says how things look: tall things in a cube's file are trees
## (TreeFactory), round ones are rocks, walls are banks of earth with brush growing along them, doorways are bent
## branches. All of it is art the game already has, with seeds of its own.

const BlockWoods := preload("res://scripts/garden/habitats/block_woods.gd")
const LOOKS := {
	"long": {"look": BlockWoods.DAY, "trees": ["oak", "maple"], "brush": ["oak", "maple"]},
	"tee": {"look": BlockWoods.GOLD, "trees": ["oak"], "brush": ["oak"]},
	"corner": {"look": BlockWoods.OPEN, "trees": ["birch", "maple"], "brush": ["birch", "maple"]},
}
const PET := "res://pets/gerald.tres"
const PET_SCALE := 0.62                  # as in the garden
const EARTH := Color("6d5a41")

var pet: HedgePetNode


func _ready() -> void:
	Assets.web_fonts()
	elbow_room = 2.4                                     # brush and door posts stand this deep along a wall
	Slicer.active = true                                 # cubes are dressed a few milliseconds a frame, while you walk
	super()


func _figure() -> Node3D:
	var n := Node3D.new()
	pet = HedgePetNode.new()
	pet.name = "Pet"
	n.add_child(pet)
	pet.setup(load(PET))
	pet.scale = Vector3.ONE * PET_SCALE
	pet.rotation.y = PI * 0.5                            # (a pet faces +x)
	pet.set_detail("MEDIUM", true)
	return n


func _pose(delta: float) -> void:
	super(delta)
	var level := Vector2(walker.velocity.x, walker.velocity.z).length() if walker.on_foot() else 0.0
	pet.walking = move_toward(pet.walking, clampf(level / walker.walk_speed, 0.0, 1.0), delta * 5.0)


func _light() -> void:
	add_child(HabitatArt.sun_light())
	var we := WorldEnvironment.new()
	we.environment = HabitatArt.air((BlockWoods.DAY as Dictionary).merged({"haze": 0.005}, true))      # these are three times the size of the block woods
	add_child(we)


func _dress(node: Node3D, info: Dictionary) -> void:
	var spec: Dictionary = LOOKS.get((info["def"] as T4DPolyDef).id, LOOKS["long"])
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("walk " + info["key"])
	_ground(node, info, spec["look"]["ground"])
	T4DPlainCube.blocks(node, "Walls", T4DPlainCube.walls(info), EARTH)
	T4DPlainCube.track(node, info, Color("6b5138"))
	T4DPlainCube.signs(node, info)
	await _breathe()
	var plans := []
	for it: Dictionary in info["items"]:
		var at: Vector3 = it["at"]
		if it["type"] == "pillar":
			plans.append(TreeFactory.plan(spec["trees"][rng.randi() % spec["trees"].size()], Vector3(at.x, 0, at.z), rng.randi()))
		else:
			HabitatArt.rock(node, Vector3(at.x, 0, at.z), (it["size"] as Vector3).x, rng.randi() % 60, Color("8d9088"))
	var wood := HabitatArt.begin()
	for d: Dictionary in info["doors"]:
		var f: Transform3D = d["local"]
		f.origin -= info["corner"]
		HabitatArt.gateway(wood, f * Transform3D(Basis.IDENTITY, Vector3(0, 0, -T4DWalkWorld.WALL)), d["size"], Color("4a3828"), rng)
		_hedge(node.get_node("Gate_" + str(d["id"])), d["size"], spec["brush"], rng)
	node.add_child(HabitatArt.finish(wood, HabitatArt.painted()))
	await _breathe()
	plans.append_array(_brush(info, spec["brush"], rng))
	for i in range(0, plans.size(), 10):
		for n in TreeFactory.build_batch(plans.slice(i, i + 10), Vector3.ZERO):
			if n.name == "Trunks":
				(n as MeshInstance3D).material_override = HabitatArt.bark()
			node.add_child(n)
		await _breathe()


func _breathe() -> void:                                 # (the cube is not in the tree yet)
	await Slicer.tick(self)


## Brush along the foot of every wall, and a second row half way up it. None in a doorway.
static func _brush(info: Dictionary, kinds: Array, rng: RandomNumberGenerator) -> Array:
	var out := []
	var h: float = info["pitch"] * 0.5
	for face: String in ["px", "nx", "pz", "nz"]:
		var frame := T4DFrame.of_face(info["cube"], face, info["pitch"])
		frame.origin -= info["corner"]
		for row: Array in [[0.0, 2.9, 1.25], [4.2, 3.6, 1.35]]:      # how high, how far apart, how big
			var x: float = -h + 1.2 + row[1] * 0.5 * float(row[0] > 0.0)
			while x < h - 1.0:
				var p := frame * Vector3(x, -h + row[0], -T4DWalkWorld.WALL - 0.25)
				var clear := true
				for d: Dictionary in info["doors"]:
					var q := (frame.affine_inverse() * ((d["local"] as Transform3D).origin - (info["corner"] as Vector3)))
					if d["face"] == face and absf(q.x - x) < (d["size"] as Vector2).x * 0.5 + 1.3:
						clear = false
				if clear:
					out.append(HabitatArt.bush(kinds[rng.randi() % kinds.size()], p, row[2] * rng.randf_range(0.85, 1.1), rng.randi()))
				x += row[1] * rng.randf_range(0.85, 1.15)
	return out


## A shut doorway is grown over: brush on the gate, which rises and sinks with it.
static func _hedge(gate: MeshInstance3D, size: Vector2, kinds: Array, rng: RandomNumberGenerator) -> void:
	gate.material_override = T4DPlainCube.material(EARTH.darkened(0.2))
	var plans := []
	for at: Vector2 in [Vector2(-0.32, -0.3), Vector2(0.3, -0.34), Vector2(0.0, 0.0), Vector2(-0.3, 0.3), Vector2(0.32, 0.28)]:
		plans.append(TreeFactory.crown(kinds[rng.randi() % kinds.size()], Vector3(at.x * size.x, at.y * size.y, -0.35), rng.randi(), 0.95))
	for n in TreeFactory.build_batch(plans, Vector3.ZERO):
		gate.add_child(n)


## Grass, two metres a square, worn to earth along the rails and round the stations.
static func _ground(node: Node3D, info: Dictionary, grass: Color) -> void:
	var def: T4DPolyDef = info["def"]
	var corner: Vector3 = info["corner"]
	var worn: PackedVector2Array = []
	for rid: String in info["rails"]:
		for k in range(17):
			var p: Vector3 = def.on_rail(rid, def.rails[rid]["length"] * k / 16.0)["pos"] - corner
			worn.append(Vector2(p.x, p.z))
	var st := HabitatArt.begin()
	var n := int(info["pitch"] / 2.0)
	var tone := []
	for j in range(n + 1):
		for i in range(n + 1):
			var p := Vector2(i, j) * 2.0
			var near := INF
			for w: Vector2 in worn:
				near = minf(near, w.distance_squared_to(p))
			var c := grass.darkened(0.1 + 0.08 * sin(p.x * 0.9 + corner.x) * sin(p.y * 1.1 + corner.z))
			tone.append(c.lerp(Color("a48a64"), 0.8 * (1.0 - smoothstep(1.2, 3.6, sqrt(near)))))
	for j in range(n):
		for i in range(n):
			var a := Vector3(i, 0, j) * 2.0
			HabitatArt.quad(st, a, a + Vector3(2, 0, 0), a + Vector3(2, 0, 2), a + Vector3(0, 0, 2),
				tone[j * (n + 1) + i], tone[j * (n + 1) + i + 1], tone[(j + 1) * (n + 1) + i + 1], tone[(j + 1) * (n + 1) + i])
	node.add_child(HabitatArt.finish(st, HabitatArt.painted()))
