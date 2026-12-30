class_name T4DPolyWorld
extends Node

## A map of polycube worlds, opened from a cube pack and kept fed as a traveller moves: the catalog, the map and the
## worlds' skeletons are fetched and checked once, and after that only the cubes T4DResidency asks for. It draws
## nothing: a host listens for `cube_changed` and shows what state_of() and items_of() say.
##
## The catalog itself is taken on trust (it is the head; the runbook wants it signed, 7.3, and that is not built).
## Everything under it is checked against the size and hash the file above it gave.

signal opened(problem: String)           # "" when the map is ready to use
signal cube_changed(key: String)         # "world|x,y,z": it loaded, was let go, or failed

var source: T4DPackSource
var catalog := {}
var defs := {}                           # definition id -> T4DPolyDef (every one in the catalog that a map here uses)
var map: T4DPolyMap
var residency: T4DResidency
var keeper: GDScript = T4DResidency      # what decides which cubes to keep: this, or a script that extends it
var problem := ""
var _flying := 0
var _last := {}                          # key -> the state last told


## Fetch and check the catalog, one map and the definitions it uses. Await it, or wait for `opened`.
func open(source_: T4DPackSource, map_id: String) -> String:
	source = source_
	map = null
	residency = null
	_last = {}
	problem = await _open(map_id)
	opened.emit(problem)
	return problem


func _open(map_id: String) -> String:
	var got: Array = await source.fetch("catalog.json")
	if got[1] != "":
		return "catalog.json: " + got[1]
	var cat := T4DPack.read_catalog(got[0])
	if not (cat["problems"] as PackedStringArray).is_empty():
		return "catalog.json: " + cat["problems"][0]
	catalog = cat["catalog"]
	var entry := T4DPack.entry_of(catalog, "maps", map_id)
	if entry.is_empty():
		return "no map called %s in this pack" % map_id
	var map_bytes := await _checked(entry)
	if map_bytes[1] != "":
		return map_bytes[1]
	var raw: Variant = T4DPack.parse(map_bytes[0])
	if not raw is Dictionary or not raw.get("placements") is Array:
		return entry["path"] + ": not a map"
	if str(raw.get("graph_revision", "")) != catalog["graph_revision"]:
		return entry["path"] + ": is of another revision than the catalog"
	for p: Variant in raw["placements"]:
		var id := str(p.get("definition", "")) if p is Dictionary else ""
		if defs.has(id):
			continue
		var e := T4DPack.entry_of(catalog, "definitions", id)
		if e.is_empty():
			return "%s: uses a definition the catalog does not list (%s)" % [entry["path"], id]
		var def_bytes := await _checked(e)
		if def_bytes[1] != "":
			return def_bytes[1]
		var def := T4DPolyDef.from_dict(T4DPack.parse(def_bytes[0]))
		if not def.problems.is_empty():
			return "%s: %s" % [e["path"], def.problems[0]]
		defs[id] = def
	var m := T4DPolyMap.from_dict(raw, defs, catalog["world_id"])
	if not m.problems.is_empty():
		return "%s: %s" % [entry["path"], m.problems[0]]
	map = m
	residency = keeper.new(map)
	return ""


func _checked(entry: Dictionary) -> Array:
	var got: Array = await source.fetch(entry["path"])
	if got[1] != "":
		return [PackedByteArray(), "%s: %s" % [entry["path"], got[1]]]
	var why := T4DPack.verify(got[0], entry)
	return [got[0], "" if why == "" else "%s: %s" % [entry["path"], why]]


## Tell it where the traveller is (and what is ahead and behind), every frame or whenever it changes.
func move_to(world: String, cube: Vector3i, ahead: Array = [], behind := "") -> void:
	if residency == null:
		return
	residency.update(world, cube, ahead, behind)
	_pump()
	_tell()


func _pump() -> void:
	for job: Dictionary in residency.jobs(Time.get_ticks_msec() * 0.001):
		_fetch(job)


func _fetch(job: Dictionary) -> void:
	var mine := residency
	_flying += 1
	var got: Array = await source.fetch(job["path"])
	_flying -= 1
	if residency != mine:
		return                                           # another map was opened meanwhile
	residency.fetched(job, got[0], got[1], Time.get_ticks_msec() * 0.001)
	_pump()
	_tell()


func _tell() -> void:
	var now := {}
	for k: String in residency.wanted:
		now[k] = "%s/%d" % [residency.state_of(k), residency.level_of(k)]
	for k: String in _last:
		if not now.has(k):
			cube_changed.emit(k)
	for k: String in now:
		if _last.get(k, "") != now[k]:
			cube_changed.emit(k)
	_last = now


## Call now and then (a few times a second is plenty): starts the fetches that were waiting to be tried again.
func tick() -> void:
	if residency != null and residency.busy():
		_pump()
		_tell()


func fetching() -> int:
	return _flying
