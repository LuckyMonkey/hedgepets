class_name T4DPolyMap
extends RefCounted

## One map: worlds placed and fitted (T4DFit), plus any joins written by hand between ports the fit left open (a join
## that ordinary space could not hold: the runbook's arbitrary edges). It gives the one-way edges, a T4DGraph of them,
## and the way along the rails from any node of any world to any other.
##
##   {"schema_version": 1, "map_id": "chain", "graph_revision": "polydemo-000001",
##    "placements": [{"world": "i1", "definition": "piece_i", "rot": "pxpy", "at": [0, 0, 0]}, ...],
##    "links": [{"from": ["o1", "down"], "to": ["k1", "up"], "both": false}],
##    "entry_points": [{"world": "i1", "port": "w"}],
##    "rules": "walk",                  optional: a map somebody walks in. T4DPlacement's checks must pass, or it is refused
##    "edges": ["i1/e>t1/w", ...]}      what the publisher worked out; a reader that works out anything else refuses the map

var id := ""
var revision := ""
var universe := ""
var where := {}                          # world -> {def: T4DPolyDef, rot, at}
var edges := {}                          # "world/port" -> {id, from, from_port, to, to_port, turn, kind: "fit" | "link"}
var capped := []                         # {world, port, why}
var faces := []
var entries := []                        # {world, port}
var graph := T4DGraph.new()
var rules := ""                          # "walk", or "" for no more than fitting asks
var problems: PackedStringArray = []


static func from_dict(d: Variant, defs: Dictionary, universe_ := "") -> T4DPolyMap:
	var m := T4DPolyMap.new()
	m.universe = universe_
	m._read(d, defs)
	return m


func _read(d: Variant, defs: Dictionary) -> void:
	if not d is Dictionary or int(d.get("schema_version", 0)) != 1:
		problems.append("not a map (schema 1)")
		return
	id = str(d.get("map_id", ""))
	revision = str(d.get("graph_revision", ""))
	if not T4DPolyAddress.is_id(id) or not T4DPolyAddress.is_id(revision):
		problems.append("map_id or graph_revision is not a plain name")
	var fit := T4DFit.fit(defs, d.get("placements"))
	problems.append_array(fit["problems"])
	if not problems.is_empty():
		return
	where = fit["where"]
	faces = fit["faces"]
	capped = fit["capped"]
	for w: String in where:
		var def: T4DPolyDef = where[w]["def"]
		problems.append_array(graph.add(w, def.shape, def.sockets()))
	for j: Dictionary in fit["joins"]:
		if j["a_to_b"]:
			_edge(j["a"], j["a_port"], j["b"], j["b_port"], j["turn"], "fit")
		if j["b_to_a"]:
			_edge(j["b"], j["b_port"], j["a"], j["a_port"], j["turn_back"], "fit")
	var links: Variant = d.get("links", [])
	for l: Variant in (links if links is Array else []):
		var from: Variant = l.get("from") if l is Dictionary else null
		var to: Variant = l.get("to") if l is Dictionary else null
		if not (from is Array and from.size() == 2 and to is Array and to.size() == 2 and _port(str(from[0]), str(from[1])) and _port(str(to[0]), str(to[1]))):
			problems.append("a link names a port that isn't there")
			continue
		var both := bool(l.get("both", false))
		var ends := [[str(from[0]), str(from[1])], [str(to[0]), str(to[1])]]
		var ok := true
		for e: Array in ends:
			if _cap_of(e[0], e[1]) != "open":
				problems.append("link at %s/%s: only a port with nothing against it can be linked by hand" % e)
				ok = false
		var a: Dictionary = (where[ends[0][0]]["def"] as T4DPolyDef).ports[ends[0][1]]
		var b: Dictionary = (where[ends[1][0]]["def"] as T4DPolyDef).ports[ends[1][1]]
		if ok and (a["flow"] == "in" or b["flow"] == "out" or (both and (a["flow"] != "both" or b["flow"] != "both"))):
			problems.append("link %s/%s to %s/%s goes against the ports' flow" % [ends[0][0], ends[0][1], ends[1][0], ends[1][1]])
			ok = false
		if ok:
			_edge(ends[0][0], ends[0][1], ends[1][0], ends[1][1], 0, "link")
			if both:
				_edge(ends[1][0], ends[1][1], ends[0][0], ends[0][1], 0, "link")
			for e: Array in ends:
				capped = capped.filter(func(c: Dictionary) -> bool: return not (c["world"] == e[0] and c["port"] == e[1]))
	var raw_entries: Variant = d.get("entry_points", [])
	for e: Variant in (raw_entries if raw_entries is Array else []):
		if e is Dictionary and _port(str(e.get("world", "")), str(e.get("port", ""))):
			entries.append({"world": str(e["world"]), "port": str(e["port"])})
		else:
			problems.append("an entry point names a port that isn't there")
	if entries.is_empty():
		problems.append("no entry point")
	rules = str(d.get("rules", ""))
	if rules == "walk":
		problems.append_array(T4DPlacement.problems(self))
	elif rules != "":
		problems.append("rules this reader does not know: %s" % rules)
	if d.has("edges"):
		var said: Array = (d["edges"] as Array).duplicate() if d["edges"] is Array else []
		var mine := edge_ids()
		said.sort()
		if said != mine:
			problems.append("the map's edges are not what its placements and links give (%d listed, %d worked out)" % [said.size(), mine.size()])


func _port(world: String, port: String) -> bool:
	return where.has(world) and (where[world]["def"] as T4DPolyDef).ports.has(port)


func _cap_of(world: String, port: String) -> String:
	for c: Dictionary in capped:
		if c["world"] == world and c["port"] == port:
			return c["why"]
	return ""


func _edge(from: String, from_port: String, to: String, to_port: String, turn: int, kind: String) -> void:
	var wrong := graph.join(from, from_port, to, to_port)
	if wrong != "":
		problems.append(wrong)
		return
	edges[from + "/" + from_port] = {"id": "%s/%s>%s/%s" % [from, from_port, to, to_port], "from": from, "from_port": from_port,
		"to": to, "to_port": to_port, "turn": turn, "kind": kind}


func edge_ids() -> Array:
	var out := []
	for k: String in edges:
		out.append(edges[k]["id"])
	out.sort()
	return out


func def_of(world: String) -> T4DPolyDef:
	return where[world]["def"]


## The edge out of a port, or {} (capped, or in only).
func edge(world: String, port: String) -> Dictionary:
	return edges.get(world + "/" + port, {})


## Why a port leads nowhere, in words ("" if it does lead somewhere, or only lets things in).
func why_capped(world: String, port: String) -> String:
	var why := _cap_of(world, port)
	return T4DFit.CAPS.get(why, "")


func address(world: String, node: String) -> T4DPolyAddress:
	return def_of(world).address_of(node, world, universe)


## The node an address names: {"world", "node"}, or {}.
func find(a: T4DPolyAddress) -> Dictionary:
	if a == null or not where.has(a.world) or not a.has_cube:
		return {}
	var n := def_of(a.world).node_at(a)
	return {"world": a.world, "node": n} if n != "" else {}


## What carries a pose in the edge's source world to where it is in its destination (each in its world's own space).
func map_of(e: Dictionary) -> Transform3D:
	return T4DFit.between(def_of(e["from"]).socket_of(e["from_port"]).frame, def_of(e["to"]).socket_of(e["to_port"]).frame, e["turn"])


## The shortest way along the rails from one node to another, through as many worlds as it takes:
## {"steps": [...], "length": metres, "worlds": [in order]}, or {} if there is none. A step is either
##   {"world", "rail", "forward", "length"}     along one rail (forward: from its a end to its b end)
##   {"cross": edge}                            out through a port into the next world
## By measured length along the rails only (the runbook, 3.5: no straight-line guessing across joins).
func route(from: T4DPolyAddress, to: T4DPolyAddress) -> Dictionary:
	var start := find(from)
	var goal := find(to)
	if start.is_empty() or goal.is_empty():
		return {}
	var first: String = start["world"] + "|" + start["node"]
	var last: String = goal["world"] + "|" + goal["node"]
	var best := {first: 0.0}
	var came := {}
	var open := [first]
	var done := {}
	while not open.is_empty():
		var at := ""
		for n: String in open:
			if at == "" or best[n] < best[at] or (best[n] == best[at] and n < at):
				at = n
		open.erase(at)
		if at == last:
			break
		done[at] = true
		var w := at.get_slice("|", 0)
		var node := at.get_slice("|", 1)
		var def := def_of(w)
		var nexts := []
		for rid: String in def.rails_at(node):
			var r: Dictionary = def.rails[rid]
			var forward: bool = r["a"] == node
			if forward or not r["one_way"]:
				nexts.append([w + "|" + (r["b"] if forward else r["a"]), r["length"], {"world": w, "rail": rid, "forward": forward, "length": r["length"]}])
		var e := edge(w, node)
		if not e.is_empty():
			nexts.append([e["to"] + "|" + e["to_port"], 0.0, {"cross": e}])
		for nx: Array in nexts:
			var cost: float = best[at] + nx[1]
			if not done.has(nx[0]) and (not best.has(nx[0]) or cost < best[nx[0]]):
				best[nx[0]] = cost
				came[nx[0]] = [at, nx[2]]
				if not open.has(nx[0]):
					open.append(nx[0])
	if first != last and not came.has(last):
		return {}
	var steps := []
	var n := last
	while n != first:
		steps.push_front(came[n][1])
		n = came[n][0]
	var worlds := [start["world"]]
	for s: Dictionary in steps:
		if s.has("cross"):
			worlds.append(s["cross"]["to"])
	return {"steps": steps, "length": best[last], "worlds": worlds}


## The way for something that rides: like route(), but it never turns round on the spot or takes a kink. It goes from
## one rail to the next only where the heading carries on (through a seam, a port, or a junction with a dir), so what
## follows it has no jump in heading anywhere. {} when there is no such way.
func ride(from: T4DPolyAddress, to: T4DPolyAddress) -> Dictionary:
	var start := find(from)
	var goal := find(to)
	if start.is_empty() or goal.is_empty() or start == goal:
		return {}
	var best := {}
	var came := {}                                       # "world|rail|+" -> ["the one before" or "", [steps to get onto it]]
	var open := []
	var done := {}
	for l: Array in _leaving(start["world"], start["node"]):
		best[l[0]] = l[1]["length"]
		came[l[0]] = ["", [l[1]]]
		open.append(l[0])
	var last := ""
	while not open.is_empty():
		var at := ""
		for k: String in open:
			if at == "" or best[k] < best[at] or (best[k] == best[at] and k < at):
				at = k
		open.erase(at)
		done[at] = true
		var step: Dictionary = came[at][1][-1]
		var w: String = step["world"]
		var r: Dictionary = def_of(w).rails[step["rail"]]
		var node: String = r["b"] if step["forward"] else r["a"]
		if w == goal["world"] and node == goal["node"]:
			last = at
			break
		var heading := _heading(step, 1.0)
		var e := edge(w, node)
		var through := []
		if not e.is_empty():
			w = e["to"]
			node = e["to_port"]
			heading = map_of(e).basis * heading
			through = [{"cross": e}]
		for l: Array in _leaving(w, node):
			if done.has(l[0]) or _heading(l[1], 0.0).dot(heading) < 0.9999:
				continue
			var cost: float = best[at] + l[1]["length"]
			if not best.has(l[0]) or cost < best[l[0]]:
				best[l[0]] = cost
				came[l[0]] = [at, through + [l[1]]]
				if not open.has(l[0]):
					open.append(l[0])
	if last == "":
		return {}
	var steps := []
	var k := last
	while k != "":
		steps = came[k][1] + steps
		k = came[k][0]
	var worlds := [start["world"]]
	for s: Dictionary in steps:
		if s.has("cross"):
			worlds.append(s["cross"]["to"])
	return {"steps": steps, "length": best[last], "worlds": worlds}


## Every rail that may be taken away from a node: [[its name with the direction, the step], ...].
func _leaving(world: String, node: String) -> Array:
	var out := []
	var def := def_of(world)
	for rid: String in def.rails_at(node):
		var r: Dictionary = def.rails[rid]
		var forward: bool = r["a"] == node
		if forward or not r["one_way"]:
			out.append(["%s|%s|%s" % [world, rid, "+" if forward else "-"], {"world": world, "rail": rid, "forward": forward, "length": r["length"]}])
	return out


## Which way a step is heading at its beginning (0.0) or its end (1.0), in its world's own space.
func _heading(step: Dictionary, part: float) -> Vector3:
	var along: float = part if step["forward"] else 1.0 - part
	var dir: Vector3 = def_of(step["world"]).on_rail(step["rail"], along * step["length"])["dir"]
	return dir if step["forward"] else -dir


## The cubes a route goes through after `step` (an index into its steps) and `s` metres along that step, in order:
## [{"world", "cube": Vector3i, "metres": how far ahead it starts}]. The cube you are in is not listed.
func cubes_ahead(route_: Dictionary, step := 0, s := 0.0) -> Array:
	var out := []
	var steps: Array = route_.get("steps", [])
	if steps.is_empty():
		return out
	var i := mini(step, steps.size() - 1)
	while i >= 0 and steps[i].has("cross"):
		i -= 1
	var seen := "" if i < 0 else str(steps[i]["world"]) + "|" + T4DPolyDef.key(def_of(steps[i]["world"]).cube_of_rail(steps[i]["rail"]))
	var dist := -s
	for n in range(step, steps.size()):
		var st: Dictionary = steps[n]
		if st.has("cross"):
			continue
		var k: String = st["world"] + "|" + T4DPolyDef.key(def_of(st["world"]).cube_of_rail(st["rail"]))
		if k != seen:
			seen = k
			out.append({"world": st["world"], "cube": def_of(st["world"]).cube_of_rail(st["rail"]), "metres": maxf(dist, 0.0)})
		dist += st["length"]
	return out


## The port furthest along the rails from a node (the end of the longest ride that starts there): its address, or null.
func farthest_port(from: T4DPolyAddress) -> T4DPolyAddress:
	var best: T4DPolyAddress = null
	var most := -1.0
	var worlds: Array = where.keys()
	worlds.sort()
	for w: String in worlds:
		var ports: Array = def_of(w).ports.keys()
		ports.sort()
		for p: String in ports:
			var r := route(from, address(w, p))
			if not r.is_empty() and r["length"] > most:
				most = r["length"]
				best = address(w, p)
	return best
