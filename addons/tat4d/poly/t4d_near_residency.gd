class_name T4DNearResidency
extends T4DResidency

## Which cubes to have for somebody who walks where they like: the cube they are in and every cube one doorway away,
## all in full, and nothing else. There is no route to look ahead along, and a wall hides whatever is further off.
## A cube has a handful of doorways, so this is a handful of cubes however big the map is.

var _next := {}                          # "world|x,y,z" -> the cubes one doorway away, once worked out


func neighbours(k: String) -> Array:
	if not _next.has(k):
		var out := []
		for d: Dictionary in T4DDoors.of(map, k.get_slice("|", 0), T4DPlacement.cube_of(k)):
			for other: String in [d["to"], d["from"]]:
				if other != "" and not out.has(other):
					out.append(other)
		_next[k] = out
	return _next[k]


func want(world: String, cube: Vector3i, _ahead: Array = [], _behind := "") -> Dictionary:
	var out := {key(world, cube): FULL}
	for k: String in neighbours(key(world, cube)):
		out[k] = FULL
	return out
