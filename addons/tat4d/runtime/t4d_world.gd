class_name T4DWorld
extends Node3D

## Keeps the habitat you're in and the ones next to it, and carries a traveller between them.
##
## Every habitat is built around its own origin and stands in its own slot, far from the others, so they never meet:
## where a slot is means nothing. The host gives a `builder`: a Callable that takes a habitat id and returns its Node3D
## (it may await). A crossing happens once, only into a habitat that is ready, and always leaves the traveller in
## exactly one habitat.
##
## Ready means: built, in the tree, and nothing wrong by the host's own `ready_check`, if it gives one. A host that
## works movement out from shapes needs no more than built. A host with physics bodies must give a check that finds
## the habitat's colliders (see T4DProbe): a habitat that is only loaded has no floor yet.

signal entered(habitat: String, from: String)
signal refused(edge_id: String, why: String)
signal built(habitat: String)
signal evicted(habitat: String)

const SLOT := 400.0
## The traveller changes habitat this far past the plane, once all of it is through (the portal draws that stretch).
const COMMIT := 0.8

var id := "world"                        # names this world in addresses
var graph: T4DGraph
var builder: Callable
var ready_check: Callable                # optional: func(habitat: String, node: Node3D) -> String, "" or what's missing
var active := ""
var came := {}                           # the last crossing: {edge, map, epoch}; its source stays built
var crossings := 0
var _resident := {}                      # id -> {"node": Node3D (null while building), "slot": int}
var _building := ""


func node_of(habitat: String) -> Node3D:
	return _resident[habitat]["node"] if _resident.has(habitat) else null


## Why a traveller can't be in this habitat yet, in words, or "" when it can.
func why_not_ready(habitat: String) -> String:
	var node := node_of(habitat)
	if node == null:
		return "not built yet"
	if not node.is_inside_tree():
		return "not in the world yet"
	return ready_check.call(habitat, node) if ready_check.is_valid() else ""


func is_ready_for(habitat: String) -> bool:
	return why_not_ready(habitat) == ""


func residents() -> Array:
	return _resident.keys()


## Go straight to a habitat (the start of a visit). Everything else is let go.
func open(habitat: String) -> void:
	came = {}
	active = habitat
	await _build(habitat)
	tidy()


## Build the next neighbour that isn't there yet, one at a time. Call it every frame; it returns at once if there's
## nothing to do.
func prepare(first := "") -> void:
	if active == "" or _building != "":
		return
	var want := graph.neighbours(active)
	if want.has(first):
		want.erase(first)
		want.push_front(first)
	for h: String in want:
		if not _resident.has(h):
			await _build(h)
			return


func _build(habitat: String) -> void:
	if _resident.has(habitat):
		while node_of(habitat) == null:                  # it's being built already
			await built
		return
	var used := {}
	for r: Dictionary in _resident.values():
		used[r["slot"]] = true
	var slot := 0
	while used.has(slot):
		slot += 1
	_resident[habitat] = {"node": null, "slot": slot}
	_building = habitat
	var node: Node3D = await builder.call(habitat)
	_building = ""
	node.position = Vector3(slot * SLOT, 0, 0)
	add_child(node)
	_resident[habitat]["node"] = node
	built.emit(habitat)


## Let go of everything but where you are, where you came from and what's next to you.
func tidy() -> void:
	var keep := {active: true}
	if not came.is_empty():
		keep[came["edge"]["from"]] = true
	for h: String in graph.neighbours(active):
		keep[h] = true
	for h: String in _resident.keys():
		if not keep.has(h) and _resident[h]["node"] != null:
			(_resident[h]["node"] as Node3D).queue_free()
			_resident.erase(h)
			evicted.emit(h)


func socket_frame(habitat: String, socket_id: String) -> Transform3D:
	return node_of(habitat).global_transform * graph.socket(habitat, socket_id).frame


## What carries things in the edge's source to where they are in its destination (both must be built).
func map_of(edge: Dictionary) -> Transform3D:
	return T4DFrame.between(socket_frame(edge["from"], edge["from_socket"]), socket_frame(edge["to"], edge["to_socket"]))


## The address of a pose in the scene: which habitat (the active one, unless you say) and where in its own space.
func address_of(global: Transform3D, habitat := "") -> T4DAddress:
	if habitat == "":
		habitat = active
	return T4DAddress.make(id, habitat, node_of(habitat).global_transform.affine_inverse() * global)


## Where an address is in the scene right now (its habitat must be built).
func placed(address: T4DAddress) -> Transform3D:
	return node_of(address.habitat).global_transform * address.pose


## Through an opening (of the active habitat, unless you say) to what's on the other side: {habitat, socket, map}, or {}.
## The way you came in counts even if you can't go back through it.
func beyond(socket_id: String, habitat := "") -> Dictionary:
	if habitat == "":
		habitat = active
	var e := graph.edge(habitat, socket_id)
	if not e.is_empty() and is_ready_for(e["to"]):
		return {"habitat": e["to"], "socket": e["to_socket"], "map": map_of(e)}
	if not came.is_empty() and came["edge"]["to"] == habitat and came["edge"]["to_socket"] == socket_id and is_ready_for(came["edge"]["from"]):
		return {"habitat": came["edge"]["from"], "socket": came["edge"]["from_socket"], "map": map_of(came["edge"]).affine_inverse()}
	return {}


## Did a traveller moving from `was` to `now` (global) go through an opening? If so it is in the next habitat from now on:
## returns {edge, map}, and the host moves its body, velocity and camera by `map`. Otherwise {}.
func travel(was: Vector3, now: Vector3) -> Dictionary:
	for s: T4DSocket in graph.sockets_of(active):
		var inv := socket_frame(active, s.id).affine_inverse()
		var a := inv * was
		var b := inv * now
		if a.z >= COMMIT or b.z < COMMIT:
			continue
		var hit := a.lerp(b, (COMMIT - a.z) / (b.z - a.z))   # where it met the plane, however fast it was going
		if absf(hit.x) > s.size.x * 0.5 or absf(hit.y) > s.size.y * 0.5:
			continue
		var e := graph.edge(active, s.id)
		if e.is_empty():
			continue
		var why := why_not_ready(e["to"])
		if why != "":
			refused.emit(e["id"], why)                       # nothing has changed: the traveller is where it was
			return {}
		var map := map_of(e)
		var from := active
		active = e["to"]
		crossings += 1
		came = {"edge": e, "map": map, "epoch": crossings}
		tidy()
		entered.emit(active, from)
		return came
	return {}


## Is this opening somewhere you can go right now?
func is_passable(socket_id: String) -> bool:
	var e := graph.edge(active, socket_id)
	return not e.is_empty() and is_ready_for(e["to"])
