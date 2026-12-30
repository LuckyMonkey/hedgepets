extends SceneTree

## Writes the polycube demo's cube pack to disk from its fixtures (addons/tat4d/examples/polycube/poly_fixtures.gd).
## The pack is what the web build fetches from beside itself; it is never inside the build.
##   godot --headless --path . --script tools/tat4d/write_poly_packs.gd [-- <folder>]
## The folder defaults to deploy/web/tat4d_packs/polydemo. Files of an older pack that are no longer made are removed.

const Fixtures := preload("res://addons/tat4d/examples/polycube/poly_fixtures.gd")


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else ProjectSettings.globalize_path("res://deploy/web/tat4d_packs/polydemo")
	var pack: Dictionary = Fixtures.pack()
	if not (pack["problems"] as PackedStringArray).is_empty():
		print("FAIL write_poly_packs: ", pack["problems"])
		quit(1)
		return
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
	quit(0)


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
