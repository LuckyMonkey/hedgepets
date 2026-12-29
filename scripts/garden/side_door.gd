extends RefCounted

## Other places the web address can open instead of the garden. The garden asks this first thing (garden.gd, _ready)
## with the page's query, and goes to the scene it names, or builds the garden when it names none.
##   /hedgepets/?viewer     the pet viewer
##   /hedgepets/?tat4d=1    the t@4D two-room test fixture (addons/tat4d/examples/two_rooms): not part of the game
## Checked by tools/checks/tat4d_view_check.gd.

const VIEWER := "res://main3d.tscn"
const TAT4D := "res://addons/tat4d/examples/two_rooms/two_rooms_view.tscn"


static func scene_for(search: String) -> String:
	for part: String in search.trim_prefix("?").split("&", false):
		var pair := part.split("=")
		if pair[0] == "tat4d" and (pair.size() < 2 or pair[1] != "0"):
			return TAT4D
	return VIEWER if search.contains("viewer") else ""
