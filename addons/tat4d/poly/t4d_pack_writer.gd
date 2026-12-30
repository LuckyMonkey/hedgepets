class_name T4DPackWriter
extends RefCounted

## Makes a cube pack (see T4DPack) from plain tables: the publisher's side. It writes nothing to disk: it returns the
## files as bytes, checks every world and map with the same code a reader uses, and puts the size and SHA-256 of each
## file into the file that names it.


## `pieces`: [{"def": a habitat table without its "cells" list, "contents": {"x,y,z": {"full": [items], "preview": [items]}}}]
## `maps`:   [a map table without "edges"]
## Returns {"files": {path: PackedByteArray}, "problems": [...]}.
static func build(world_id: String, revision: String, pieces: Array, maps: Array) -> Dictionary:
	var files := {}
	var bad: PackedStringArray = []
	var defs := {}
	var catalog := {"schema_version": 1, "world_id": world_id, "graph_revision": revision, "min_tat4d_version": T4DPack.VERSION,
		"definitions": [], "maps": []}
	for piece: Dictionary in pieces:
		var def: Dictionary = (piece["def"] as Dictionary).duplicate(true)
		var id: String = def["definition_id"]
		var dir := "defs/%s/" % id
		def["cells"] = []
		for c: Array in def["occupied_cells"]:
			var k := "%d,%d,%d" % [c[0], c[1], c[2]]
			var entry := {"cell": c}
			for level: String in ["full", "preview"]:
				var path := "%scells/%d_%d_%d%s.json" % [dir, c[0], c[1], c[2], "" if level == "full" else ".preview"]
				files[path] = T4DPack.bytes_of({"schema_version": 1, "cell": c, "items": piece["contents"].get(k, {}).get(level, [])})
				entry[level] = _entry(path, files[path])
			def["cells"].append(entry)
		var path := dir + "habitat.json"
		files[path] = T4DPack.bytes_of(def)
		var read := T4DPolyDef.from_dict(T4DPack.parse(files[path]))
		for p: String in read.problems:
			bad.append("%s: %s" % [id, p])
		defs[id] = read
		var e := _entry(path, files[path])
		e["definition_id"] = id
		e["revision"] = def["revision"]
		catalog["definitions"].append(e)
	if not bad.is_empty():
		return {"files": {}, "problems": bad}
	for m: Dictionary in maps:
		var map: Dictionary = m.duplicate(true)
		map["graph_revision"] = revision
		var read := T4DPolyMap.from_dict(map, defs, world_id)
		for p: String in read.problems:
			bad.append("map %s: %s" % [str(map.get("map_id")), p])
		map["edges"] = read.edge_ids()
		var path := "maps/%s.json" % map["map_id"]
		files[path] = T4DPack.bytes_of(map)
		var e := _entry(path, files[path])
		e["map_id"] = map["map_id"]
		catalog["maps"].append(e)
	files["catalog.json"] = T4DPack.bytes_of(catalog)
	return {"files": files if bad.is_empty() else {}, "problems": bad}


static func _entry(path: String, bytes: PackedByteArray) -> Dictionary:
	return {"path": path, "sha256": T4DPack.sha256(bytes), "bytes": bytes.size()}
