class_name T4DPlacement
extends RefCounted

## What a map must keep to when somebody is to walk in it (a map with "rules": "walk"). Fitting alone is easier to
## please: it caps what does not meet and goes on. Here anything a walker would find wrong refuses the map, and says
## which piece, which door and what to do about it:
##   - a piece is only turned about the vertical axis;
##   - where a door stands against another piece, a door that matches stands on the other side;
##   - no join written by hand between places that do not touch: nobody could walk it;
##   - every doorway is in a wall and starts at the floor;
##   - every cube can be walked to from the first entry point.
## (Two pieces in the same place, a piece placed twice and the like are refused by T4DFit before this is asked.)


static func problems(map: T4DPolyMap) -> PackedStringArray:
	var out: PackedStringArray = []
	var worlds: Array = map.where.keys()
	worlds.sort()
	for w: String in worlds:
		if not T4DRot.YAW.has(map.where[w]["rot"]):
			out.append("%s is tipped over (turn %s): a piece may only be turned about the vertical axis (%s)" % [w, map.where[w]["rot"], ", ".join(T4DRot.YAW)])
	if not out.is_empty():
		return out
	for k: String in map.edges:
		var e: Dictionary = map.edges[k]
		if e["kind"] == "link" and (map.edge(e["to"], e["to_port"]).get("to_port", "") != e["from_port"] or e["from"] < e["to"]):      # (once for a join both ways)
			out.append("%s is joined by hand to %s: they do not stand against each other, so nobody could walk from one to the other" % [door_name(map, e["from"], e["from_port"]), door_name(map, e["to"], e["to_port"])])
	_faces(map, out)
	_doorways(map, worlds, out)
	if out.is_empty():
		_reach(map, worlds, out)
	return out


## A door in words: "i1's door e (i1:3,0,0:px:0,-2)".
static func door_name(map: T4DPolyMap, world: String, port: String) -> String:
	return "%s's door %s (%s)" % [world, port, map.def_of(world).address_of(port, world).text()]


static func _faces(map: T4DPolyMap, out: PackedStringArray) -> void:
	var on := {}                                         # a spot on the map -> [world, port]
	for w: String in map.where:
		var ports := map.def_of(w).ports
		for p: String in ports:
			on[_spot(map, w, p).text()] = [w, p]
	var said := {}
	for c: Dictionary in map.capped:
		var w: String = c["world"]
		var p: String = c["port"]
		if c["why"] == "open" or said.has(w + "/" + p):
			continue
		var beyond := _spot(map, w, p).twin()
		var me := door_name(map, w, p)
		if c["why"] == "wall":
			var other := _who_fills(map, beyond.cube)
			out.append("%s faces %s, which has a wall there and no door: turn or move one of them" % [me, other])
			continue
		var it: Array = on[beyond.text()]
		said[it[0] + "/" + it[1]] = true
		var a: Dictionary = map.def_of(w).ports[p]
		var b: Dictionary = map.def_of(it[0]).ports[it[1]]
		var what := ""
		match c["why"]:
			"class":
				what = "they are for different kinds of travel (%s and %s)" % [a["kind"], b["kind"]]
			"size":
				what = "they are different sizes (%s by %s m and %s by %s m)" % [a["aperture"].x, a["aperture"].y, b["aperture"].x, b["aperture"].y].map(func(x: float) -> float: return snappedf(x, 0.01))
			_:
				what = "neither lets anybody through to the other (%s and %s)" % [a["flow"], b["flow"]]
		out.append("%s meets %s, but %s" % [me, door_name(map, it[0], it[1]), what])


static func _spot(map: T4DPolyMap, world: String, port: String) -> T4DPolyAddress:
	var d: Dictionary = map.def_of(world).ports[port]
	return T4DPolyAddress.make("map", d["cell"], d["face"], d["lane"]).placed(map.where[world]["rot"], map.where[world]["at"])


static func _who_fills(map: T4DPolyMap, cell: Vector3i) -> String:
	for w: String in map.where:
		for c: Vector3i in map.def_of(w).cells:
			if T4DRot.cell(map.where[w]["rot"], c) + (map.where[w]["at"] as Vector3i) == cell:
				return T4DPolyAddress.make(w, c).text()
	return "a cube"


static func _doorways(map: T4DPolyMap, worlds: Array, out: PackedStringArray) -> void:
	for w: String in worlds:
		var def := map.def_of(w)
		var said := {}
		for c: Vector3i in def.cells:
			for d: Dictionary in T4DDoors.of(map, w, c):
				if said.has(d["id"]) or T4DDoors.why_not_walked(d) != "" and d["kind"] == "seam":
					continue                             # (a seam in a floor joins nothing for a walker: _reach says what that cuts off)
				said[d["id"]] = true
				var name := "%s's %s %s" % [w, "door" if d["kind"] == "port" else "doorway", d["id"]]
				var why := T4DDoors.why_not_walked(d)
				var sill := T4DDoors.sill(d, c, def.pitch)
				if why != "":
					out.append("%s %s: nobody could walk through it" % [name, why])
				elif sill > T4DDoors.SILL:
					out.append("%s starts %.2f m above the floor: nobody could walk through it" % [name, sill])


static func _reach(map: T4DPolyMap, worlds: Array, out: PackedStringArray) -> void:
	if map.entries.is_empty():
		return
	var first: Dictionary = map.entries[0]
	var seen := {T4DDoors.key(first["world"], map.def_of(first["world"]).ports[first["port"]]["cell"]): true}
	var open := seen.keys()
	while not open.is_empty():
		var k: String = open.pop_back()
		for d: Dictionary in T4DDoors.of(map, k.get_slice("|", 0), cube_of(k)):
			if d["to"] != "" and T4DDoors.why_not_walked(d) == "" and not seen.has(d["to"]):
				seen[d["to"]] = true
				open.append(d["to"])
	for w: String in worlds:
		var lost: PackedStringArray = []
		var cells := map.def_of(w).cells
		for c: Vector3i in cells:
			if not seen.has(T4DDoors.key(w, c)):
				lost.append(T4DPolyAddress.make(w, c).text())
		if lost.size() == cells.size():
			out.append("%s cannot be reached: no way leads to it from the entry, %s" % [w, door_name(map, first["world"], first["port"])])
		elif not lost.is_empty():
			out.append("%s cannot be reached on foot from the entry, %s" % [", ".join(lost), door_name(map, first["world"], first["port"])])


static func cube_of(key: String) -> Vector3i:
	var n := key.get_slice("|", 1).split(",")
	return Vector3i(n[0].to_int(), n[1].to_int(), n[2].to_int())
