class_name T4DGraph
extends RefCounted

## Which opening leads where. This is the world: habitats have no place in a bigger map, only joins. Every join is one
## way; join_both() makes the pair. Loops, shortcuts and a habitat joined to itself are all fine.

var habitats := {}                       # id -> {"shape": T4DShape or null, "sockets": {id: T4DSocket}}
var _edges := {}                         # "habitat/socket" -> {id, from, from_socket, to, to_socket, open}


## Adds a habitat, or returns what's wrong with it and adds nothing.
func add(id: String, shape: T4DShape, sockets: Array) -> PackedStringArray:
	var bad: PackedStringArray = []
	if habitats.has(id):
		bad.append("%s is listed twice" % id)
	if shape != null:
		bad.append_array(shape.problems(sockets))
	else:
		for s: T4DSocket in sockets:
			if not T4DFrame.is_rigid(s.frame):
				bad.append("socket %s is mirrored or stretched" % s.id)
	if bad.is_empty():
		var by_id := {}
		for s: T4DSocket in sockets:
			by_id[s.id] = s
		habitats[id] = {"shape": shape, "sockets": by_id}
	return bad


func socket(habitat: String, id: String) -> T4DSocket:
	return habitats[habitat]["sockets"].get(id) if habitats.has(habitat) else null


func sockets_of(habitat: String) -> Array:
	return habitats[habitat]["sockets"].values()


## Join one opening to another, one way. Returns what's wrong, or "" when joined.
func join(from: String, from_socket: String, to: String, to_socket: String) -> String:
	var a := socket(from, from_socket)
	var b := socket(to, to_socket)
	if a == null or b == null:
		return "%s/%s to %s/%s: no such socket" % [from, from_socket, to, to_socket]
	if a.kind != b.kind:
		return "%s/%s to %s/%s: %s doesn't fit %s" % [from, from_socket, to, to_socket, a.kind, b.kind]
	if not a.size.is_equal_approx(b.size):
		return "%s/%s to %s/%s: the openings are different sizes" % [from, from_socket, to, to_socket]
	var key := from + "/" + from_socket
	if _edges.has(key):
		return "%s already leads somewhere" % key
	_edges[key] = {"id": "%s>%s/%s" % [key, to, to_socket], "from": from, "from_socket": from_socket, "to": to, "to_socket": to_socket, "open": true}
	return ""


func join_both(a: String, a_socket: String, b: String, b_socket: String) -> String:
	var wrong := join(a, a_socket, b, b_socket)
	if wrong != "":
		return wrong
	wrong = join(b, b_socket, a, a_socket)
	if wrong != "":
		_edges.erase(a + "/" + a_socket)
	return wrong


## Where an opening leads ({} if nowhere, or shut).
func edge(habitat: String, socket_id: String) -> Dictionary:
	var e: Dictionary = _edges.get(habitat + "/" + socket_id, {})
	return e if not e.is_empty() and e["open"] else {}


func set_open(habitat: String, socket_id: String, open: bool) -> void:
	_edges[habitat + "/" + socket_id]["open"] = open


func neighbours(habitat: String) -> Array[String]:
	var out: Array[String] = []
	for s: String in habitats[habitat]["sockets"]:
		var e := edge(habitat, s)
		if not e.is_empty() and not out.has(e["to"]):
			out.append(e["to"])
	return out


## The fewest openings from one habitat to another, as edges ([] if there's no way, or you're there).
func route(from: String, to: String) -> Array:
	var came := {from: {}}
	var queue := [from]
	while not queue.is_empty():
		var h: String = queue.pop_front()
		if h == to:
			var path := []
			while not (came[h] as Dictionary).is_empty():
				path.push_front(came[h])
				h = came[h]["from"]
			return path
		for s: String in habitats[h]["sockets"]:
			var e := edge(h, s)
			if not e.is_empty() and not came.has(e["to"]):
				came[e["to"]] = e
				queue.append(e["to"])
	return []
