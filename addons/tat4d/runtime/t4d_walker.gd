class_name T4DWalker
extends CharacterBody3D

## Somebody in a T4DWalkWorld: on foot everywhere, and on the rails between stations. They board at a station, and get
## off at one: while the cart is moving there is no getting off, and away from a station there is nothing to board.
## The feet are at the node's origin. A host sets `wish` (which way to walk, level, length 0 to 1) and draws them.

signal boarded(station: Dictionary)
signal left(station: Dictionary)

enum { WALK, BOARDING, RIDE, LEAVING }

const RADIUS := 0.4
const TALL := 1.2
const GRAVITY := 12.0
const PUSH := 30.0                       # how quickly walking gets up to speed (m/s2)
const HAUL := 4.0                        # ...and a cart
const STEP_ACROSS := 0.5                 # seconds between the pad and the cart
const DWELL := 2.5                       # how long a cart waits at a station on its way

var world: T4DWalkWorld
var mode := WALK
var wish := Vector3.ZERO
var walk_speed := 5.0
var ride_speed := 8.0
var heading := Vector3.FORWARD           # which way they face (level)
var station := {}                        # where the cart is standing, or {} while it moves
var bound := {}                          # the station the cart is going to
var held := ""                           # why the cart is waiting between stations, or ""
var safe := Vector3.ZERO                 # the last place they stood
var rider: T4DRailRider
var pace := 0.0                          # the cart's speed now
var _stops := []                         # [{"metres" from where it set off, "station"}]
var _t := 0.0
var _from := Vector3.ZERO


func _init() -> void:
	name = "Walker"
	var c := CollisionShape3D.new()
	c.shape = CapsuleShape3D.new()
	c.shape.radius = RADIUS
	c.shape.height = TALL
	c.position.y = TALL * 0.5
	add_child(c)


func put(pos: Vector3, dir: Vector3) -> void:
	mode = WALK
	station = {}
	bound = {}
	rider = null
	velocity = Vector3.ZERO
	global_position = pos
	safe = pos
	heading = dir


func on_foot() -> bool:
	return mode == WALK


## The station they could board at from where they stand, or {}.
func can_board() -> Dictionary:
	return world.station_near(global_position) if mode == WALK else {}


## Get on at the station they are standing at, bound for another (its address). "" or why not.
func board(address: String) -> String:
	if mode != WALK:
		return "you are already on the rails"
	var at := world.station_near(global_position)
	if at.is_empty():
		return "you can only board at a station"
	var why := _bind(at, address)
	if why != "":
		return why
	mode = BOARDING
	_t = 0.0
	_from = global_position
	velocity = Vector3.ZERO
	station = at
	return ""


func _bind(at: Dictionary, address: String) -> String:
	var to := world.station_at(address)
	if to.is_empty():
		return "there is no station called %s" % address
	if to == at:
		return "you are at %s" % at["name"]
	var way := world.line(at, to)
	if way.is_empty():
		return "no rails lead from %s to %s" % [at["name"], to["name"]]
	bound = to
	rider = T4DRailRider.new(world.map, way)
	_stops = []
	var metres := 0.0
	for st: Dictionary in way["steps"]:
		if st.has("cross"):
			continue
		metres += st["length"]
		var r: Dictionary = world.map.def_of(st["world"]).rails[st["rail"]]
		for s: Dictionary in world.stations:
			if s["world"] == st["world"] and s["node"] == (r["b"] if st["forward"] else r["a"]):
				_stops.append({"metres": metres, "station": s})
	return ""


## Get off. Only where the cart is standing at a station. "" or why not.
func leave() -> String:
	if mode == WALK or mode == LEAVING:
		return "you are on foot"
	if station.is_empty() or mode == BOARDING:
		return "you can only get off at a station; the next is %s" % (next_stop()["station"]["name"] if not next_stop().is_empty() else bound["name"])
	mode = LEAVING
	_t = 0.0
	_from = global_position
	return ""


func next_stop() -> Dictionary:
	if rider != null:
		for s: Dictionary in _stops:
			if s["metres"] > rider.travelled + 0.02:
				return s
	return {}


func _physics_process(delta: float) -> void:
	if world == null or world.map == null or world.here == "":
		return
	match mode:
		WALK:
			_walk(delta)
		RIDE:
			_ride(delta)
		_:
			_step_across(delta)
	world.follow(global_position)


func _walk(delta: float) -> void:
	if not world.is_ready_cube(world.here):
		return                                           # nothing to stand on yet
	var level := Vector3(velocity.x, 0, velocity.z).move_toward(wish.limit_length(1.0) * walk_speed, PUSH * delta)
	velocity = level + Vector3.UP * (velocity.y - GRAVITY * delta)
	move_and_slide()
	if level.length() > 0.3:
		heading = level.normalized()
	if is_on_floor():
		safe = global_position
	elif global_position.y < safe.y - 6.0:               # never seen to happen; better than falling for ever
		push_error("fell out of %s" % world.here)
		put(safe + Vector3.UP * 0.2, heading)


## From the pad to the cart, or back: a little hop, no jump.
func _step_across(delta: float) -> void:
	_t = minf(_t + delta / STEP_ACROSS, 1.0)
	var to: Vector3 = station["track"] if mode == BOARDING else station["pad"]
	var e := smoothstep(0.0, 1.0, _t)
	if mode == BOARDING:                                 # turn to face the way it will go
		var first := rider.pose()
		var ahead: Vector3 = world.place_of(first["world"]).basis * (first["dir"] as Vector3)
		var turn := heading.signed_angle_to(ahead, Vector3.UP)
		heading = heading.rotated(Vector3.UP, turn * minf(delta * 8.0, 1.0)) if _t < 1.0 else ahead
	global_position = _from.lerp(to, e) + Vector3.UP * sin(e * PI) * 0.5
	if _t < 1.0:
		return
	if mode == BOARDING:
		mode = RIDE
		_t = 0.0
		pace = 0.0
		boarded.emit(station)
	else:
		var at := station
		put(at["pad"], heading)
		left.emit(at)


func _ride(delta: float) -> void:
	if not station.is_empty():
		_t += delta
		if station == bound:                              # as far as it goes: everybody off
			leave()
			return
		if _t < (DWELL if rider.travelled > 0.0 else 0.2):
			return
		station = {}
	var stop := next_stop()
	var left_to_go: float = stop["metres"] - rider.travelled
	pace = minf(move_toward(pace, ride_speed, HAUL * delta), sqrt(2.0 * HAUL * left_to_go) + 0.1)
	var before := rider.travelled
	rider.advance(minf(pace * delta, left_to_go), func(w: String, cube: Vector3i, _e: Dictionary) -> String: return world.why_shut(w, cube))
	held = rider.waiting
	if held != "":
		pace = 0.0
	var p := rider.pose()
	global_position = world.on_track(p["world"], p["pos"])
	heading = world.place_of(p["world"]).basis * (p["dir"] as Vector3)
	if stop["metres"] - rider.travelled <= 0.02 and rider.travelled > before:
		station = stop["station"]
		_t = 0.0
		pace = 0.0
