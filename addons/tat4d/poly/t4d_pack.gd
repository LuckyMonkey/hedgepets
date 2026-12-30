class_name T4DPack
extends RefCounted

## A cube pack: plain data fetched while the game runs, never code (the runbook's strategy B, 7.2). One pack is a folder:
##
##   catalog.json                      the head: which definitions and maps there are, each with its size and SHA-256
##   defs/<definition>/habitat.json    one world's skeleton: cubes, ports, rails, and the two files of every cube
##   defs/<definition>/cells/x_y_z.json           a cube's contents in full
##   defs/<definition>/cells/x_y_z.preview.json   ...and a few big things only, for seeing it through a portal
##   maps/<map>.json                   which worlds are placed where, and the joins that gives
##
## Everything is named by a path inside the pack and checked against the size and hash its parent file gave before it
## is read. A cube's contents are a list of items of registered kinds (ITEMS); anything else is refused.

const VERSION := "0.2.0"
const MAX_MANIFEST := 262144             # bytes
const MAX_CELL := 1048576
const MAX_ITEMS := 96
const ITEMS := ["box", "pillar", "ball"]
const HEX := "0123456789abcdef"
const PATH_CHARS := "abcdefghijklmnopqrstuvwxyz0123456789_-./"


static func sha256(bytes: PackedByteArray) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	if not bytes.is_empty():
		h.update(bytes)
	return h.finish().hex_encode()


## The bytes a table is published as: keys in order, no spaces, so the same table always has the same hash.
static func bytes_of(data: Variant) -> PackedByteArray:
	return JSON.stringify(data, "", true).to_utf8_buffer()


## What is wrong with a path, or "". A path stays inside the pack and names a .json file.
static func path_problem(path: Variant) -> String:
	if not path is String or path == "" or path.length() > 160:
		return "no path"
	for i in range(path.length()):
		if not PATH_CHARS.contains(path[i]):
			return "a path may only hold a-z 0-9 _ - . /"
	if path.begins_with("/") or path.contains("..") or path.contains("//") or not path.ends_with(".json"):
		return "a path must stay inside the pack and end in .json"
	return ""


## What is wrong with a file entry {path, sha256, bytes}, or "".
static func entry_problem(e: Variant) -> String:
	if not e is Dictionary:
		return "no entry"
	var why := path_problem(e.get("path"))
	if why != "":
		return why
	var sha: Variant = e.get("sha256")
	if not sha is String or sha.length() != 64:
		return "sha256 is not 64 hex digits"
	for i in range(64):
		if not HEX.contains(sha[i]):
			return "sha256 is not 64 hex digits"
	var n: Variant = e.get("bytes")
	if not (n is int or n is float) or float(n) != floorf(float(n)) or int(n) < 1 or int(n) > MAX_CELL:
		return "bytes is not a size from 1 to %d" % MAX_CELL
	return ""


## Are these the bytes the entry promised? "" or why not. Size first: nothing is hashed that is the wrong length.
static func verify(bytes: PackedByteArray, entry: Dictionary) -> String:
	if bytes.size() != int(entry["bytes"]):
		return "wrong size (%d bytes, the manifest says %d)" % [bytes.size(), int(entry["bytes"])]
	if sha256(bytes) != entry["sha256"]:
		return "wrong hash"
	return ""


## Bytes to a table, or null when they are not JSON.
static func parse(bytes: PackedByteArray) -> Variant:
	var j := JSON.new()
	if j.parse(bytes.get_string_from_utf8()) != OK:
		return null
	return j.data


static func _version_at_most(want: String, have: String) -> bool:
	var a := want.split(".")
	var b := have.split(".")
	if a.size() != 3 or b.size() != 3:
		return false
	for i in range(3):
		if not a[i].is_valid_int():
			return false
		if a[i].to_int() != b[i].to_int():
			return a[i].to_int() < b[i].to_int()
	return true


## Reads catalog.json: {"problems": [...], "catalog": {...}}. The catalog is only to be used when there are no problems.
static func read_catalog(bytes: PackedByteArray) -> Dictionary:
	var bad: PackedStringArray = []
	if bytes.size() > MAX_MANIFEST:
		return {"problems": PackedStringArray(["the catalog is too big"]), "catalog": {}}
	var d: Variant = parse(bytes)
	if not d is Dictionary:
		return {"problems": PackedStringArray(["the catalog is not a JSON table"]), "catalog": {}}
	if int(d.get("schema_version", 0)) != 1:
		bad.append("schema_version is not 1")
	if not T4DPolyAddress.is_id(str(d.get("world_id", ""))):
		bad.append("world_id is not a plain name")
	if not T4DPolyAddress.is_id(str(d.get("graph_revision", ""))):
		bad.append("graph_revision is not a plain name")
	if not _version_at_most(str(d.get("min_tat4d_version", "")), VERSION):
		bad.append("this pack wants tat4d %s or newer; this is %s" % [str(d.get("min_tat4d_version", "?")), VERSION])
	var seen := {}
	for list: String in ["definitions", "maps"]:
		var id_key := "definition_id" if list == "definitions" else "map_id"
		if not d.get(list) is Array or d[list].is_empty() or d[list].size() > 256:
			bad.append("%s is missing, empty or too long" % list)
			continue
		for e: Variant in d[list]:
			var why := entry_problem(e)
			if why == "" and int(e["bytes"]) > MAX_MANIFEST:
				why = "too big for a manifest"
			if why == "" and not T4DPolyAddress.is_id(str(e.get(id_key, ""))):
				why = "%s is not a plain name" % id_key
			if why == "" and seen.has(list + str(e[id_key])):
				why = "%s is listed twice" % str(e[id_key])
			if why != "":
				bad.append("%s: %s" % [list, why])
			else:
				seen[list + str(e[id_key])] = true
	return {"problems": bad, "catalog": d if bad.is_empty() else {}}


static func entry_of(catalog: Dictionary, list: String, id: String) -> Dictionary:
	var id_key := "definition_id" if list == "definitions" else "map_id"
	for e: Dictionary in catalog.get(list, []):
		if e[id_key] == id:
			return e
	return {}


## Reads a cube's contents: {"problems": [...], "items": [{type, at: Vector3, size: Vector3, color: Color}]}.
## `at` is the middle of the item in the cube's own metres (0 to pitch); an item may not reach outside the cube.
static func read_cell(bytes: PackedByteArray, pitch: float) -> Dictionary:
	var bad: PackedStringArray = []
	var items := []
	var d: Variant = parse(bytes)
	if not d is Dictionary or int(d.get("schema_version", 0)) != 1 or not d.get("items") is Array:
		return {"problems": PackedStringArray(["not a cube file (schema 1 with items)"]), "items": []}
	if d["items"].size() > MAX_ITEMS:
		return {"problems": PackedStringArray(["more than %d items" % MAX_ITEMS]), "items": []}
	for it: Variant in d["items"]:
		if not it is Dictionary or not ITEMS.has(it.get("type")):
			bad.append("an item of a kind that is not registered: %s" % str(it.get("type") if it is Dictionary else it))
			continue
		var at: Variant = _v3(it.get("at"))
		var size: Variant = _v3(it.get("size"))
		var color: Variant = it.get("color", "888888")
		if at == null or size == null or not color is String or not color.is_valid_html_color():
			bad.append("an item without a good place, size or colour")
			continue
		var lo: Vector3 = at - size * 0.5
		var hi: Vector3 = at + size * 0.5
		if size.x <= 0.0 or size.y <= 0.0 or size.z <= 0.0 or minf(lo.x, minf(lo.y, lo.z)) < -0.001 or maxf(hi.x, maxf(hi.y, hi.z)) > pitch + 0.001:
			bad.append("an item reaches outside its cube")
			continue
		items.append({"type": it["type"], "at": at, "size": size, "color": Color.html(color)})
	return {"problems": bad, "items": items if bad.is_empty() else []}


static func _v3(a: Variant) -> Variant:
	if a is Array and a.size() == 3:
		for x: Variant in a:
			if not (x is int or x is float) or absf(float(x)) > 1.0e5:
				return null
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return null
