class_name BallWorld
extends Node3D

## One ball of the ball woods: land all round the inside of it, laid in Tetris pieces, a small sun in the middle, and
## clear tubes leading out through the shell to other balls. "Down" is outwards everywhere. Its origin is its centre.
##
## A tube starts at a mouth on the ground and runs straight, so the ground curves up over it and it comes out through the
## shell. The far end is the socket: the next ball's tube starts there.

const R := 15.0                          # to the ground
const TUBE := 13.0                       # from the mouth to the socket
const LIP := 2.4                         # the ground eases into the tube's floor over this much
const BORE := 3.6                        # the socket's width and height; the tube is a round pipe of about this
const GRID := 8                          # cells along each of the six faces of the ball (as if it were a cube)
## Ways to fill 4 x 4 cells with four Tetris pieces.
const FILLS := ["aaaabbbbccccdddd", "aabbaabbccddccdd", "aaababbbcccdcddd", "aaabcabbccdbcddd", "aabbcaabcddbccdd"]

var title := ""
var air: Environment
var mouths := {}                         # socket id -> Transform3D: x right, y up (to the middle), z along the tube
var stones: Array = []                   # what you walk round: [where on the ground, radius]
var _rng := RandomNumberGenerator.new()
var _phase := 0.0
var _tilt := Basis.IDENTITY              # how the tiling sits on the ball, so its seams miss the mouths


## `at`: where on the ball the mouth is; `along`: which way the tube goes from there.
static func mouth(at: Vector3, along: Vector3) -> Transform3D:
	var up := -at.normalized()
	var z := (along - up * along.dot(up)).normalized()
	return Transform3D(Basis(up.cross(z), up, z), at.normalized() * R)


static func socket_of(id: String, m: Transform3D) -> T4DSocket:
	return T4DSocket.at(id, m * Transform3D(Basis.IDENTITY, Vector3(0, BORE * 0.5, TUBE)), Vector2(BORE, BORE))


func build(id: String, spec: Dictionary) -> void:
	name = "Ball_" + id
	title = spec["title"]
	air = HabitatArt.air(spec["look"])
	_rng.seed = hash("ball " + id)
	_phase = _rng.randf() * TAU
	_tilt = Basis.from_euler(Vector3(0.5, 0.35, 0.6) + Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * 0.2)
	for m: String in spec["mouths"]:
		mouths[m] = mouth(spec["mouths"][m][0], spec["mouths"][m][1])
	await _land(spec["lands"])
	for m: String in mouths:
		await _pause()
		_tube(mouths[m], spec["mouths"][m][2])
	await _plant(spec)
	var sun := OmniLight3D.new()
	sun.light_color = spec["look"].get("sunlight", Color("ffe6bc"))
	sun.light_energy = 1.15
	sun.omni_range = R * 2.4
	sun.omni_attenuation = 0.35
	add_child(sun)
	for k in range(3):
		var glow := StandardMaterial3D.new()
		glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		glow.disable_fog = true
		glow.albedo_color = Color(Color("fff4cf"), [1.0, 0.3, 0.14][k])
		glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if k > 0 else BaseMaterial3D.TRANSPARENCY_DISABLED
		var shell := GardenProps.blob(Vector3.ONE * [0.55, 0.8, 1.15][k], {"exponent": 2.0})
		GardenProps.part(self, shell, glow, Vector3.ZERO, Vector3.ZERO, 0.0).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	HabitatArt.out_of_the_sun(self)


func _pause() -> void:                                  # (not in the tree yet)
	await Slicer.tick(Engine.get_main_loop().root)


# ------------------------------------------------------------------ where things are
func lump(dir: Vector3) -> float:                       # how much the ground rises here
	var h := (sin(dir.x * 9.0 + _phase) + sin(dir.y * 8.0 + _phase * 1.7) + sin(dir.z * 10.0 - _phase)) * 0.09
	var near := INF
	for m: Transform3D in mouths.values():
		near = minf(near, m.origin.distance_to(dir * R))
	return h * smoothstep(3.0, 6.0, near)


func on_ground(dir: Vector3) -> Vector3:
	return dir * (R - lump(dir))


## In which tube is p (ball space), at least `from` along it? "" for none.
func tube_at(p: Vector3, from := 0.0) -> String:
	for id: String in mouths:
		var q: Vector3 = (mouths[id] as Transform3D).affine_inverse() * p
		if q.z >= from and absf(q.x) <= BORE * 0.5 and q.y > -0.8 and q.y < BORE + 0.4:
			return id
	return ""


## Is this spot on the ground under, or right by, a tube?
func under_tube(dir: Vector3, by := 0.5) -> bool:
	for m: Transform3D in mouths.values():
		var q := m.affine_inverse() * (dir * R)
		if q.z > LIP - 0.4 and q.z < TUBE and absf(q.x) < BORE * 0.5 + by and q.y < BORE + by:
			return true
	return false


## The same spot, moved out sideways to clear the tube it's under, to the side `from` is on.
func beside_tube(dir: Vector3, from: Vector3, by := 0.5) -> Vector3:
	for m: Transform3D in mouths.values():
		var q := m.affine_inverse() * (dir * R)
		if q.z > LIP - 0.4 and q.z < TUBE and absf(q.x) < BORE * 0.5 + by and q.y < BORE + by:
			q.x = signf((m.affine_inverse() * from).x) * (BORE * 0.5 + by + 0.02)
			var out := (m * q).normalized()
			return from.normalized() if under_tube(out, by) else out
	return dir


## The tube whose outside a line (ball space) meets first, less than `within` along it, or "".
func tube_on(from: Vector3, dir: Vector3, within: float) -> String:
	var best := within
	var out := ""
	for id: String in mouths:
		var inv := (mouths[id] as Transform3D).affine_inverse()
		var o := inv * from - Vector3(0, BORE * 0.5, 0)
		var d := inv.basis * dir
		var a := d.x * d.x + d.y * d.y
		var b := o.x * d.x + o.y * d.y
		var root_ := b * b - a * (o.x * o.x + o.y * o.y - BORE * BORE * 0.25)
		if a < 0.0001 or root_ < 0.0:
			continue
		var t := (-b - sqrt(root_)) / a
		if t > 0.0 and t < best and o.z + d.z * t > 0.0 and o.z + d.z * t < TUBE:
			best = t
			out = id
	return out


# ------------------------------------------------------------------ the land
static func _on_cube(face: int, u: float, v: float) -> Vector3:
	var a := tan((u * 2.0 - 1.0) * PI * 0.25)                 # (even-sized cells, not big ones in the middle)
	var b := tan((v * 2.0 - 1.0) * PI * 0.25)
	match face:
		0: return Vector3(1, b, -a).normalized()
		1: return Vector3(-1, b, a).normalized()
		2: return Vector3(a, 1, -b).normalized()
		3: return Vector3(a, -1, b).normalized()
		4: return Vector3(a, b, 1).normalized()
	return Vector3(-a, b, -1).normalized()


func _land(lands: Array) -> void:
	var st := HabitatArt.begin()
	var seam := HabitatArt.begin()
	const SUB := 3
	const N := GRID * SUB
	for face in range(6):
		var dirs: PackedVector3Array = []                # every corner on this face, and the ground there
		var land: PackedVector3Array = []
		for j in range(N + 1):
			await _pause()
			for i in range(N + 1):
				dirs.append(_tilt * _on_cube(face, float(i) / N, float(j) / N))
				land.append(on_ground(dirs[-1]))
		var of := {}                                     # cell -> which piece
		for bx in range(GRID / 4):
			for by in range(GRID / 4):
				var fill: String = FILLS[_rng.randi() % FILLS.size()]
				var flip := _rng.randi() % 2 == 0
				for k in range(16):
					var c := Vector2i(k % 4, k / 4)
					if flip:
						c = Vector2i(c.y, c.x)
					of[Vector2i(bx * 4 + c.x, by * 4 + c.y)] = "%d%d%s" % [bx, by, fill[k]]
		var tint := {}
		for id: String in of.values():
			if not tint.has(id):
				tint[id] = (lands[_rng.randi() % lands.size()] as Color).darkened(_rng.randf() * 0.1)
		for c: Vector2i in of:
			await _pause()
			var first := (c.y * (N + 1) + c.x) * SUB     # its first corner
			for i in range(SUB):
				for j in range(SUB):
					var q := first + j * (N + 1) + i
					var mid := (dirs[q] + dirs[q + 1] + dirs[q + N + 2] + dirs[q + N + 1]).normalized()
					var col: Color = (tint[of[c]] as Color).darkened(0.1 * absf(sin(mid.x * 17.0) * sin(mid.z * 15.0 + mid.y * 9.0)))
					HabitatArt.flat(st, land[q], land[q + 1], land[q + N + 2], land[q + N + 1], col)
			for side: Array in [[Vector2i(1, 0), SUB, N + 1], [Vector2i(0, 1), SUB * (N + 1), 1]]:   # [next cell, to that edge, along it]
				if of.get(c + side[0], "") != of[c]:         # where two pieces meet
					for i in range(SUB):
						var q: int = first + side[1] + i * side[2]
						_seam(seam, dirs[q], dirs[q + side[2]])
	var holed := ShaderMaterial.new()
	holed.shader = preload("res://shaders/ball_land.gdshader")
	holed.set_shader_parameter("radius", BORE * 0.5)
	holed.set_shader_parameter("from", LIP)
	var holes: Array = mouths.values()
	holed.set_shader_parameter("hole_a", Projection((holes[0] as Transform3D).affine_inverse()))
	holed.set_shader_parameter("hole_b", Projection((holes[-1] as Transform3D).affine_inverse()))
	var ground := HabitatArt.finish(st, holed)
	ground.name = "Land"
	add_child(ground)
	add_child(HabitatArt.finish(seam, holed))


func _seam(st: SurfaceTool, a: Vector3, b: Vector3) -> void:
	var side := (b - a).cross(a).normalized() * 0.022 / R
	var col := Color("5c4a34")
	var pts := [a - side, b - side, b + side, a + side]
	var up := []
	for p: Vector3 in pts:
		up.append(on_ground(p.normalized()) * (1.0 - 0.025 / R))
	HabitatArt.flat(st, up[0], up[1], up[2], up[3], col, true)


# ------------------------------------------------------------------ a tube
func _tube(m: Transform3D, hue: Color) -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(hue.lightened(0.5), 0.16)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var r := BORE * 0.5
	var pipe := HabitatArt.begin()
	var hoops := HabitatArt.begin()
	var ring := func(z: float, k: float, rad: float) -> Vector3:
		var a := k * TAU / 20.0
		return m * Vector3(cos(a) * rad, maxf(r + sin(a) * rad, -0.02), z)
	for k in range(20):
		HabitatArt.flat(pipe, ring.call(LIP, k, r), ring.call(LIP, k + 1, r), ring.call(TUBE, k + 1, r), ring.call(TUBE, k, r), Color.WHITE)
		TreeFactory.add_limb(hoops, ring.call(LIP, k, r + 0.12), ring.call(LIP, k + 1.25, r + 0.12), 0.24, 0.24, hue)
		for h in range(1, 5):
			TreeFactory.add_limb(hoops, ring.call(LIP + h * 2.2, k, r), ring.call(LIP + h * 2.2, k + 1.1, r), 0.05, 0.05, hue.lightened(0.35))
		# round the far end: covers the corners of the picture, which is square
		var a0: Vector3 = ring.call(TUBE - 0.03, k, r - 0.12)
		var a1: Vector3 = ring.call(TUBE - 0.03, k + 1, r - 0.12)
		var b0: Vector3 = m * (Vector3(cos(k * TAU / 20.0), sin(k * TAU / 20.0), 0) * r * 1.6 + Vector3(0, r, TUBE - 0.03))
		var b1: Vector3 = m * (Vector3(cos((k + 1) * TAU / 20.0), sin((k + 1) * TAU / 20.0), 0) * r * 1.6 + Vector3(0, r, TUBE - 0.03))
		HabitatArt.flat(hoops, a0, a1, b1, b0, hue, true)
	var floor_ := Color("a98a62")
	for k in range(12):                                  # boards to walk on
		var z0 := LIP - 0.5 + k * (TUBE - LIP + 0.5) / 12.0
		var z1 := z0 + (TUBE - LIP + 0.5) / 12.0 - 0.06
		var w := 1.25
		var c := floor_.darkened(0.08 * (k % 3))
		HabitatArt.flat(hoops, m * Vector3(w, 0.0, z0), m * Vector3(-w, 0.0, z0), m * Vector3(-w, 0.0, z1), m * Vector3(w, 0.0, z1), c, true)
	add_child(HabitatArt.finish(hoops, HabitatArt.painted()))
	add_child(HabitatArt.finish(pipe, glass))


# ------------------------------------------------------------------ the planting
## Upright on the ground at dir, turned by `yaw`.
func standing(dir: Vector3, yaw: float, size := 1.0) -> Transform3D:
	var up := -dir
	var side := up.cross(Vector3.RIGHT if absf(up.x) < 0.8 else Vector3.BACK).normalized()
	return Transform3D(Basis(side, up, side.cross(up)).rotated(up, yaw).scaled(Vector3.ONE * size), on_ground(dir))


func _plant(spec: Dictionary) -> void:
	var trunk := HabitatArt.begin()
	var leaves := {}
	var things := HabitatArt.begin()
	var trees: Array = spec["trees"]
	var brush: Array = spec["brush"]
	for k in range(210):
		await _pause()
		var y := 1.0 - 2.0 * (k + 0.5) / 210.0               # spread evenly, then nudged
		var a := k * 2.39996 + _rng.randf_range(-0.25, 0.25)
		var dir := Vector3(cos(a) * sqrt(1.0 - y * y), y, sin(a) * sqrt(1.0 - y * y))
		if under_tube(dir, 1.6) or mouths.values().any(func(m: Transform3D) -> bool:
				var q := m.affine_inverse() * (dir * R)
				return q.z > -8.0 and q.z < LIP and absf(q.x) < 2.6 and q.y < 5.0):
			continue                                     # clear in front of a mouth, and along the tube
		var what := _rng.randf()
		if what < spec.get("wooded", 0.4):
			var size := _rng.randf_range(0.36, 0.5)
			HabitatArt.stand(TreeFactory.plan(trees[_rng.randi() % trees.size()], Vector3.ZERO, _rng.randi()), standing(dir, _rng.randf() * TAU, size), trunk, leaves)
			stones.append([on_ground(dir), 0.35])
		elif what < 0.72:
			HabitatArt.stand(HabitatArt.bush(brush[_rng.randi() % brush.size()], Vector3.ZERO, 1.0, _rng.randi()), standing(dir, 0.0, _rng.randf_range(0.2, 0.42)), trunk, leaves)
		elif what < 0.82:
			var rock := Node3D.new()
			rock.transform = standing(dir, 0.0)
			add_child(rock)
			var size := _rng.randf_range(0.5, 1.0)
			HabitatArt.rock(rock, Vector3.ZERO, size, _rng.randi() % 60, Color("8d9088"))
			stones.append([on_ground(dir), size * 0.5])
		else:
			HabitatArt.mushroom(things, on_ground(dir), _rng.randf_range(0.25, 0.5), HabitatArt.CAPS[_rng.randi() % HabitatArt.CAPS.size()], -dir)
	add_child(HabitatArt.finish(trunk, HabitatArt.bark()))
	add_child(HabitatArt.finish(things, HabitatArt.painted()))
	for sheet in leaves:
		await _pause()
		for n in TreeFactory.leaf_nodes({sheet: leaves[sheet]}):
			add_child(n)
