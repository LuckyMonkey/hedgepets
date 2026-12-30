class_name T4DPackSource
extends Node

## Where a cube pack's files come from while the game runs: a folder on this machine, or an address on the web. One
## call, fetch(path), which may be awaited; it answers [bytes, error]. It only ever asks for a path that T4DPack would
## accept (inside the pack, a .json file), and never reads more than T4DPack.MAX_CELL bytes.
##
## `slow` adds a wait to every answer and `broken` makes some paths fail: both are for trying out what a traveller
## sees on a bad link, and do nothing unless set.

const TIMEOUT := 20.0

var base := ""                           # "https://host/dir/" or a folder
var slow := 0.0                          # seconds added to every answer
var broken := {}                         # path -> true: answer "no answer" instead of asking
var asked := 0
var bytes_in := 0


func is_web() -> bool:
	return base.begins_with("http://") or base.begins_with("https://")


func fetch(path: String) -> Array:
	var why := T4DPack.path_problem(path)
	if why != "":
		return [PackedByteArray(), why]
	asked += 1
	if slow > 0.0:
		await get_tree().create_timer(slow).timeout
	if broken.has(path):
		return [PackedByteArray(), "no answer"]
	var out: Array
	if is_web():
		out = await _from_web(path)
	else:
		out = _from_folder(path)
	bytes_in += (out[0] as PackedByteArray).size()
	return out


func _from_folder(path: String) -> Array:
	var full := base.path_join(path)
	if not FileAccess.file_exists(full):
		return [PackedByteArray(), "no such file"]
	var f := FileAccess.open(full, FileAccess.READ)
	if f == null:
		return [PackedByteArray(), "could not be opened"]
	if f.get_length() > T4DPack.MAX_CELL:
		return [PackedByteArray(), "too big"]
	return [f.get_buffer(f.get_length()), ""]


func _from_web(path: String) -> Array:
	var req := HTTPRequest.new()
	req.timeout = TIMEOUT
	req.body_size_limit = T4DPack.MAX_CELL
	req.max_redirects = 0
	add_child(req)
	var err := req.request(base.path_join(path) if not base.ends_with("/") else base + path)
	if err != OK:
		req.queue_free()
		return [PackedByteArray(), "could not ask (%d)" % err]
	var got: Array = await req.request_completed
	req.queue_free()
	if got[0] != HTTPRequest.RESULT_SUCCESS:
		return [PackedByteArray(), "no answer (%d)" % got[0]]
	if got[1] != 200:
		return [PackedByteArray(), "the server said %d" % got[1]]
	return [got[3], ""]
