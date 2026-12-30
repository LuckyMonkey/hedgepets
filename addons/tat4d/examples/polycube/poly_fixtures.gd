extends RefCounted

## The fixture worlds for the polycube model: six pieces and three maps made of them. Plain tables only; the pack on
## disk (deploy/web/tat4d_packs/polydemo) is these, written out by tools/tat4d/write_poly_packs.gd.
##
## Seen from above (x to the right, z toward you), each letter one giant cube of 16 m:
##
##   piece_i  IIII      piece_l  L       piece_t  TTT      piece_s   SS      piece_o  OO      piece_k  KK    and one more K
##                               L                 T                SS                OO                K    on top of the
##                               LL                                                                          last one
##
## Every piece has doors low in its outer walls (lane 0,-1), a junction in the middle of each cube, a seam on every
## face between two of its cubes, and a rail from each junction to each door and seam of its cube. piece_o has a shaft
## in a floor (an exit only) and piece_k one in its top cube's ceiling (a start only): things fall from o into k.

const UNIVERSE := "polydemo"
const REVISION := "polydemo-000001"
const PITCH := 16
const LANES := 3
const DOOR := [0, -1]
const HUES := {"piece_i": 0.58, "piece_l": 0.08, "piece_t": 0.33, "piece_s": 0.83, "piece_o": 0.13, "piece_k": 0.98}

## id -> [cells, {port: [cell, face]}]; a port named "up" or "down" is a shaft.
const SHAPES := {
	"piece_i": [[[0, 0, 0], [1, 0, 0], [2, 0, 0], [3, 0, 0]], {"w": [[0, 0, 0], "nx"], "e": [[3, 0, 0], "px"], "n": [[1, 0, 0], "nz"], "s": [[2, 0, 0], "pz"]}],
	"piece_l": [[[0, 0, 0], [0, 0, 1], [0, 0, 2], [1, 0, 2]], {"n": [[0, 0, 0], "nz"], "e": [[1, 0, 2], "px"], "w": [[0, 0, 2], "nx"]}],
	"piece_t": [[[0, 0, 0], [1, 0, 0], [2, 0, 0], [1, 0, 1]], {"w": [[0, 0, 0], "nx"], "e": [[2, 0, 0], "px"], "s": [[1, 0, 1], "pz"], "n": [[1, 0, 0], "nz"]}],
	"piece_s": [[[1, 0, 0], [2, 0, 0], [0, 0, 1], [1, 0, 1]], {"e": [[2, 0, 0], "px"], "w": [[0, 0, 1], "nx"], "n": [[1, 0, 0], "nz"], "s": [[1, 0, 1], "pz"]}],
	"piece_o": [[[0, 0, 0], [1, 0, 0], [0, 0, 1], [1, 0, 1]], {"w": [[0, 0, 0], "nx"], "e": [[1, 0, 1], "px"], "n": [[1, 0, 0], "nz"], "s": [[0, 0, 1], "pz"], "down": [[0, 0, 0], "ny"]}],
	"piece_k": [[[0, 0, 0], [1, 0, 0], [1, 0, 1], [1, 1, 1]], {"w": [[0, 0, 0], "nx"], "s": [[1, 0, 1], "pz"], "e": [[1, 1, 1], "px"], "up": [[1, 1, 1], "py"]}],
}

## Three maps of the same pieces. chain: a line with two branches. ring: four of them in a loop (turned to fit) and one
## hanging off it. tower: three levels, a fall from the top, and one join written by hand that space could not hold.
const MAPS := [
	{"schema_version": 1, "map_id": "chain", "entry_points": [{"world": "i1", "port": "w"}], "placements": [
		{"world": "i1", "definition": "piece_i", "rot": "pxpy", "at": [0, 0, 0]},
		{"world": "t1", "definition": "piece_t", "rot": "pxpy", "at": [4, 0, 0]},
		{"world": "o1", "definition": "piece_o", "rot": "pxpy", "at": [7, 0, 0]},
		{"world": "l1", "definition": "piece_l", "rot": "pxpy", "at": [5, 0, 2]},
		{"world": "s1", "definition": "piece_s", "rot": "pxpy", "at": [7, 0, 3]},
		{"world": "k1", "definition": "piece_k", "rot": "pxpy", "at": [0, 0, -2]}]},
	{"schema_version": 1, "map_id": "ring", "entry_points": [{"world": "s1", "port": "w"}], "placements": [
		{"world": "i1", "definition": "piece_i", "rot": "pxpy", "at": [0, 0, 0]},
		{"world": "o1", "definition": "piece_o", "rot": "pzpy", "at": [0, 0, -1]},
		{"world": "t1", "definition": "piece_t", "rot": "nxpy", "at": [0, 0, 3]},
		{"world": "l1", "definition": "piece_l", "rot": "nzpy", "at": [0, 0, 3]},
		{"world": "s1", "definition": "piece_s", "rot": "pzpy", "at": [0, 0, -4]}]},
	{"schema_version": 1, "map_id": "tower", "entry_points": [{"world": "s1", "port": "e"}], "placements": [
		{"world": "k1", "definition": "piece_k", "rot": "pxpy", "at": [0, 0, 0]},
		{"world": "o1", "definition": "piece_o", "rot": "pxpy", "at": [1, 2, 1]},
		{"world": "i1", "definition": "piece_i", "rot": "pxpy", "at": [2, 1, 1]},
		{"world": "t1", "definition": "piece_t", "rot": "pxpy", "at": [-3, 0, 0]},
		{"world": "l1", "definition": "piece_l", "rot": "pxpy", "at": [1, 0, 2]},
		{"world": "s1", "definition": "piece_s", "rot": "pxpy", "at": [3, 2, 1]}],
		"links": [{"from": ["i1", "e"], "to": ["t1", "w"], "both": true}]},
]


static func def_of(id: String) -> Dictionary:
	var cells: Array = SHAPES[id][0]
	var ports: Dictionary = SHAPES[id][1]
	var sockets := []
	var nodes := []
	var edges := []
	var names := ports.keys()
	names.sort()
	for i in range(cells.size()):
		nodes.append({"id": "c%d" % i, "cell": cells[i], "at": [8, 2.75, 8]})
	for i in range(cells.size()):
		for f: String in ["px", "py", "pz"]:
			var d: Vector3i = T4DRot.AXES[f]
			var j := cells.find([cells[i][0] + d.x, cells[i][1] + d.y, cells[i][2] + d.z])
			if j >= 0:
				var seam := "s%d%d" % [i, j]
				nodes.append({"id": seam, "cell": cells[i], "face": f, "lane": [0, 0] if f == "py" else DOOR})
				edges.append({"id": "r_c%d_%s" % [i, seam], "a": "c%d" % i, "b": seam, "tags": ["walk"]})
				edges.append({"id": "r_%s_c%d" % [seam, j], "a": seam, "b": "c%d" % j, "tags": ["walk"]})
	for p: String in names:
		var shaft := p == "up" or p == "down"
		var hub := "c%d" % cells.find(ports[p][0])
		sockets.append({"id": p, "cell": ports[p][0], "face": ports[p][1], "lane": [0, 0] if shaft else DOOR, "aperture": [4, 4],
			"class": "shaft" if shaft else "walk", "flow": "in" if p == "up" else ("out" if p == "down" else "both")})
		if p == "up":
			edges.append({"id": "r_up_" + hub, "a": "up", "b": hub, "one_way": true, "tags": ["fall"]})
		else:
			edges.append({"id": "r_%s_%s" % [hub, p], "a": hub, "b": p, "one_way": p == "down", "tags": ["fall"] if shaft else ["walk"]})
	return {"schema_version": 1, "definition_id": id, "revision": "r1", "lattice_pitch_m": PITCH, "lanes": LANES,
		"occupied_cells": cells, "sockets": sockets, "rail": {"nodes": nodes, "edges": edges}}


## What is in each cube: a few plain things in its four corners, clear of the rails, the same every time it is made.
static func contents_of(id: String) -> Dictionary:
	var out := {}
	var cells: Array = SHAPES[id][0]
	for i in range(cells.size()):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash("%s %d" % [id, i])
		var full := []
		for corner: Array in [[3.5, 3.5], [12.5, 3.5], [3.5, 12.5], [12.5, 12.5]]:
			for n in range(2):
				var kind: String = T4DPack.ITEMS[rng.randi_range(0, 2)]
				var w := 0.5 * rng.randi_range(2, 5)
				var h := 0.5 * rng.randi_range(2, 14) if kind != "ball" else w
				var x: float = corner[0] + 0.25 * rng.randi_range(-4, 4)
				var z: float = corner[1] + 0.25 * rng.randi_range(-4, 4)
				var c := Color.from_hsv(fposmod(HUES[id] + 0.02 * rng.randi_range(-2, 2), 1.0), 0.25 + 0.05 * rng.randi_range(0, 6), 0.55 + 0.05 * rng.randi_range(0, 6))
				full.append({"type": kind, "at": [x, h * 0.5, z], "size": [w, h, w], "color": c.to_html(false)})
		var by_size := full.duplicate()
		by_size.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["size"][1] > b["size"][1])
		out["%d,%d,%d" % [cells[i][0], cells[i][1], cells[i][2]]] = {"full": full, "preview": by_size.slice(0, 2)}
	return out


static func pieces() -> Array:
	var out := []
	var ids := SHAPES.keys()
	ids.sort()
	for id: String in ids:
		out.append({"def": def_of(id), "contents": contents_of(id)})
	return out


## The whole pack: {"files": {path: bytes}, "problems": [...]}.
static func pack() -> Dictionary:
	return T4DPackWriter.build(UNIVERSE, REVISION, pieces(), MAPS)
