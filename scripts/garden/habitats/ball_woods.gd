extends HabitatPlace

## The ball woods: every world is a ball, with the land all round the inside. As the pet walks, the ball rolls under it,
## like a hamster's: the pet stays at the bottom and the woods come round overhead. Clear tubes lead out through the shell
## to the next ball, and you can see it at the far end. The balls are round, so walking straight on brings you back.
##
## The pet's place is kept in its ball (_spot). Each step turns the ball so that the ground under the pet is level again
## (move), except in a tube, where the ball holds still and the pet goes along it.

const OAK := {"woods": 0.0, "top": Color("6aa2c0"), "low": Color("e6d8b4"), "trees": Color("8a6a34"), "shade": Color("a59a84"), "shade_energy": 0.62, "haze": 0.011}
const MEADOW := {"woods": 0.0, "top": Color("3f8ed8"), "low": Color("d6eaf2"), "trees": Color("5a8258"), "shade": Color("9fb0b4"), "shade_energy": 0.66, "haze": 0.009, "clouds": 0.9}
const FERN := {"woods": 0.0, "top": Color("2f6a72"), "low": Color("9cc4b0"), "trees": Color("1f4a40"), "shade": Color("7a9e94"), "shade_energy": 0.62, "haze": 0.018, "sunlight": Color("d8f0c8")}
const FROST := {"woods": 0.0, "top": Color("5a8ac0"), "low": Color("dfe9f2"), "trees": Color("6f8a9a"), "shade": Color("a4b4c8"), "shade_energy": 0.7, "haze": 0.013, "sunlight": Color("fff0e0")}

const ORANGE := Color("f08a3c")
const BLUE := Color("3f9ad8")
const GREEN := Color("58b05a")
const PINK := Color("e0628a")

## mouths: the ball each tube leads to, which must have one leading back: where on the ball, which way the tube goes, and its colour (both ends of a tube are the same colour).
const BALLS := {
	"oak": {"title": "The oak ball", "look": OAK, "trees": ["oak", "maple"], "brush": ["oak", "maple"], "wooded": 0.42,
		"lands": [Color("a08a3c"), Color("8a8a3e"), Color("b0863e"), Color("7a7a38")],
		"mouths": {"meadow": [Vector3(0, -1, 0), Vector3(0, 0, -1), BLUE], "frost": [Vector3(0.9, 0.35, 0.2), Vector3(0, 0.2, 1), PINK]}},
	"meadow": {"title": "The meadow ball", "look": MEADOW, "trees": ["birch"], "brush": ["birch", "maple"], "wooded": 0.14,
		"lands": [Color("8cb048"), Color("9cbc54"), Color("7aa448"), Color("b0bc58")],
		"mouths": {"oak": [Vector3(0, -1, 0), Vector3(0, 0, -1), BLUE], "ferns": [Vector3(-0.8, -0.2, -0.5), Vector3(0, 1, 0), GREEN]}},
	"ferns": {"title": "The fern ball", "look": FERN, "trees": ["pine"], "brush": ["willow", "pine"], "wooded": 0.34,
		"lands": [Color("4a7a40"), Color("3f6a42"), Color("5a8a48"), Color("4a6e54")],
		"mouths": {"meadow": [Vector3(0, -1, 0), Vector3(0, 0, -1), GREEN], "frost": [Vector3(0.6, 0.7, -0.3), Vector3(-1, 0, 0), ORANGE]}},
	"frost": {"title": "The frost ball", "look": FROST, "trees": ["pine", "birch"], "brush": ["pine"], "wooded": 0.28,
		"lands": [Color("dfe6ea"), Color("ced9e0"), Color("e9ecec"), Color("bccbd6")],
		"mouths": {"ferns": [Vector3(0, -1, 0), Vector3(0, 0, -1), ORANGE], "oak": [Vector3(0.2, 0.3, 0.9), Vector3(1, 0, 0), PINK]}},
}

var _spot := Vector3.ZERO                 # the pet's feet, in its ball
var _then := Vector3.INF                  # after the goal, go here (ball space): first to a tube's mouth, then along it


func title_text() -> String:
	return "The ball woods"


func setup(g: Node3D) -> void:
	name = "BallWoods"
	position = Vector3(0, -1300, 0)
	super.setup(g)
	dist = 4.0


func start_habitat() -> String:
	return "oak"


func make_graph() -> T4DGraph:
	var g := T4DGraph.new()
	for id: String in BALLS:
		var sockets := []
		for m: String in BALLS[id]["mouths"]:
			sockets.append(BallWorld.socket_of(m, BallWorld.mouth(BALLS[id]["mouths"][m][0], BALLS[id]["mouths"][m][1])))
		if sockets.size() > 2:
			_report("%s: a ball has room for two tubes (ball_land.gdshader)" % id)
		for wrong in g.add(id, null, sockets):
			_report("%s: %s" % [id, wrong])
	for id: String in BALLS:                             # a tube is named for the ball it leads to
		for to: String in BALLS[id]["mouths"]:
			_report(g.join(id, to, to, id))
	return g


func look_of(id: String) -> Dictionary:
	return BALLS[id]["look"]


func make_habitat(id: String) -> Node3D:
	var made := BallWorld.new()
	await made.build(id, BALLS[id])
	return made


func _build_world() -> void:
	super._build_world()
	world.built.connect(_level_tube)


func ball() -> BallWorld:
	return world.node_of(world.active) as BallWorld


func whole() -> Array:
	return [ball().global_position, 40.0]


func place_pet() -> void:
	put(0.0, -5.0, 0.0)


func approach(socket_id: String) -> void:
	put(0.0, -3.0, 0.0, socket_id)


## Stand x metres right of a tube's mouth (the first, if you don't say) and z metres into it (negative: before it),
## facing `facing` (0: along the tube).
func put(x: float, z: float, facing: float, tube := "") -> void:
	var b := ball()
	var m: Transform3D = b.mouths[tube] if tube != "" else b.mouths.values()[0]
	var q := m * Vector3(x, 0, z)
	_spot = b.on_ground(q.normalized()) if z < BallWorld.LIP else q
	b.basis = m.basis.inverse()
	_stand_up(-_spot.normalized() if z < BallWorld.LIP else m.basis.y)
	var along := b.basis * m.basis.z
	_then = Vector3.INF
	_face(atan2(-along.x, -along.z) + facing)
	for h: String in world.residents():
		_level_tube(h)


# ------------------------------------------------------------------ rolling
## Turn the ball, the shortest way, until `up` (ball space) points up, and put the pet where that leaves its spot.
func _stand_up(up: Vector3) -> void:
	var b := ball()
	var now := (b.basis * up).normalized()
	var axis := now.cross(Vector3.UP)
	if axis.length() > 0.000001:
		b.basis = (Basis(axis.normalized(), now.angle_to(Vector3.UP)) * b.basis).orthonormalized()
	elif now.y < 0.0:
		b.basis = Basis(Vector3.RIGHT, PI) * b.basis
	at = b.to_global(_spot)


func move(wish: Vector3, speed: float, delta: float) -> void:
	var b := ball()
	if goal == Vector3.INF and _then != Vector3.INF:
		goal = b.to_global(_then)
		_then = Vector3.INF
	var kept := b.to_local(goal) if goal != Vector3.INF else Vector3.INF
	var level := Vector3(vel.x, 0, vel.z).lerp(wish * speed, clampf(delta * 8.0, 0.0, 1.0))
	var to := _spot + b.basis.inverse() * level * delta
	var tube := b.tube_at(_spot, BallWorld.LIP - 0.5)
	var up := Vector3.UP
	var id := b.tube_at(to, 0.0) if tube == "" else tube
	if id != "":
		var m: Transform3D = b.mouths[id]
		var q := m.affine_inverse() * to
		if tube != "":
			q.x = clampf(q.x, -1.0, 1.0)
		if not world.is_passable(id):
			q.z = minf(q.z, BallWorld.TUBE - 1.0)            # not there yet: wait at the end
		var in_ := smoothstep(0.0, BallWorld.LIP, q.z)
		var ground := m.affine_inverse() * b.on_ground((m * Vector3(q.x, 0, q.z)).normalized())
		to = m * Vector3(q.x, lerpf(ground.y, 0.0, in_), q.z)
		up = (-to.normalized()).lerp(m.basis.y, in_).normalized()
	else:
		var dir := to.normalized()
		if b.under_tube(dir, GIRTH):                     # round the outside of a tube
			dir = b.beside_tube(dir, _spot, GIRTH)
		for s: Array in b.stones:
			var off := dir * BallWorld.R - (s[0] as Vector3)
			var gap: float = s[1] + GIRTH * 0.8
			if off.length() < gap:
				dir = ((s[0] as Vector3) + off.normalized() * gap).normalized()
		to = b.on_ground(dir)
		up = -dir
	if delta > 0.0:                                      # how fast it really went, over the ground
		var went := b.basis * (to - _spot) / delta
		vel = Vector3(went.x, 0, went.z)
	_spot = to
	_stand_up(up)
	if kept != Vector3.INF and goal != Vector3.INF:
		goal = b.to_global(kept)                         # (it turned with the ball)


func carried() -> void:
	_spot = ball().to_local(at)
	_then = Vector3.INF
	for h: String in world.residents():
		if h != world.came["edge"]["from"]:
			_level_tube(h)


## A ball next door stands so that the tube to it is level: then going through turns nothing but the way you face.
func _level_tube(h: String) -> void:
	if h == world.active or not world.is_ready_for(h):
		return
	var b := world.node_of(h) as BallWorld
	if b.mouths.has(world.active):
		var m: Transform3D = b.mouths[world.active]
		b.basis = m.basis.inverse()


func camera_reach(pivot: Vector3, want: Vector3) -> float:
	var b := ball()
	var from := b.to_local(pivot)
	var to := b.to_local(want)
	var inside := b.tube_at(_spot, BallWorld.LIP)
	var n := 36
	for k in range(1, n + 1):
		var p := from.lerp(to, float(k) / n)
		var ok := p.length() < BallWorld.R - 0.45
		if inside != "":                                 # in the tube, out of its mouth behind, or out of the far end
			var q := (b.mouths[inside] as Transform3D).affine_inverse() * p
			var clear := Vector2(q.x, q.y - BallWorld.BORE * 0.5).length() < BallWorld.BORE * 0.5 - 0.25
			ok = clear or (ok and q.z < BallWorld.LIP - 0.2)
		if not ok:
			return float(k - 1) / n
	return 1.0


func ground_under(from: Vector3, dir: Vector3) -> Vector3:
	var b := ball()
	var o := b.to_local(from)
	var d := b.basis.inverse() * dir
	_then = Vector3.INF
	for id: String in b.mouths:                          # into a tube: to its mouth, then along it
		var m: Transform3D = b.mouths[id]
		var facing := d.dot(m.basis.z)
		if facing < 0.05:
			continue
		var q := m.affine_inverse() * _spot
		var far := m * Vector3(0, 0, BallWorld.TUBE + 2.0)
		if q.z > BallWorld.LIP and absf(q.x) < 1.0:      # in it already, looking along it: on to the end
			return b.to_global(far)
		var gate := m.origin + m.basis.z * BallWorld.LIP
		var t := (gate - o).dot(m.basis.z) / facing
		var hit := m.affine_inverse() * (o + d * t)
		if t > 0.0 and Vector2(hit.x, hit.y - BallWorld.BORE * 0.5).length() < BallWorld.BORE * 0.5:
			if q.z > -0.4 and absf(q.x) < 1.0:
				return b.to_global(far)
			return _into(m)
	var half := o.dot(d)
	var root_ := half * half - o.length_squared() + BallWorld.R * BallWorld.R
	var on := -half + sqrt(root_) if root_ > 0.0 else -1.0
	var side := b.tube_on(o, d, on) if b.tube_at(_spot) == "" else ""
	if side != "":                                       # the side of a tube: in by its mouth
		return _into(b.mouths[side])
	return b.to_global(o + d * on) if on > 0.0 else Vector3.INF


## Where to walk to go into a tube: to just before its mouth, and then along it.
func _into(m: Transform3D) -> Vector3:
	_then = m * Vector3(0, 0, BallWorld.TUBE + 2.0)
	return ball().to_global(m * Vector3(0, 0, -0.6))
