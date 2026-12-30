class_name T4DDoors
extends RefCounted

## The doorways of one cube of a map, as somebody walking on the map meets them: every seam into the next cube of its
## own world and every port in its outer faces, each with where it stands on the map and what is on the other side.
## Pure: nothing is built.

const SILL := 0.05                       # a doorway to walk through starts this near its cube's floor, or nearer


static func key(world: String, cube: Vector3i) -> String:
	return world + "|" + T4DPolyDef.key(cube)


## [{"id": seam or port id, "kind": "seam" | "port", "face": as the cube's own frame has it,
##   "local": its frame in the world's own metres (+Z out of this cube), "frame": the same on the map, "size": Vector2,
##   "to": the cube it lets you into ("world|x,y,z", or ""), "from": the cube that lets you in by it (or ""),
##   "why": why it leads nowhere ("" if it leads somewhere)}], in order of id.
static func of(map: T4DPolyMap, world: String, cube: Vector3i) -> Array:
	var def := map.def_of(world)
	var place := T4DFit.placement(map.where[world])
	var out := []
	var ids: Array = def.nodes.keys()
	ids.sort()
	for id: String in ids:
		var n: Dictionary = def.nodes[id]
		if n["kind"] == "junction" or not (n["cells"] as Array).has(cube):
			continue
		var spot := T4DPolyAddress.make(world, n["cell"], n["face"], n["lane"])
		if n["cell"] != cube:
			spot = spot.twin()
		var local := T4DFrame.of_face(cube, spot.face, def.pitch, Vector2(spot.lane) * def.spacing())
		var door := {"id": id, "kind": n["kind"], "face": spot.face, "local": local, "frame": place * local, "to": "", "from": "", "why": ""}
		if n["kind"] == "seam":
			door["size"] = n["aperture"]
			door["to"] = key(world, spot.twin().cube)
			door["from"] = door["to"]
		else:
			door["size"] = def.ports[id]["aperture"]
			var e := map.edge(world, id)
			if not e.is_empty():
				door["to"] = key(e["to"], map.def_of(e["to"]).ports[e["to_port"]]["cell"])
			else:
				door["why"] = map.why_capped(world, id)
				if door["why"] == "":
					door["why"] = "it is only a way in"
			for k: String in map.edges:
				var back: Dictionary = map.edges[k]
				if back["to"] == world and back["to_port"] == id:
					door["from"] = key(back["from"], map.def_of(back["from"]).ports[back["from_port"]]["cell"])
		out.append(door)
	return out


## Why nobody could walk through this doorway, or "".
static func why_not_walked(door: Dictionary) -> String:
	if not ["px", "nx", "pz", "nz"].has(door["face"]):
		return "is in a floor or a ceiling"
	return ""


## How far a doorway's bottom edge is above the floor of the cube it belongs to.
static func sill(door: Dictionary, cube: Vector3i, pitch: float) -> float:
	return (door["local"] as Transform3D).origin.y - (door["size"] as Vector2).y * 0.5 - cube.y * pitch
