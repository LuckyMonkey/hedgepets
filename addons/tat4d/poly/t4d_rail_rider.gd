class_name T4DRailRider
extends RefCounted

## Something following a route along the rails (T4DPolyMap.route): a pet with somewhere to go, a camera on a ride, or
## a far-off creature that is only a place on a rail until someone is near enough to see it.
##
## All it keeps is which step of the route it is on and how many metres along. From that it gives a place and a
## heading in the current world's own space, and the address of the cube it is in. At a port it asks `gate` whether
## it may go through; if not it waits there, in the world it is in, and nothing changes.
##
## A player is never one of these (the runbook, 3.4: a rail is a guide, not a track a player is locked to).

var map: T4DPolyMap
var route := {}
var step := 0
var s := 0.0                             # metres along the current step
var world := ""
var crossings := 0
var waiting := ""                        # why it is held at a port, or ""
var travelled := 0.0


func _init(map_: T4DPolyMap = null, route_: Dictionary = {}) -> void:
	map = map_
	route = route_
	if not route.is_empty():
		world = route["worlds"][0]


func steps() -> Array:
	return route.get("steps", [])


func done() -> bool:
	return step >= steps().size()


## The step it is on, or the last rail it was on once it has arrived.
func _rail_step() -> Dictionary:
	var all := steps()
	var i := mini(step, all.size() - 1)
	while i >= 0 and all[i].has("cross"):
		i -= 1
	return all[i] if i >= 0 else {}


## Where it is: {"world", "cube": Vector3i, "pos": Vector3, "dir": Vector3} in the world's own metres, or {} with no route.
func pose() -> Dictionary:
	var st := _rail_step()
	if st.is_empty():
		return {}
	var def := map.def_of(st["world"])
	var along: float = s if not done() and steps()[step] == st else st["length"]
	var at := def.on_rail(st["rail"], along if st["forward"] else st["length"] - along)
	return {"world": st["world"], "cube": def.cube_of_rail(st["rail"]), "pos": at["pos"], "dir": at["dir"] if st["forward"] else -(at["dir"] as Vector3)}


func address() -> T4DPolyAddress:
	var p := pose()
	return T4DPolyAddress.make(p["world"], p["cube"], "", Vector2i.ZERO, map.universe) if not p.is_empty() else null


## The port it will go out through next, as {"edge", "metres": how far along the rails}, or {}.
func next_crossing() -> Dictionary:
	var dist := -s
	for i in range(step, steps().size()):
		var st: Dictionary = steps()[i]
		if st.has("cross"):
			return {"edge": st["cross"], "metres": maxf(dist, 0.0)}
		dist += st["length"]
	return {}


## Go `metres` further. `gate` is func(world: String, cube: Vector3i, edge: Dictionary) -> String, asked before it
## goes into another cube: "" to let it in, or why not. `edge` is the join it would go through, or {} when the cube is
## the next one of the same world (through a seam). Returns what happened, in order: {"crossed": edge, "map"} for every
## port gone through and {"held": edge or {}, "why"} if it was stopped. Its place never jumps except by a crossing's map.
func advance(metres: float, gate := Callable()) -> Array:
	var events := []
	waiting = ""
	while not done():
		var st: Dictionary = steps()[step]
		var e: Dictionary = st.get("cross", {})
		var why := ""
		if not e.is_empty():
			why = gate.call(e["to"], map.def_of(e["to"]).ports[e["to_port"]]["cell"], e) if gate.is_valid() else ""
		if why != "":
			waiting = why
			events.append({"held": e, "why": why})
			return events
		if not e.is_empty():
			world = e["to"]
			crossings += 1
			step += 1
			s = 0.0
			events.append({"crossed": e, "map": map.map_of(e)})
			continue
		var left: float = st["length"] - s
		if metres < left:
			s += metres
			travelled += metres
			return events
		travelled += left
		s = st["length"]                                 # at the end of this rail: on a seam, a port or a junction
		if step + 1 < steps().size() and not steps()[step + 1].has("cross") and gate.is_valid():
			var next: Dictionary = steps()[step + 1]
			var cube := map.def_of(next["world"]).cube_of_rail(next["rail"])
			if cube != map.def_of(st["world"]).cube_of_rail(st["rail"]):
				why = gate.call(next["world"], cube, {})
				if why != "":
					waiting = why
					events.append({"held": {}, "why": why})
					return events
		metres -= left
		step += 1
		s = 0.0
	return events
