class_name T4DProbe
extends RefCounted

## For hosts that move with physics bodies: is there really something to stand on? A habitat that is built and in the
## tree may still have no colliders in the physics space, and a traveller carried into it would fall for ever. A host
## uses this in its `T4DWorld.ready_check`.


## How far below `point` (in the habitat's own space) the habitat's own ground is, or -1.0 if there is none within
## `reach`. Only colliders that belong to the habitat count: a traveller standing there is looked through.
static func ground_under(habitat: Node3D, point: Vector3, reach := 2.0) -> float:
	if habitat == null or not habitat.is_inside_tree():
		return -1.0
	var space := habitat.get_world_3d().direct_space_state
	var from := habitat.global_transform * point
	var to := habitat.global_transform * (point + Vector3.DOWN * reach)
	var skip: Array[RID] = []
	for k in range(8):
		var ask := PhysicsRayQueryParameters3D.create(from, to)
		ask.exclude = skip
		var hit := space.intersect_ray(ask)
		if hit.is_empty():
			return -1.0
		var what := hit["collider"] as Node
		if what != null and (what == habitat or habitat.is_ancestor_of(what)):
			return from.distance_to(hit["position"])
		skip.append(hit["rid"])
	return -1.0
