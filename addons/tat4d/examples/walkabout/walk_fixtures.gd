extends RefCounted

## Worlds to walk in: a long piece, a T and a corner, of cubes 32 m a side, and two maps of them. Plain tables only;
## the pack on disk (deploy/web/tat4d_packs/walkabout) is these, written out by tools/tat4d/write_poly_packs.gd.
##
## Seen from above (x to the right, z toward you), each letter one cube; a small letter is a cube with a station:
##
##   long  LlLL      tee  TTT      corner  C          map "first"   LlLLTTT      map "turned": the same three, each
##                         t               C                             t        turned another way and joined by
##                                         Cc                            C        other doors
##                                                                       C
##                                                                       Cc
##
## A face is ruled into 5 lanes, so that a doorway in lane 0,-2 (6.4 m tall) starts at the floor. In every cube the
## rails run from doorway to doorway in one sweep, square to both, and a station stands on a straight one.

const UNIVERSE := "walkabout"
const REVISION := "walkabout-000001"
const PITCH := 32
const LANES := 5
const DOOR := [0, -2]
const SIZE := [6, 6.4]
const MIDDLE := 3.2

## id -> cells, ports {id: [cell, face]}, stations {cell index: [name, the way its rail runs]}, colour of its things.
const SHAPES := {
	"long": {"cells": [[0, 0, 0], [1, 0, 0], [2, 0, 0], [3, 0, 0]], "ports": {"w": [[0, 0, 0], "nx"], "e": [[3, 0, 0], "px"]},
		"stations": {1: ["Long Halt", "px"]}, "hue": 0.09},
	"tee": {"cells": [[0, 0, 0], [1, 0, 0], [2, 0, 0], [1, 0, 1]], "ports": {"w": [[0, 0, 0], "nx"], "e": [[2, 0, 0], "px"], "s": [[1, 0, 1], "pz"]},
		"stations": {3: ["Tee Foot", "pz"]}, "hue": 0.28},
	"corner": {"cells": [[0, 0, 0], [0, 0, 1], [0, 0, 2], [1, 0, 2]], "ports": {"n": [[0, 0, 0], "nz"], "e": [[1, 0, 2], "px"]},
		"stations": {3: ["Corner End", "px"]}, "hue": 0.03},
}
const FACES := ["px", "nx", "pz", "nz"]


static func def_of(id: String) -> Dictionary:
	var spec: Dictionary = SHAPES[id]
	var cells: Array = spec["cells"]
	var sockets := []
	var nodes := []
	var edges := []
	var ways := []                                       # for each cube: {face: node id}
	for i in range(cells.size()):
		ways.append({})
	for i in range(cells.size()):
		for f: String in ["px", "pz"]:
			var d: Vector3i = T4DRot.AXES[f]
			var j := cells.find([cells[i][0] + d.x, cells[i][1], cells[i][2] + d.z])
			if j >= 0:
				var seam := "s%d%d" % [i, j]
				nodes.append({"id": seam, "cell": cells[i], "face": f, "lane": DOOR, "aperture": SIZE})
				ways[i][f] = seam
				ways[j][T4DRot.face_of(-d)] = seam
	var names: Array = spec["ports"].keys()
	names.sort()
	for p: String in names:
		var at: Array = spec["ports"][p]
		sockets.append({"id": p, "cell": at[0], "face": at[1], "lane": DOOR, "aperture": SIZE, "class": "walk", "flow": "both"})
		ways[cells.find(at[0])][at[1]] = p
	for i in range(cells.size()):
		var faces := FACES.filter(func(f: String) -> bool: return ways[i].has(f))
		var stop := ""
		if spec["stations"].has(i):
			var s: Array = spec["stations"][i]
			var d: Vector3i = T4DRot.AXES[s[1]]
			stop = "stop%d" % i
			nodes.append({"id": stop, "cell": cells[i], "at": [PITCH / 2, MIDDLE, PITCH / 2], "dir": [d.x, d.y, d.z], "station": s[0]})
		for a in range(faces.size()):
			for b in range(a + 1, faces.size()):
				var na: String = ways[i][faces[a]]
				var nb: String = ways[i][faces[b]]
				if stop != "" and T4DRot.AXES[faces[a]] == -(T4DRot.AXES[faces[b]] as Vector3i):
					edges.append({"id": "r%d_%s_%s" % [i, na, stop], "a": na, "b": stop, "tags": ["cart"]})
					edges.append({"id": "r%d_%s_%s" % [i, stop, nb], "a": stop, "b": nb, "tags": ["cart"]})
				else:
					edges.append({"id": "r%d_%s_%s" % [i, na, nb], "a": na, "b": nb, "tags": ["cart"]})
	return {"schema_version": 1, "definition_id": id, "revision": "r1", "lattice_pitch_m": PITCH, "lanes": LANES,
		"occupied_cells": cells, "sockets": sockets, "rail": {"nodes": nodes, "edges": edges}}


## What stands in each cube: tall things and round things in its four quarters, clear of the doorways and the rails.
static func contents_of(id: String) -> Dictionary:
	var out := {}
	var cells: Array = SHAPES[id]["cells"]
	for i in range(cells.size()):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("walkabout %s %d" % [id, i])
		var full := []
		for corner: Array in [[6.5, 6.5], [25.5, 6.5], [6.5, 25.5], [25.5, 25.5]]:
			for n in range(3):
				var x: float = corner[0] + [-2.0, 2.0, 0.0][n] + 0.25 * rng.randi_range(-2, 2)
				var z: float = corner[1] + [-1.5, 0.5, 2.25][n] + 0.25 * rng.randi_range(-1, 1)
				var c := Color.from_hsv(fposmod(SHAPES[id]["hue"] + 0.01 * rng.randi_range(-2, 2), 1.0), 0.35 + 0.05 * rng.randi_range(0, 4), 0.5 + 0.05 * rng.randi_range(0, 5)).to_html(false)
				if n < 2:
					full.append({"type": "pillar", "at": [x, 3.0, z], "size": [0.9, 6.0, 0.9], "color": c})
				else:
					var w := 0.25 * rng.randi_range(4, 7)
					full.append({"type": "ball", "at": [x, w * 0.35, z], "size": [w, w * 0.7, w], "color": c})
		out["%d,%d,%d" % [cells[i][0], cells[i][1], cells[i][2]]] = {"full": full, "preview": full.slice(0, 2)}
	return out


static func pieces() -> Array:
	var out := []
	var ids := SHAPES.keys()
	ids.sort()
	for id: String in ids:
		out.append({"def": def_of(id), "contents": contents_of(id)})
	return out


static func maps() -> Array:
	return [
		{"schema_version": 1, "map_id": "first", "rules": "walk", "entry_points": [{"world": "long1", "port": "w"}], "placements": [
			{"world": "long1", "definition": "long", "rot": "pxpy", "at": [0, 0, 0]},
			{"world": "tee1", "definition": "tee", "rot": "pxpy", "at": [4, 0, 0]},
			{"world": "corner1", "definition": "corner", "rot": "pxpy", "at": [5, 0, 2]}]},
		{"schema_version": 1, "map_id": "turned", "rules": "walk", "entry_points": [{"world": "corner1", "port": "n"}], "placements": [
			{"world": "corner1", "definition": "corner", "rot": "nxpy", "at": [0, 0, 0]},
			{"world": "tee1", "definition": "tee", "rot": "pxpy", "at": [-5, 0, -3]},
			{"world": "long1", "definition": "long", "rot": "pzpy", "at": [-3, 0, -1]}]},
	]


static func pack() -> Dictionary:
	return T4DPackWriter.build(UNIVERSE, REVISION, pieces(), maps())
