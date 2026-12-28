extends HabitatPlace

## The block woods: a forest that comes in Tetris pieces. Each piece is its own bit of woods with its own light and sky,
## and an opening in one looks into the next. They aren't laid out anywhere: only the joins (JOINS) say what's beyond
## what. Under the oaks is a burrow; at the bottom of the burrow is a hole; and the hole comes out in the sky.
##
## New rooms: add one to ROOMS (cells, doors as [cell, face], look, and hue, its colour under 🧊) and join it in JOINS.

const GRAVITY := 9.8
const FALL_MAX := 9.0                    # a small leafy animal doesn't fall fast

const DAY := {"top": Color("4f94c4"), "low": Color("cfe0d2"), "trees": Color("3f6350"), "shade": Color("7f9aa0"), "ground": Color("6f8a3e"), "haze": 0.012}
const GOLD := {"top": Color("6aa2c0"), "low": Color("f0d9a4"), "trees": Color("8a6a34"), "shade": Color("a08a68"), "ground": Color("9a8238"), "haze": 0.014, "turn": 2.0}
const DEEP := {"top": Color("2f6a72"), "low": Color("8fb8a4"), "trees": Color("1f4a40"), "shade": Color("55807a"), "ground": Color("3f6a38"), "haze": 0.03, "sun": 0.35, "clouds": 0.1, "turn": 4.0}
const OPEN := {"top": Color("3f8ed8"), "low": Color("dcecf0"), "trees": Color("5a8258"), "shade": Color("94a8b0"), "ground": Color("8caa48"), "haze": 0.006, "clouds": 0.9, "turn": 1.0}
const PALE := {"top": Color("7aa6bc"), "low": Color("dfe6de"), "trees": Color("6a8480"), "shade": Color("8fa0a0"), "ground": Color("5f7a4a"), "haze": 0.02, "turn": 5.0}
const HIGH := {"top": Color("3a7ac0"), "low": Color("e4eef4"), "trees": Color("5f7f8c"), "shade": Color("93a8b8"), "ground": Color("7d9a5e"), "haze": 0.008, "clouds": 1.0, "turn": 3.0}
const SOIL := {"low": Color("33231a"), "shade": Color("b08a6a"), "shade_energy": 0.8, "ground": Color("8a6448"), "haze": 0.016}

const ROOMS := {
	"trailhead": {"title": "The trailhead", "hue": Color("b86bff"), "look": DAY, "trees": ["oak", "maple", "pine"], "brush": ["oak", "maple"],
		"cells": [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(1, 0, 1)],
		"doors": {"oaks": [Vector3i(2, 0, 0), "px"], "pond": [Vector3i(1, 0, 1), "pz"], "back": [Vector3i(0, 0, 0), "nx"]}},
	"oaks": {"title": "Under the oaks", "hue": Color("ff9a2e"), "look": GOLD, "trees": ["oak"], "brush": ["oak"],
		"cells": [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(2, 0, 1)],
		"doors": {"trail": [Vector3i(0, 0, 0), "nx"], "ferns": [Vector3i(2, 0, 1), "pz"], "roots": [Vector3i(1, 0, 0), "nz"]}},
	"ferns": {"title": "The fern dark", "hue": Color("4fd35a"), "look": DEEP, "trees": ["pine", "pine", "maple"], "brush": ["willow", "pine"],
		"cells": [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(1, 0, 1), Vector3i(2, 0, 1)],
		"doors": {"oaks": [Vector3i(0, 0, 0), "nx"], "clearing": [Vector3i(2, 0, 1), "px"]}},
	"clearing": {"title": "The lost pail", "hue": Color("ffd93b"), "look": OPEN, "trees": ["birch", "maple"], "brush": ["birch", "maple"], "feature": "bucket",
		"cells": [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(0, 0, 1), Vector3i(1, 0, 1)],
		"doors": {"ferns": [Vector3i(0, 0, 0), "nx"], "pond": [Vector3i(1, 0, 1), "pz"]}},
	"pond": {"title": "The still pool", "hue": Color("4a78ff"), "look": PALE, "trees": ["birch", "pine"], "brush": ["willow"], "feature": "pond",
		"cells": [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(0, 0, 1)],
		"doors": {"clearing": [Vector3i(0, 0, 1), "pz"], "trail": [Vector3i(2, 0, 0), "px"]}},
	"burrow": {"title": "A burrow", "hue": Color("2fd3e6"), "look": SOIL, "earth": true,
		"cells": [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(2, 0, 0), Vector3i(3, 0, 0)],
		"doors": {"up": [Vector3i(0, 0, 0), "nx"], "deeper": [Vector3i(3, 0, 0), "px"]}},
	"root": {"title": "The root room", "hue": Color("4fd35a"), "look": SOIL, "earth": true,
		"cells": [Vector3i(0, 0, 0), Vector3i(1, 0, 0), Vector3i(1, 0, 1), Vector3i(2, 0, 1)],
		"doors": {"up": [Vector3i(0, 0, 0), "nx"], "hole": [Vector3i(2, 0, 1), "ny"]}},
	"sky": {"title": "Out of the sky", "hue": Color("ff9a2e"), "look": HIGH, "trees": ["pine"], "brush": ["pine"], "feature": "leaves",
		"cells": [Vector3i(0, 0, 0), Vector3i(0, 1, 0), Vector3i(0, 2, 0), Vector3i(1, 0, 0)],
		"doors": {"fall": [Vector3i(0, 2, 0), "py"], "trail": [Vector3i(1, 0, 0), "px"]}},
}
const JOINS := [
	["trailhead", "oaks", "oaks", "trail"], ["oaks", "ferns", "ferns", "oaks"], ["ferns", "clearing", "clearing", "ferns"],
	["clearing", "pond", "pond", "clearing"], ["pond", "trail", "trailhead", "pond"], ["oaks", "roots", "burrow", "up"],
	["burrow", "deeper", "root", "up"], ["sky", "trail", "trailhead", "back"],
]
const FALLS := [["root", "hole", "sky", "fall"]]          # one way

var _grid: Node3D                         # the pieces' outlines (🧊)
var _grid_on := false
var _was_pitch := INF                     # how the camera was tipped before a fall


func title_text() -> String:
	return "The block woods"


func setup(g: Node3D) -> void:
	name = "BlockWoods"
	position = Vector3(0, -900, 0)
	super.setup(g)
	_corner_button("🧊", 1, func() -> void: fade(func() -> void:
		_grid_on = not _grid_on
		_outline(), 0.12, 0.25))


func start_habitat() -> String:
	return "trailhead"


func make_graph() -> T4DGraph:
	var g := T4DGraph.new()
	for id: String in ROOMS:
		var sockets := []
		for d: String in ROOMS[id]["doors"]:
			var at: Array = ROOMS[id]["doors"][d]
			var level: bool = not (at[1] as String) in ["py", "ny"]
			sockets.append(T4DSocket.on_face(d, at[0], at[1], BlockRoom.CELL, BlockRoom.DOOR,
				Vector2(0, (BlockRoom.DOOR.y - BlockRoom.CELL) * 0.5) if level else Vector2.ZERO, "walk" if level else "fall"))
		for wrong in g.add(id, T4DShape.make(ROOMS[id]["cells"], BlockRoom.CELL), sockets):
			_report("%s: %s" % [id, wrong])
	for j: Array in JOINS:
		_report(g.join_both(j[0], j[1], j[2], j[3]))
	for j: Array in FALLS:
		_report(g.join(j[0], j[1], j[2], j[3]))
	return g


func look_of(id: String) -> Dictionary:
	return ROOMS[id]["look"]


func make_habitat(id: String) -> Node3D:
	var made := BlockRoom.new()
	await made.build(id, ROOMS[id], world.graph.habitats[id]["shape"], world.graph.sockets_of(id))
	return made


func _lamplit() -> Array:
	return [SOIL]


func _samples() -> Node3D:
	var n := Node3D.new()
	var st := HabitatArt.begin()
	HabitatArt.mushroom(st, Vector3.ZERO, 1.0, Color.WHITE)
	n.add_child(HabitatArt.finish(st, HabitatArt.glowing()))
	BlockRoom.pail(n, Vector3.ZERO)
	return n


func whole() -> Array:
	var box := AABB(room().shape.centre_of(room().shape.cells[0]), Vector3.ZERO)
	for c in room().shape.cells:
		box = box.expand(room().shape.centre_of(c))
	return [room().to_global(box.get_center()), 24.0 + box.get_longest_axis_size()]


func room() -> BlockRoom:
	return world.node_of(world.active) as BlockRoom


func place_pet() -> void:
	put(12.0, 5.0, -PI * 0.5)                             # facing the oaks


## Stand at x, z in the habitat you're in, facing `facing`.
func put(x: float, z: float, facing: float) -> void:
	at = room().to_global(Vector3(x, room().floor_at(Vector2(x, z)), z))
	_was_pitch = INF
	_face(facing)


func _on_entered(habitat: String, from: String) -> void:
	super._on_entered(habitat, from)
	_outline()


func approach(socket_id: String) -> void:
	var f := world.graph.socket(world.active, socket_id).frame
	var out := f.basis.z if world.graph.socket(world.active, socket_id).kind == "walk" else Vector3.RIGHT
	var p := f.origin - out * 3.4
	put(p.x, p.z, atan2(-out.x, -out.z))


# ------------------------------------------------------------------ moving about
## Dropped into another room: where it was going is up there. (A tap on the way down is for when it lands.)
func carried() -> void:
	if _was_pitch != INF:
		goal = Vector3.INF


func move(wish: Vector3, speed: float, delta: float) -> void:
	var r := room()
	var p := r.to_local(at)
	var under := Vector2(p.x, p.z)
	if r.over_hole(under) or p.y > r.floor_at(under) + 1.5:   # falling: drift to the middle, and look down
		var well := r.sockets.filter(func(s: T4DSocket) -> bool: return s.kind == "fall")
		if not well.is_empty():
			var mid: Vector3 = (well[0] as T4DSocket).frame.origin - p
			wish = Vector3(mid.x, 0, mid.z).limit_length(1.0)
		_was_pitch = pitch if _was_pitch == INF else _was_pitch
		pitch = lerpf(pitch, -1.25, clampf(delta * 7.0, 0.0, 1.0))
	elif _was_pitch != INF:                              # down: look ahead again
		pitch = move_toward(pitch, _was_pitch, delta * 1.4)
		if is_equal_approx(pitch, _was_pitch) or _since_look < 0.1:
			_was_pitch = INF
	var level := Vector3(vel.x, 0, vel.z).lerp(wish * speed, clampf(delta * 8.0, 0.0, 1.0))
	var open := r.sockets.filter(func(s: T4DSocket) -> bool: return s.kind == "walk" and world.is_passable(s.id))
	var berth := maxf(GIRTH, r.berth + 0.02)             # (the camera over it has to be clear of the wall too)
	var up := Vector3(0, maxf(-p.y, 0.0) + berth + 0.1, 0)   # (in a hollow, its middle is still over the floor of the cell)
	var to := r.shape.slide(p + up, p + up + level * delta, berth, open) - up if p.y > -0.4 else p
	for s: Array in r.stones:                            # round what's in the way
		var off := Vector2(to.x, to.z) - (s[0] as Vector2)
		var gap: float = s[1] + GIRTH * 0.8
		if off.length() < gap and p.y < 2.0:
			off = off.normalized() * gap if off.length() > 0.01 else Vector2(gap, 0)
			var pushed := Vector3(s[0].x + off.x, to.y, s[0].y + off.y)
			if r.shape.is_free(pushed + up, berth, open):
				to = pushed
			else:
				to = Vector3(p.x, to.y, p.z)
	if delta > 0.0:
		vel.x = (to.x - p.x) / delta
		vel.z = (to.z - p.z) / delta
	var here := Vector2(to.x, to.z)
	var ground := r.floor_at(here)
	var hole := r.hole_at(here)
	if hole != "" and world.is_passable(hole):
		ground = -INF
	if p.y > ground + 0.35 or ground == -INF:
		vel.y = maxf(vel.y - GRAVITY * delta, -FALL_MAX)
		to.y = p.y + vel.y * delta
		if to.y <= ground:
			to.y = ground
			if vel.y < -4.0:
				pet.tap()                                # thump
			vel.y = 0.0
	else:
		to.y = lerpf(p.y, ground, clampf(delta * 14.0, 0.0, 1.0))
		vel.y = 0.0
	at = r.to_global(to)


func camera_reach(pivot: Vector3, want: Vector3) -> float:
	var r := room()
	var through := r.sockets.filter(func(s: T4DSocket) -> bool: return not world.beyond(s.id).is_empty())
	return r.shape.reach(r.to_local(pivot), r.to_local(want), r.berth, through)


func ground_under(from: Vector3, dir: Vector3) -> Vector3:
	var r := room()
	var best := INF
	var out := Vector3.INF
	if dir.y < -0.02:
		best = (from.y - r.global_position.y) / -dir.y
		out = from + dir * best
	for s: T4DSocket in r.sockets:                       # through an opening: go on in, a few steps
		var f := world.socket_frame(world.active, s.id)
		var facing := dir.dot(f.basis.z)
		if facing < 0.05 or world.graph.edge(world.active, s.id).is_empty():
			continue                                     # (if it isn't built yet: it waits there until it is)
		var t := (f.origin - from).dot(f.basis.z) / facing
		if t > 0.0 and t < best and s.in_line(r.to_local(from + dir * t)):
			best = t
			out = f.origin + f.basis.z * (3.0 if s.kind == "walk" else 0.0)
	return out


# ------------------------------------------------------------------ the pieces, drawn (🧊)
func _outline() -> void:
	if _grid != null:
		_grid.queue_free()
		_grid = null
	if not _grid_on:
		return
	_grid = Node3D.new()
	add_child(_grid)
	for h: String in world.residents():
		if not world.is_ready_for(h):
			continue
		var st := HabitatArt.begin()
		var shape: T4DShape = world.graph.habitats[h]["shape"]
		for c in shape.cells:
			for f: String in T4DFrame.FACES:
				if shape.has(c + (T4DFrame.FACES[f] as Vector3i)):
					continue
				var fr := T4DFrame.of_face(c, f, BlockRoom.CELL)
				var e := BlockRoom.CELL * 0.5
				var q := [fr * Vector3(-e, -e, -0.05), fr * Vector3(e, -e, -0.05), fr * Vector3(e, e, -0.05), fr * Vector3(-e, e, -0.05)]
				for k in range(4):
					TreeFactory.add_limb(st, q[k], q[(k + 1) % 4], 0.06, 0.06, ROOMS[h]["hue"])
		var n := HabitatArt.finish(st, HabitatArt.glowing())
		_grid.add_child(n)
		n.global_position = world.node_of(h).global_position
