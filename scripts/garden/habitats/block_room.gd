class_name BlockRoom
extends Node3D

## One habitat of the block woods: a Tetris piece of forest, or of the earth under it. Its walls are what would be there
## anyway: trees and brush too thick to push through, or soil and roots.

const LUMPS := 0.38                      # how far the walls of a burrow bulge, at most
const CELL := 10.0
const DOOR := Vector2(4.0, 4.0)

var title := ""
var air: Environment
var shape: T4DShape
var sockets: Array = []
var stones: Array = []                   # what you walk round: [Vector2, radius]
var look := {}
var berth := 0.3                         # how far the camera keeps from its walls
var _rng := RandomNumberGenerator.new()
var _earth := false
var _phase := 0.0


func build(id: String, spec: Dictionary, shape_: T4DShape, sockets_: Array) -> void:
	name = "Room_" + id
	shape = shape_
	sockets = sockets_
	look = spec["look"]
	title = spec["title"]
	air = HabitatArt.air(look)
	_earth = spec.get("earth", false)
	_rng.seed = hash(id)
	_phase = _rng.randf() * TAU
	var wood := HabitatArt.begin()
	for s: T4DSocket in sockets:
		if s.face == "py":
			continue                                     # a way in from the sky: nothing up there to see
		HabitatArt.gateway(wood, s.frame, s.size, Color("4a3828") if not _earth else Color("6b4c34"), _rng)
	if _earth:
		berth = LUMPS + 0.12
		await _dig(wood)
	else:
		await _ground()
		await _plant(spec["trees"], spec.get("brush", ["oak"]))
	await _pause()
	_floor_things(wood, spec)
	add_child(HabitatArt.finish(wood, HabitatArt.painted()))
	if _earth:
		HabitatArt.out_of_the_sun(self)


func _pause() -> void:                                  # (not in the tree yet)
	await Slicer.tick(Engine.get_main_loop().root)


# ------------------------------------------------------------------ the ground
## How far p is outside the room's floor plan (0 inside), in metres.
func outside(p: Vector2) -> float:
	var best := INF
	for c in shape.cells:
		if c.y != 0:
			continue
		var q := (p - Vector2(c.x + 0.5, c.z + 0.5) * CELL).abs() - Vector2.ONE * CELL * 0.5
		best = minf(best, Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length())
	return best


## 0 at an opening, 1 well away from any: the ground is level where you cross.
func _away(p: Vector2) -> float:
	var d := INF
	for s: T4DSocket in sockets:
		if s.frame.origin.y < CELL:
			d = minf(d, Vector2(s.frame.origin.x, s.frame.origin.z).distance_to(p))
	return smoothstep(2.6, 6.5, d)


## In front of an opening, on the outside: kept clear, because the view from next door looks through here.
func in_front(p: Vector3, extra := 0.0) -> bool:
	for s: T4DSocket in sockets:
		var q := s.frame.affine_inverse() * p
		if s.kind == "walk" and q.z > -0.6 and q.z < 7.0 and absf(q.x) < 2.6 + extra + maxf(q.z, 0.0) * 0.5:
			return true
	return false


## Just outside an opening. Nothing may be there: the view in the opening is drawn a little way back (T4DPortalView).
func _behind_view(p: Vector3) -> bool:
	for s: T4DSocket in sockets:
		var q := s.frame.affine_inverse() * p
		if q.z > 0.0 and q.z < T4DPortalView.CLEAR and absf(q.x) < s.size.x * 0.5 + 1.0 and absf(q.y) < s.size.y * 0.5:
			return true
	return false


func floor_at(p: Vector2) -> float:
	var h := (sin(p.x * 0.55 + _phase) + cos(p.y * 0.47 + _phase * 2.0)) * (0.06 if _earth else 0.16)
	return h * _away(p)


## The hole in the floor at p: its socket's id, or "".
func hole_at(p: Vector2) -> String:
	for s: T4DSocket in sockets:
		if s.face == "ny" and absf(p.x - s.frame.origin.x) < s.size.x * 0.5 and absf(p.y - s.frame.origin.z) < s.size.y * 0.5:
			return s.id
	return ""


func over_hole(p: Vector2) -> bool:
	return hole_at(p) != ""


func _bank(o: float) -> float:                          # the woods rise round you: how much, this far outside the room
	return smoothstep(0.0, 8.0, o) * 2.6


func _trail(p: Vector2) -> float:                       # 1 on the worn way between the openings and the cells' middles
	var d := INF
	for c in shape.cells:
		if c.y != 0:
			continue
		var m := Vector2(c.x + 0.5, c.z + 0.5) * CELL
		for o: Vector3i in [Vector3i(1, 0, 0), Vector3i(0, 0, 1)]:
			if shape.has(c + o):
				d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, m, m + Vector2(o.x, o.z) * CELL)))
		for s: T4DSocket in sockets:
			if s.cell == c and s.kind == "walk":
				d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, m, Vector2(s.frame.origin.x, s.frame.origin.z))))
	return 1.0 - smoothstep(0.7, 1.7, d + sin(p.x * 1.9 + p.y) * 0.25)


func _bounds() -> Rect2:
	var r := Rect2(Vector2(shape.cells[0].x, shape.cells[0].z) * CELL, Vector2.ONE * CELL)
	for c in shape.cells:
		r = r.merge(Rect2(Vector2(c.x, c.z) * CELL, Vector2.ONE * CELL))
	return r


func _ground() -> void:
	var st := HabitatArt.begin()
	var area := _bounds().grow(11.0)
	var grass: Color = look["ground"]
	var worn := Color("a48a64")
	var known := {}                                      # (four squares share each corner)
	var at := func(x: float, z: float) -> Array:
		var p := Vector2(x, z)
		if known.has(p):
			return known[p]
		var o := outside(p)
		var v := Vector3(x, floor_at(p), z)
		if o > 0.0 and not in_front(v):
			v.y += _bank(o)
		var tone := sin(x * 0.9 + _phase) * sin(z * 1.1) * 0.5 + 0.5
		known[p] = [v, grass.darkened(0.16 * tone).lerp(worn, _trail(p) * 0.85)]
		return known[p]
	var z := area.position.y
	while z < area.end.y:
		await _pause()
		var x := area.position.x
		while x < area.end.x:
			if outside(Vector2(x + 0.5, z + 0.5)) < 11.0 and not over_hole(Vector2(x + 0.5, z + 0.5)) and not _behind_view(Vector3(x + 0.5, 0.5, z + 0.5)):
				var a: Array = at.call(x, z)
				var b: Array = at.call(x + 1.0, z)
				var c: Array = at.call(x + 1.0, z + 1.0)
				var d: Array = at.call(x, z + 1.0)
				HabitatArt.quad(st, a[0], b[0], c[0], d[0], a[1], b[1], c[1], d[1])
			x += 1.0
		z += 1.0
	add_child(HabitatArt.finish(st, HabitatArt.painted()))


## Walls, floor and roof of earth: every outer face of every cell, but for the openings.
func _dig(wood: SurfaceTool) -> void:
	var st := HabitatArt.begin()
	var soil: Color = look["ground"]
	for c in shape.cells:
		for f: String in T4DFrame.FACES:
			var dir: Vector3i = T4DFrame.FACES[f]
			if shape.has(c + dir):
				continue
			await _pause()
			var fr := T4DFrame.of_face(c, f, CELL)
			for i in range(int(CELL)):
				for j in range(int(CELL)):
					var mid := fr * Vector3(i - CELL * 0.5 + 0.5, j - CELL * 0.5 + 0.5, 0)
					if sockets.any(func(s: T4DSocket) -> bool: return s.cell == c and s.face == f and s.in_line(mid)):
						continue
					var q := []
					for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]:
						q.append(_rough(fr * Vector3(i - CELL * 0.5 + k.x, j - CELL * 0.5 + k.y, 0)))
					var tone := soil.darkened(0.22 * absf(sin(mid.x * 1.3 + mid.y * 2.1 + mid.z * 0.7)))
					if f == "ny":
						tone = tone.lerp(Color("8a6a48"), 0.35 + 0.4 * _trail(Vector2(mid.x, mid.z)))
					HabitatArt.flat(st, q[0], q[1], q[2], q[3], tone)
	add_child(HabitatArt.finish(st, HabitatArt.painted()))
	var lamps := HabitatArt.begin()
	for c in shape.cells:                                # roots through the roof, and a light or two
		var m := shape.centre_of(c)
		for k in range(5):
			var top := m + Vector3(_rng.randf_range(-4, 4), CELL * 0.5, _rng.randf_range(-4, 4))
			var hang := top + Vector3(_rng.randf_range(-1.2, 1.2), -_rng.randf_range(1.5, 4.5), _rng.randf_range(-1.2, 1.2))
			TreeFactory.add_limb(wood, top, hang, 0.28, 0.12, Color("7a5a3e"))
			TreeFactory.add_limb(wood, hang, hang + Vector3(_rng.randf_range(-0.8, 0.8), -1.3, _rng.randf_range(-0.8, 0.8)), 0.12, 0.03, Color("7a5a3e"))
		var glow := OmniLight3D.new()
		glow.light_color = Color("ffc27a") if (c.x + c.z) % 2 == 0 else Color("9fe0c0")
		glow.light_energy = 2.6
		glow.omni_range = 13.0
		glow.position = m + Vector3(2.4, -2.2, 2.4)
		add_child(glow)
		for k in range(4):                               # it comes from these
			var a := k * 1.4
			var p := Vector3(m.x + 3.2 + cos(a) * 0.7, 0.0, m.z + 3.2 + sin(a) * 0.7)
			HabitatArt.mushroom(lamps, p, 1.1 + 0.5 * (k % 2), glow.light_color)
		stones.append([Vector2(m.x + 3.2, m.z + 3.2), 1.0])
	add_child(HabitatArt.finish(lamps, HabitatArt.glowing()))


static func pail(to: Node3D, p: Vector3) -> void:
	GardenProps.part(to, GardenProps.cyl(1.0, 0.75, 1.7, 18), GardenProps.mat("habitatpail", Color("7d95a3")), p + Vector3(0, 0.75, 0), Vector3(82, 30, 0), 0.02)


## Lumps, the same for every face that shares a corner, and none underfoot or at an opening.
func _rough(p: Vector3) -> Vector3:
	if p.y < 0.1:
		return Vector3(p.x, floor_at(Vector2(p.x, p.z)), p.z)
	for s: T4DSocket in sockets:
		var q := s.frame.affine_inverse() * p
		if absf(q.z) < 0.5 and absf(q.x) < s.size.x * 0.5 + 0.3 and absf(q.y) < s.size.y * 0.5 + 0.3:
			return p
	return p + Vector3(sin(p.y * 1.7 + p.z), sin(p.x * 1.3 + p.z * 1.9), sin(p.y * 1.1 + p.x * 1.5)) * LUMPS


# ------------------------------------------------------------------ the planting
func _plant(kinds: Array, brush: Array) -> void:
	var plans := []
	for c in shape.cells:
		if c.y != 0:
			continue
		for f: String in ["px", "nx", "pz", "nz"]:
			if shape.has(c + (T4DFrame.FACES[f] as Vector3i)):
				continue
			var fr := T4DFrame.of_face(c, f, CELL)
			for row: Array in [[1.5, 3.3, 0.9], [5.4, 4.2, 1.6]]:      # [how far out, how far apart, jitter]
				var x := -CELL * 0.5 + _rng.randf_range(0.0, 1.5)
				while x < CELL * 0.5:
					var p := fr * Vector3(x, 0, row[0] + _rng.randf_range(-row[2], row[2]) * 0.6)
					_tree(plans, kinds, p)
					x += row[1] * _rng.randf_range(0.8, 1.2)
			var b := -CELL * 0.5 + 0.4
			while b < CELL * 0.5:
				var p := fr * Vector3(b, 0, _rng.randf_range(0.2, 0.9))
				if outside(Vector2(p.x, p.z)) > 0.1 and not in_front(p, 0.4):
					p.y = floor_at(Vector2(p.x, p.z)) - 0.1
					plans.append(HabitatArt.bush(brush[_rng.randi() % brush.size()], p, _rng.randf_range(0.55, 0.85), _rng.randi()))
				b += _rng.randf_range(1.5, 2.1)
		for k in range(3):                               # and a few inside, off the trail
			var m := shape.centre_of(c)
			var p := Vector3(m.x + (3.3 if k & 1 else -3.3) + _rng.randf_range(-0.6, 0.6), 0, m.z + (3.3 if k & 2 else -3.3) + _rng.randf_range(-0.6, 0.6))
			if _away(Vector2(p.x, p.z)) < 0.7 or _trail(Vector2(p.x, p.z)) > 0.05:
				continue
			if k == 0:
				_tree(plans, kinds, p, true)
			else:
				p.y = floor_at(Vector2(p.x, p.z)) - 0.1
				plans.append(HabitatArt.bush(brush[_rng.randi() % brush.size()], p, _rng.randf_range(0.28, 0.45), _rng.randi()))
	for i in range(0, plans.size(), 12):
		await _pause()
		for n in TreeFactory.build_batch(plans.slice(i, i + 12), Vector3.ZERO):
			if n.name == "Trunks":
				(n as MeshInstance3D).material_override = HabitatArt.bark()
			add_child(n)


func _tree(plans: Array, kinds: Array, p: Vector3, inside := false) -> void:
	var o := outside(Vector2(p.x, p.z))
	if in_front(p, 1.0) or (not inside and o < 0.9):
		return
	p.y = floor_at(Vector2(p.x, p.z)) + _bank(o)
	plans.append(TreeFactory.plan(kinds[_rng.randi() % kinds.size()], p, _rng.randi()))
	if inside:
		stones.append([Vector2(p.x, p.z), 0.65])


# ------------------------------------------------------------------ what's lying about
func _floor_things(st: SurfaceTool, spec: Dictionary) -> void:
	for c in shape.cells:
		if c.y != 0:
			continue
		var m := shape.centre_of(c)
		for k in range(7):
			var p := Vector2(m.x + _rng.randf_range(-4.4, 4.4), m.z + _rng.randf_range(-4.4, 4.4))
			if _trail(p) > 0.05 or _away(p) < 0.5 or over_hole(p):
				continue
			var at := Vector3(p.x, floor_at(p), p.y)
			if k < 2:
				var size := _rng.randf_range(0.5, 1.3)
				HabitatArt.rock(self, at - Vector3(0, size * 0.12, 0), size, _rng.randi() % 60, Color("8d9088") if not _earth else Color("7a6a5a"))
				stones.append([p, size * 0.5])
			else:
				HabitatArt.mushroom(st, at, _rng.randf_range(0.22, 0.5), HabitatArt.CAPS[_rng.randi() % HabitatArt.CAPS.size()])
	match spec.get("feature", ""):
		"bucket":                                        # somebody left a pail out here
			var p := Vector3(6.6, 0, 13.4)
			pail(self, p)
			stones.append([Vector2(p.x, p.z), 1.1])
		"pond":
			var p := Vector3(12.8, 0.03, 3.2)
			var water := StandardMaterial3D.new()
			water.albedo_color = Color("5e93a0")
			water.roughness = 0.15
			GardenProps.part(self, GardenProps.cyl(2.1, 2.1, 0.06, 28), water, p + Vector3(0, 0.12, 0), Vector3.ZERO, 0.0)
			stones.append([Vector2(p.x, p.z), 2.1])
			for k in range(12):
				var a := k * TAU / 12.0
				HabitatArt.rock(self, p + Vector3(cos(a) * 2.15, 0, sin(a) * 2.15), 0.75, k * 7, Color("8d9088"))
		"leaves":                                        # deep leaves, to land in
			for k in range(90):
				var a := _rng.randf() * TAU
				var r := sqrt(_rng.randf()) * 2.6
				var q := Vector3(5.0 + cos(a) * r, 0.03 + (2.6 - r) * 0.16 * _rng.randf(), 5.0 + sin(a) * r)
				var side := Vector3(cos(a * 3.0), _rng.randf_range(-0.3, 0.3), sin(a * 3.0)) * 0.22
				var other := Vector3(-side.z, 0.05, side.x)
				var col: Color = [Color("c8662e"), Color("d9a03a"), Color("a8432c"), Color("c98a3e")][k % 4]
				HabitatArt.quad(st, q - side, q + other, q + side, q - other, col, col, col.lightened(0.1), col)
