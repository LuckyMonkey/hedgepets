extends SceneTree

## Writes the cube packs of the two examples to disk from their fixtures: polydemo (examples/polycube, looked at and
## ridden through) and walkabout (examples/walkabout, walked in). A pack is what the web build fetches from beside
## itself; it is never inside the build.
##   godot --headless --path . --script tools/tat4d/write_poly_packs.gd [-- <folder> [polydemo | walkabout]]
## With no folder both go to deploy/web/tat4d_packs/. Files of an older pack that are no longer made are removed.

const PACKS := {
	"polydemo": preload("res://addons/tat4d/examples/polycube/poly_fixtures.gd"),
	"walkabout": preload("res://addons/tat4d/examples/walkabout/walk_fixtures.gd"),
}


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var ok := true
	if args.size() > 0:
		var id: String = args[1] if args.size() > 1 else "polydemo"
		ok = PACKS.has(id) and _write(id, args[0])
		if not PACKS.has(id):
			print("FAIL write_poly_packs: no pack called ", id)
	else:
		for id: String in PACKS:
			ok = _write(id, ProjectSettings.globalize_path("res://deploy/web/tat4d_packs/" + id)) and ok
	quit(0 if ok else 1)


func _write(id: String, dir: String) -> bool:
	var pack: Dictionary = PACKS[id].pack()
	if not (pack["problems"] as PackedStringArray).is_empty():
		print("FAIL write_poly_packs, %s: %s" % [id, pack["problems"]])
		return false
	var old := _list(dir, "")
	var bytes := 0
	for path: String in pack["files"]:
		DirAccess.make_dir_recursive_absolute(dir.path_join(path).get_base_dir())
		var f := FileAccess.open(dir.path_join(path), FileAccess.WRITE)
		f.store_buffer(pack["files"][path])
		f.close()
		bytes += (pack["files"][path] as PackedByteArray).size()
		old.erase(path)
	for path: String in old:
		DirAccess.remove_absolute(dir.path_join(path))
	print("wrote %d files, %d bytes, to %s (%d old files removed)" % [pack["files"].size(), bytes, dir, old.size()])
	return true


func _list(dir: String, under: String) -> Array:
	var out := []
	var d := DirAccess.open(dir.path_join(under))
	if d == null:
		return out
	for f: String in d.get_files():
		if f.ends_with(".json"):
			out.append(under.path_join(f))
	for sub: String in d.get_directories():
		out.append_array(_list(dir, under.path_join(sub)))
	return out
