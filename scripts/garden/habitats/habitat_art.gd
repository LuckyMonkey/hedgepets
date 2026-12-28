class_name HabitatArt
extends RefCounted

## What habitats are made of: ground, walls of earth, gateways of bent branches, planting, air. Everything comes from the
## game's own trees (TreeFactory), rocks (RockFactory) and prop kit (GardenProps), with fixed seeds of its own, so nothing
## in the garden or the woods moves.

const EARTH_LAYER := 2                   # the sun doesn't light this layer (out_of_the_sun)
const CAPS := [Color("c8452e"), Color("d99a3a"), Color("b9694a")]     # toadstools

static var _mats := {}


static func painted(name := "ground") -> StandardMaterial3D:
	if not _mats.has(name):
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 1.0
		m.metallic_specular = 0.0
		_mats[name] = m
	return _mats[name]


static func glowing() -> StandardMaterial3D:
	if not _mats.has("glowing"):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		_mats["glowing"] = m
	return _mats["glowing"]


## Bark that dissolves close to the camera, so a trunk never stands between it and the pet.
static func bark() -> StandardMaterial3D:
	var m := painted("bark")
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_DITHER
	m.distance_fade_min_distance = 3.2
	m.distance_fade_max_distance = 5.2
	return m


## Adds a planned tree (TreeFactory.plan, made at the origin) standing at `xf`: limbs into `trunk`, leaf cards into `leaves`.
static func stand(plan: Dictionary, xf: Transform3D, trunk: SurfaceTool, leaves: Dictionary) -> void:
	var size := xf.basis.x.length()
	for l: Array in plan["limbs"]:
		TreeFactory.add_limb(trunk, xf * (l[0] as Vector3), xf * (l[1] as Vector3), l[2] * size, l[3] * size, plan["bark"])
	for c: Array in plan["clusters"]:
		var cl := TreeFactory.cluster(plan["kind"], plan["palette"], c[0])
		var at := xf * Transform3D(Basis.from_euler(Vector3(0, c[3], 0)).scaled(c[2]), c[1])
		if not leaves.has(cl["sheet"]):
			leaves[cl["sheet"]] = []
		for it: Array in cl["items"]:
			(leaves[cl["sheet"]] as Array).append([at * (it[0] as Transform3D), it[1], it[2]])


## The air of a habitat: sky, haze, the light in the shade.
static func air(look: Dictionary) -> Environment:
	var env := Elsewhere.dark_env(look["low"], look["shade"], look.get("shade_energy", 0.7))
	if look.has("top"):
		var m := ShaderMaterial.new()
		m.shader = preload("res://shaders/habitat_sky.gdshader")
		for k: String in ["top", "low", "trees", "sun", "clouds", "turn", "woods"]:
			if look.has(k):
				m.set_shader_parameter(k, look[k])
		m.set_shader_parameter("sun_dir", SUN)
		var sky := Sky.new()
		sky.sky_material = m
		sky.radiance_size = Sky.RADIANCE_SIZE_32
		env.background_mode = Environment.BG_SKY
		env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.fog_enabled = true
	env.fog_light_color = look["low"]
	env.fog_density = look.get("haze", 0.012)
	env.fog_sky_affect = 0.0
	return env


const SUN := Vector3(0.45, 0.62, 0.35)


static func sun_light() -> DirectionalLight3D:
	var s := DirectionalLight3D.new()
	s.light_color = Color("ffe9c4")
	s.light_energy = 0.95
	s.shadow_enabled = false
	s.light_cull_mask = 0xFFFFF & ~EARTH_LAYER
	s.basis = Basis.looking_at(-SUN.normalized())
	return s


## A gateway: branches bent round an opening. Its edges cover the edges of the picture in it.
static func gateway(st: SurfaceTool, frame: Transform3D, size: Vector2, bark: Color, rng: RandomNumberGenerator) -> void:
	var w := size.x * 0.5
	var h := size.y * 0.5
	var ring := [Vector2(-w, -h), Vector2(-w - 0.1, 0), Vector2(-w, h - 0.7), Vector2(-w + 0.75, h), Vector2(0, h + 0.15), Vector2(w - 0.75, h), Vector2(w, h - 0.7), Vector2(w + 0.1, 0), Vector2(w, -h)]
	if absf(frame.basis.z.y) > 0.5:
		ring.append(Vector2(0, -h - 0.1))                # a hole in a floor: roots all the way round
		ring.append(Vector2(-w, -h))
	for strand in range(3):
		var last := Vector3.INF
		for p: Vector2 in ring:
			var r := p * (1.0 + 0.05 * strand) + Vector2(rng.randf_range(-0.1, 0.1), rng.randf_range(-0.08, 0.08))
			var q := frame * Vector3(r.x, r.y, rng.randf_range(-0.35, 0.1))
			if last != Vector3.INF:
				var on := (q - last).normalized() * 0.14             # (they overlap at the bends)
				TreeFactory.add_limb(st, last - on, q + on, 0.3 - strand * 0.05, 0.27 - strand * 0.05, bark.lightened(0.05 * strand))
			last = q


static func finish(st: SurfaceTool, material: Material) -> MeshInstance3D:
	st.generate_normals()
	var n := MeshInstance3D.new()
	n.mesh = st.commit()
	n.material_override = material
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


## The sun doesn't reach any of this: it's underground, or has a sun of its own.
static func out_of_the_sun(root: Node3D) -> void:
	for n: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		n.layers = EARTH_LAYER


static func begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	return st


static func quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ca: Color, cb: Color, cc: Color, cd: Color) -> void:
	for v: Array in [[a, ca], [b, cb], [c, cc], [a, ca], [c, cc], [d, cd]]:
		st.set_color(v[1])
		st.add_vertex(v[0])


## A quad all of one colour; `both`: seen from behind too.
static func flat(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color, both := false) -> void:
	quad(st, a, b, c, d, col, col, col, col)
	if both:
		quad(st, d, c, b, a, col, col, col, col)


## A low leafy bush, a fern clump: one leaf cluster near the ground.
static func bush(kind: String, at: Vector3, size: float, seed: int) -> Dictionary:
	return TreeFactory.crown(kind, at + Vector3(0, 0.45 * size, 0), seed, size)


static func rock(parent: Node3D, at: Vector3, size: float, seed: int, tint: Color) -> void:
	var name := "rock" + tint.to_html()
	if not _mats.has(name):
		_mats[name] = RockFactory.material(tint)
	var mesh := RockFactory.make({"role": "boulder", "size": Vector3(1.0, 0.7, 0.85) * size, "seed": seed % 6})
	GardenProps.part(parent, mesh, _mats[name], at, Vector3(0, rad_to_deg(seed * 1.7), 0), 0.0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func mushroom(st: SurfaceTool, at: Vector3, size: float, cap: Color, up := Vector3.UP) -> void:
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.BACK).normalized()
	var ahead := side.cross(up)
	TreeFactory.add_limb(st, at, at + up * 0.5 * size, 0.09 * size, 0.07 * size, Color("e8dcc4"))
	var top := at + up * 0.78 * size
	for i in range(8):
		var a := side * cos(i * TAU / 8.0) + ahead * sin(i * TAU / 8.0)
		var b := side * cos((i + 1) * TAU / 8.0) + ahead * sin((i + 1) * TAU / 8.0)
		var rim := at + up * 0.46 * size
		for v: Vector3 in [top, rim + b * 0.34 * size, rim + a * 0.34 * size, rim + a * 0.34 * size, rim + b * 0.34 * size, at + up * 0.44 * size]:
			st.set_color(cap if v == top or i % 2 == 0 else cap.darkened(0.08))
			st.add_vertex(v)
