class_name T4DResidency
extends RefCounted

## Which cubes to have, and how much of each, given where a traveller is. It fetches nothing itself: it says what is
## wanted, hands out fetch jobs, and is told what came back. So it runs the same headless, in a test, or in a game.
##
## Three levels. SHELL: the cube's outline, ports and rails, known from its world's manifest (no file). PREVIEW: a few
## big things, from the cube's small file. FULL: everything in it.
##
## The rule (budget in `budget`):
##   1. the cube you are in: FULL, always;
##   2. the next cubes along your route within `ahead_m`: FULL, nearest first, while the FULL budget lasts;
##   3. the first cube beyond each port of the cube you are in that leads somewhere, and route cubes that missed rule 2:
##      PREVIEW, while the PREVIEW budget lasts;
##   4. the cube you just left: kept as it was if the FULL budget still has room;
##   5. everything else: let go.
## A cube beyond a port may be entered only when it is FULL (why_shut): until then the port is a shut gate.

enum { SHELL, PREVIEW, FULL }
const LEVEL_NAMES := ["shell", "preview", "full"]
const RETRY_FIRST := 0.5                 # seconds; doubles each time
const RETRY_MOST := 8.0
const TRIES := 5

var map: T4DPolyMap
var budget := {"full": 2, "preview": 2, "jobs": 2, "ahead_m": 24.0, "cache_bytes": 2097152}
var wanted := {}                         # "world|x,y,z" -> level, in order of importance
var resident := {}                       # "world|x,y,z" -> {"level", "items"}
var stats := {"fetches": 0, "fetched_bytes": 0, "cache_hits": 0, "failed": 0, "stale": 0, "evicted": 0, "peak_cache_bytes": 0}
var _jobs := {}                          # sha256 -> {entry, state, tries, next_try, gen, waiting: {key: level}, why}
var _cache := {}                         # sha256 -> {"bytes", "used"}
var _cache_bytes := 0
var _gen := 0
var _clock := 0


func _init(map_: T4DPolyMap = null) -> void:
	map = map_


static func key(world: String, cube: Vector3i) -> String:
	return world + "|" + T4DPolyDef.key(cube)


func entry_of(k: String, level: int) -> Dictionary:
	var def := map.def_of(k.get_slice("|", 0))
	return def.files[k.get_slice("|", 1)][LEVEL_NAMES[level]]


## What should be resident, most important first: {"world|x,y,z": level}. Pure: changes nothing.
func want(world: String, cube: Vector3i, ahead: Array = [], behind := "") -> Dictionary:
	var out := {key(world, cube): FULL}
	var full_left: int = budget["full"] - 1
	var preview_left: int = budget["preview"]
	var late := []
	for a: Dictionary in ahead:
		var k := key(a["world"], a["cube"])
		if out.has(k):
			continue
		if a["metres"] <= budget["ahead_m"] and full_left > 0:
			out[k] = FULL
			full_left -= 1
		elif a["metres"] <= budget["ahead_m"] * 2.0:
			late.append(k)
	var def := map.def_of(world)
	var ports: Array = def.ports.keys()
	ports.sort()
	var beyond := []
	for p: String in ports:
		if def.ports[p]["cell"] == cube:
			var e := map.edge(world, p)
			if not e.is_empty():
				beyond.append(key(e["to"], map.def_of(e["to"]).ports[e["to_port"]]["cell"]))
	for k: String in beyond + late:
		if not out.has(k) and preview_left > 0:
			out[k] = PREVIEW
			preview_left -= 1
	if behind != "" and not out.has(behind) and full_left > 0 and resident.has(behind):
		out[behind] = resident[behind]["level"]
	return out


## Move to a new place. Returns {"load": [keys newly asked for], "unload": [keys let go], "ready": [keys that became
## ready at once, from the cache]}. Then call jobs() and give each to a provider.
func update(world: String, cube: Vector3i, ahead: Array = [], behind := "") -> Dictionary:
	var out := {"load": [], "unload": [], "ready": []}
	wanted = want(world, cube, ahead, behind)
	for k: String in resident.keys():
		if not wanted.has(k):
			resident.erase(k)
			out["unload"].append(k)
	for sha: String in _jobs:
		var w: Dictionary = _jobs[sha]["waiting"]
		for k: String in w.keys():
			if not wanted.has(k) or wanted[k] != w[k]:
				w.erase(k)
	for sha: String in _jobs.keys():
		if (_jobs[sha]["waiting"] as Dictionary).is_empty() and _jobs[sha]["state"] != "fetching":
			_jobs.erase(sha)                             # nobody wants it any more, and nothing is on its way
	for k: String in wanted:
		var level: int = wanted[k]
		if resident.has(k) and resident[k]["level"] == level:
			continue
		if resident.has(k) and resident[k]["level"] > level:
			resident.erase(k)                            # never more of a cube than is wanted, even while less of it loads
			out["unload"].append(k)
		var entry := entry_of(k, level)
		var sha: String = entry["sha256"]
		if _cache.has(sha):
			stats["cache_hits"] += 1
			if _settle(k, level, _cache[sha]["bytes"]) == "":
				out["ready"].append(k)
			continue
		if not _jobs.has(sha):
			_jobs[sha] = {"entry": entry, "state": "queued", "tries": 0, "next_try": 0.0, "gen": 0, "waiting": {}, "why": ""}
		if not _jobs[sha]["waiting"].has(k):
			out["load"].append(k)
		_jobs[sha]["waiting"][k] = level
	_trim()
	return out


## The fetches to start now: [{"sha256", "path", "gen"}], the most wanted first, never more than the budget at once.
func jobs(now: float) -> Array:
	var out := []
	var busy := 0
	for sha: String in _jobs:
		if _jobs[sha]["state"] == "fetching":
			busy += 1
	var order := []
	for k: String in wanted:
		for sha: String in _jobs:
			if _jobs[sha]["waiting"].has(k) and not order.has(sha):
				order.append(sha)
	for sha: String in order:
		var j: Dictionary = _jobs[sha]
		if busy >= budget["jobs"]:
			break
		if (j["state"] == "queued" or j["state"] == "retry") and now >= j["next_try"]:
			_gen += 1
			j["state"] = "fetching"
			j["gen"] = _gen
			j["tries"] += 1
			busy += 1
			stats["fetches"] += 1
			out.append({"sha256": sha, "path": j["entry"]["path"], "gen": _gen})
	return out


## A fetch came back: `bytes`, or `error` in words. Returns {"ready": [keys now ready], "why": "" or what went wrong}.
## Bytes that nobody is waiting for any more are checked and kept in the cache, and wake nothing up.
func fetched(job: Dictionary, bytes: PackedByteArray, error: String, now: float) -> Dictionary:
	var sha: String = job["sha256"]
	if not _jobs.has(sha) or _jobs[sha]["gen"] != job["gen"] or _jobs[sha]["state"] != "fetching":
		stats["stale"] += 1
		return {"ready": [], "why": "stale"}
	var j: Dictionary = _jobs[sha]
	if error != "":
		stats["failed"] += 1
		j["why"] = error
		if j["tries"] >= TRIES:
			j["state"] = "failed"
			j["gave_up"] = true
			j["why"] = "%s (gave up after %d tries)" % [error, TRIES]
		else:
			j["state"] = "retry"
			j["next_try"] = now + minf(RETRY_FIRST * pow(2.0, j["tries"] - 1), RETRY_MOST)
		return {"ready": [], "why": error}
	var why := T4DPack.verify(bytes, j["entry"])
	if why != "":
		stats["failed"] += 1
		j["state"] = "failed"                            # the wrong bytes: not asked for again until the manifest changes
		j["why"] = why
		return {"ready": [], "why": why}
	stats["fetched_bytes"] += bytes.size()
	_clock += 1
	_cache[sha] = {"bytes": bytes, "used": _clock}
	_cache_bytes += bytes.size()
	stats["peak_cache_bytes"] = maxi(stats["peak_cache_bytes"], _cache_bytes)
	var ready := []
	var waiting: Dictionary = j["waiting"]
	_jobs.erase(sha)
	if waiting.is_empty():
		stats["stale"] += 1
	for k: String in waiting:
		why = _settle(k, waiting[k], bytes)
		if why == "":
			ready.append(k)
		else:
			_jobs[sha] = {"entry": j["entry"], "state": "failed", "tries": j["tries"], "next_try": 0.0, "gen": j["gen"], "waiting": waiting, "why": why}
			stats["failed"] += 1
			return {"ready": [], "why": why}
	_trim()
	return {"ready": ready, "why": ""}


func _settle(k: String, level: int, bytes: PackedByteArray) -> String:
	var cell := T4DPack.read_cell(bytes, map.def_of(k.get_slice("|", 0)).pitch)
	if not (cell["problems"] as PackedStringArray).is_empty():
		return cell["problems"][0]
	_clock += 1
	_cache[entry_of(k, level)["sha256"]]["used"] = _clock
	resident[k] = {"level": level, "items": cell["items"]}
	return ""


## Keep the cache inside its budget: the files used longest ago go first, never one a wanted cube is made of.
func _trim() -> void:
	var pinned := {}
	for k: String in wanted:
		if wanted[k] != SHELL:
			pinned[entry_of(k, wanted[k])["sha256"]] = true
	while _cache_bytes > budget["cache_bytes"]:
		var oldest := ""
		for sha: String in _cache:
			if not pinned.has(sha) and (oldest == "" or _cache[sha]["used"] < _cache[oldest]["used"]):
				oldest = sha
		if oldest == "":
			return
		_cache_bytes -= (_cache[oldest]["bytes"] as PackedByteArray).size()
		_cache.erase(oldest)
		stats["evicted"] += 1


## Ask again for everything that was given up on because nothing came back (a link that was down). Files that came
## back wrong stay refused: only a new manifest can change what they should be.
func retry() -> int:
	var n := 0
	for sha: String in _jobs:
		if _jobs[sha]["state"] == "failed" and _jobs[sha].get("gave_up", false):
			_jobs[sha]["state"] = "queued"
			_jobs[sha]["tries"] = 0
			_jobs[sha]["next_try"] = 0.0
			_jobs[sha]["gave_up"] = false
			n += 1
	return n


func level_of(k: String) -> int:
	return resident[k]["level"] if resident.has(k) else SHELL


## What a cube is doing, in a word or two: "full", "preview", "loading", "waiting to try again", "failed: why", "not wanted".
func state_of(k: String) -> String:
	if not wanted.has(k):
		return "not wanted"
	if resident.has(k) and resident[k]["level"] == wanted[k]:
		return LEVEL_NAMES[wanted[k]]
	var sha: String = entry_of(k, wanted[k])["sha256"]
	if not _jobs.has(sha):
		return "loading"
	match _jobs[sha]["state"]:
		"failed":
			return "failed: " + _jobs[sha]["why"]
		"retry":
			return "waiting to try again (%s)" % _jobs[sha]["why"]
	return "loading"


## Why a traveller may not go into this cube yet, or "": it must be here in full.
func why_shut(world: String, cube: Vector3i) -> String:
	var k := key(world, cube)
	if resident.has(k) and resident[k]["level"] == FULL:
		return ""
	return "not asked for yet" if not wanted.has(k) or wanted[k] != FULL else state_of(k)


func cache_bytes() -> int:
	return _cache_bytes


func busy() -> bool:
	for sha: String in _jobs:
		if _jobs[sha]["state"] != "failed" and not (_jobs[sha]["waiting"] as Dictionary).is_empty():
			return true
	return false
