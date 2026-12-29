class_name T4DAddress
extends RefCounted

## Where something is: which world, which habitat, and its pose in that habitat's own space. This is the only kind of
## place worth keeping: where a habitat stands in the scene (its slot) means nothing and changes. Two habitats can hold
## the same pose and be nowhere near each other.

var world := ""
var habitat := ""
var pose := Transform3D.IDENTITY


static func make(world_: String, habitat_: String, pose_: Transform3D) -> T4DAddress:
	var a := T4DAddress.new()
	a.world = world_
	a.habitat = habitat_
	a.pose = pose_
	return a


## For reading, not for parsing: tat4d://world/habitat/x,y,z
func uri() -> String:
	return "tat4d://%s/%s/%.2f,%.2f,%.2f" % [world, habitat, pose.origin.x, pose.origin.y, pose.origin.z]
