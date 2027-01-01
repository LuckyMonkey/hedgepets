class_name WoodsPack
extends RefCounted

## Web-only lazy fetch for the compiled woods resource pack. Desktop/editor builds read res:// directly.
## The pack is kept in the browser's persistent user filesystem, so a second visit does not download it again.
## The file name carries the build, so a new build does not keep the old woods.

const PACK_PATH := "user://woods-" + Telemetry.VERSION + ".pck"
static var _ready := false
static var _loading := false

static func ensure() -> bool:
	if _ready or not OS.has_feature("web"):
		return true
	if ResourceLoader.exists("res://world/woods_compiled.scn"):
		_ready = true
		return true
	if FileAccess.file_exists(PACK_PATH) and ProjectSettings.load_resource_pack(PACK_PATH, false):
		_ready = true
		return true
	if _loading:
		return false
	_loading = true
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		_loading = false
		return false
	_forget_old()
	# HTTPRequest refuses an address without a host ("/hedgepets/woods.pck"), so the page says where it is.
	var url := str(JavaScriptBridge.eval("new URL('woods.pck?v=%s', document.baseURI).href" % Telemetry.VERSION))
	var request := HTTPRequest.new()
	tree.root.add_child(request)
	request.timeout = 12.0                                    # about what the pack saves: on a slow line build the woods here
	request.download_chunk_size = 4 * 1024 * 1024             # one chunk a frame: the usual 64 KB makes 270 frames of it
	var err := request.request(url)
	if err != OK:
		request.queue_free()
		_loading = false
		return false
	var result: Array = await request.request_completed
	var ok := int(result[0]) == HTTPRequest.RESULT_SUCCESS and int(result[1]) == 200
	if ok:
		# Not download_file: on the web (4.7.2) that file is still empty when the request says it is done.
		var file := FileAccess.open(PACK_PATH, FileAccess.WRITE)
		if file != null:
			file.store_buffer(result[3])
			file.close()
		ok = ProjectSettings.load_resource_pack(PACK_PATH, false)
	if not ok and FileAccess.file_exists(PACK_PATH):          # not a pack after all
		DirAccess.remove_absolute(PACK_PATH)
	request.queue_free()
	_loading = false
	_ready = ok
	return ok


static func _forget_old() -> void:
	for f in DirAccess.get_files_at("user://"):
		if f.begins_with("woods") and f.ends_with(".pck"):
			DirAccess.remove_absolute("user://" + f)
