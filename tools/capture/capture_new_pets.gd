extends SceneTree

## Just the named pets in the viewer, front three-quarter and from behind:
##   /tmp/hedgepets-views/pet_<name>_three_quarter<tag>.png and pet_<name>_behind<tag>.png
##   PETS="Hedgerow,Moonbeam" xvfb-run -a godot --audio-driver Dummy --path . --script tools/capture/capture_new_pets.gd
## Before/after of a species.json change without a second checkout: SPECIES_FILE=/path/to/old/species.json builds the
## named pets from that file instead (same builder; a name the roster doesn't have is added, for trying a look out),
## OUT_TAG=_before names the pictures.
func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	Motion.speed = 0.0
	DirAccess.make_dir_recursive_absolute("/tmp/hedgepets-views")
	var want := OS.get_environment("PETS").split(",", false)
	var tag := OS.get_environment("OUT_TAG")
	var scene: Node = (load("res://main3d.tscn") as PackedScene).instantiate()
	root.add_child(scene)
	scene.set_process_input(false)
	var other := OS.get_environment("SPECIES_FILE")
	if other != "":
		var theirs := {}
		for p: CharacterArtProfile in SpeciesBuilder.load_all(other):
			theirs[p.pet_name] = p
		for i in range(scene.PETS.size()):
			if theirs.has(scene.PETS[i].pet_name):
				scene.PETS[i] = theirs[scene.PETS[i].pet_name]
				theirs.erase(scene.PETS[i].pet_name)
		scene.PETS.append_array(theirs.values())               # names the roster doesn't have: tried-out looks
	for i in range(scene.PETS.size()):
		if not want.has(scene.PETS[i].pet_name):
			continue
		scene._load_pet(i)
		scene.set_view("THREE_QUARTER")
		for f in range(900):                              # the pet builds in slices: wait until it is whole
			await process_frame
			if f > 10 and not scene.pet_node.building:
				break
		for shot: Array in [["three_quarter", 0.0], ["behind", 2.2]]:
			scene._yaw = shot[1]
			scene._yaw_velocity = 0.0
			for f in range(10):
				await process_frame
			root.get_texture().get_image().save_png("/tmp/hedgepets-views/pet_%s_%s%s.png" % [scene.PETS[i].pet_name.to_lower(), shot[0], tag])
		print("saved ", scene.PETS[i].pet_name)
	quit()
