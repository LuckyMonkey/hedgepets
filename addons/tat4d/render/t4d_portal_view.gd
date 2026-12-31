class_name T4DPortalView
extends Node

## A live look through one opening: a camera on the far side, matched to the main camera, and the surface that shows its
## picture. Keep a small pool of these and move them to the openings that matter. The surface is on its own render layer,
## which only the main camera draws, so a view never contains itself.

const LAYER := 1 << 19
## An opening's picture is drawn this far behind it, so that a traveller who is part way through (T4DWorld.COMMIT, and half
## a body) is in front of it. So nothing else may stand within CLEAR outside an opening: it would be in front too.
const PUSH := 1.6
const CLEAR := 2.0
## A camera this near an opening is too near to be shown a picture in it (the surface meets the near plane): it should
## already be in the room it is looking into. See is_through.
const TOO_NEAR := 0.12
const CLEARING := 0.35                   # seconds for a plain surface to turn into a view (share_out)

var view: SubViewport
var eye: Camera3D
var surface: MeshInstance3D
var key := ""                            # what it's showing (host's choice), "" when idle
var _mat: ShaderMaterial
var _clearing: Tween


func _init() -> void:
	view = SubViewport.new()
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.positional_shadow_atlas_size = 0
	add_child(view)
	eye = Camera3D.new()
	view.add_child(eye)
	surface = still(Vector2.ONE, Color.BLACK)
	surface.layers = LAYER
	surface.visible = false
	_mat = surface.material_override
	_mat.set_shader_parameter("live", 1.0)
	_mat.set_shader_parameter("push", PUSH)
	add_child(surface)


func _ready() -> void:
	_mat.set_shader_parameter("view", view.get_texture())


## A still surface for an opening nobody is drawing a view for: a colour like the air on the far side.
static func still(size: Vector2, mist: Color) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	n.mesh = q
	var m := ShaderMaterial.new()
	m.shader = preload("res://addons/tat4d/render/t4d_portal.gdshader")
	m.set_shader_parameter("mist", mist)
	m.set_shader_parameter("push", PUSH + 0.1)           # (behind a live view of the same opening)
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


## Can this camera see any of an opening at `frame` (global)? Not from behind it, nor when all of it is outside the
## picture. Nothing need be drawn for one it can't see.
static func in_sight(cam: Camera3D, frame: Transform3D, size: Vector2) -> bool:
	if (frame.affine_inverse() * cam.global_position).z > 0.0:
		return false
	var left: PackedVector3Array = []
	for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		left.append(frame * Vector3(c.x * size.x, c.y * size.y, 0.0))
	var sides := cam.get_frustum()
	sides[0] = Plane(cam.global_basis.z, cam.global_position)        # the near plane, but at the eye: an opening the camera is just going through is still in sight
	for side: Plane in sides:
		left = Geometry3D.clip_polygon(left, side)
		if left.size() < 3:
			return false
	return true


## Is a camera at `pose` on the far side of the opening at `frame`? In the last few centimetres either way it counts as
## being in whichever room it looks into, so that it is never close up against a picture. (Whether it is in line with
## the opening at all is the host's to say.)
static func is_through(pose: Transform3D, frame: Transform3D) -> bool:
	var z := (frame.affine_inverse() * pose.origin).z
	return z > TOO_NEAR or (z > -TOO_NEAR and pose.basis.z.dot(frame.basis.z) < 0.0)


## Give a small pool of views to the openings that want one, best first; a view stays on the opening it is on.
## `wanted`: [{"key", "frame", "size", "map", "env", "mist"}], as show_through takes them. `soft`: the camera has just come
## into a room, where the openings had plain surfaces a moment ago: a view that starts now clears out of that colour.
static func share_out(pool: Array[T4DPortalView], wanted: Array, cam: Camera3D, share: float, soft := false) -> void:
	wanted = wanted.slice(0, pool.size())
	var idle: Array[T4DPortalView] = []
	var on := {}
	for v in pool:
		if v.key != "" and wanted.any(func(w: Dictionary) -> bool: return w["key"] == v.key):
			on[v.key] = v
		else:
			idle.append(v)
	for w: Dictionary in wanted:
		var v: T4DPortalView = on.get(w["key"], null)
		if v == null:
			v = idle.pop_back()
			v.key = w["key"]
			v._clear(w["mist"], CLEARING if soft else 0.0)
		v.show_through(cam, w["frame"], w["size"], w["map"], w["env"], share)
	for v in idle:
		if v.key != "":
			v.rest()


## Faces into the habitat: the quad's front is +Z, a socket's +Z is out.
static func facing_in(frame: Transform3D) -> Transform3D:
	return frame * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)


## Show what's beyond the opening at `frame` (global), seen from `cam`. `map` carries this side to that side. `share` is how
## fine the picture is, of the screen's own resolution.
func show_through(cam: Camera3D, frame: Transform3D, size: Vector2, map: Transform3D, env: Environment, share: float) -> void:
	var screen := cam.get_viewport()
	var pixels := Vector2i((Vector2((screen as Window).size) if screen is Window else screen.get_visible_rect().size) * share).max(Vector2i(64, 64))
	if view.size != pixels:
		view.size = pixels
	(surface.mesh as QuadMesh).size = size
	surface.global_transform = facing_in(frame)
	surface.visible = true
	eye.global_transform = map * cam.global_transform
	eye.fov = cam.fov
	eye.keep_aspect = cam.keep_aspect
	eye.far = cam.far
	eye.cull_mask = cam.cull_mask & ~LAYER
	eye.environment = env
	# nothing nearer than the opening is wanted, but for a traveller part way through it
	var inv := cam.global_transform.affine_inverse()
	var nearest := INF
	for c: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(-0.5, 0.5), Vector2(0.5, 0.5)]:
		nearest = minf(nearest, -(inv * (frame * Vector3(c.x * size.x, c.y * size.y, 0.0))).z)
	eye.near = clampf(nearest - PUSH - 0.2, 0.05, cam.far * 0.5)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func rest() -> void:
	key = ""
	surface.visible = false
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED


## Turn from a plain colour into the picture over `seconds`.
func _clear(mist: Color, seconds: float) -> void:
	if _clearing != null:
		_clearing.kill()
	_mat.set_shader_parameter("mist", mist)
	_mat.set_shader_parameter("live", 0.0 if seconds > 0.0 else 1.0)
	if seconds > 0.0:
		_clearing = create_tween()
		_clearing.tween_property(_mat, "shader_parameter/live", 1.0, seconds)


func is_clear() -> bool:
	return _clearing == null or not _clearing.is_running()


## Rest, and give its picture's memory back until it's next used.
func let_go() -> void:
	rest()
	view.size = Vector2i(2, 2)
