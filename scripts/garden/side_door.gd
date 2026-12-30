extends RefCounted

## Other places the web address can open instead of the garden. The garden asks this first thing (garden.gd, _ready)
## with the page's query, and goes to the scene it names, or builds the garden when it names none.
##   /hedgepets/?viewer       the pet viewer
##   /hedgepets/?tat4d=1      the t@4D two-room test fixture (addons/tat4d/examples/two_rooms): not part of the game
##   /hedgepets/?tat4d=poly   the t@4D polycube demo (addons/tat4d/examples/polycube): worlds fetched from a pack
##                            beside the build (tat4d_packs/), not part of the game
##   /hedgepets/?tat4d=walk   walking and riding in worlds made of giant cubes (scripts/garden/worlds): not part of the game
## Checked by tools/checks/tat4d_view_check.gd, tools/checks/tat4d_poly_view_check.gd and tools/checks/tat4d_walk_check.gd.

const VIEWER := "res://main3d.tscn"
const TAT4D := "res://addons/tat4d/examples/two_rooms/two_rooms_view.tscn"
const TAT4D_POLY := "res://addons/tat4d/examples/polycube/poly_view.tscn"
const TAT4D_WALK := "res://scripts/garden/worlds/world_walk.tscn"


static func scene_for(search: String) -> String:
	for part: String in search.trim_prefix("?").split("&", false):
		var pair := part.split("=")
		if pair[0] == "tat4d" and pair.size() == 2 and pair[1] == "poly":
			return TAT4D_POLY
		if pair[0] == "tat4d" and pair.size() == 2 and pair[1] == "walk":
			return TAT4D_WALK
		if pair[0] == "tat4d" and (pair.size() < 2 or pair[1] != "0"):
			return TAT4D
	return VIEWER if search.contains("viewer") else ""
