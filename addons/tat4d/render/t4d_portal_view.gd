class_name T4DPortalView
extends Node

## A live look through one opening: a camera on the far side, matched to the main camera, and the surface that shows its
## picture. Keep a small pool of these and move them to the openings that matter. The surface is on its own render layer,
## which only the main camera draws, so a view never contains itself.

const LAYER := 1 << 19

var view: SubViewport
var eye: Camera3D
var surface: MeshInstance3D
var key := ""                            # what it's showing (host's choice), "" when idle
var _mat: ShaderMaterial


func _init() -> void:
	view = SubViewport.new()
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	view.positional_shadow_atlas_size = 0
	add_child(view)
	eye = Camera3D.new()
	view.add_child(eye)
	surface = MeshInstance3D.new()
	surface.mesh = QuadMesh.new()
	surface.layers = LAYER
	surface.visible = false
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://addons/tat4d/render/t4d_portal.gdshader")
	_mat.set_shader_parameter("live", 1.0)
	_mat.set_shader_parameter("push", 1.6)
	surface.material_override = _mat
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
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


## Faces into the habitat: the quad's front is +Z, a socket's +Z is out.
static func facing_in(frame: Transform3D) -> Transform3D:
	return frame * Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)


## Show what's beyond the opening at `frame` (global), seen from `cam`. `map` carries this side to that side.
func show_through(cam: Camera3D, frame: Transform3D, size: Vector2, map: Transform3D, env: Environment, pixels: Vector2i) -> void:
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
	eye.near = clampf(nearest - 1.8, 0.05, cam.far * 0.5)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func rest() -> void:
	key = ""
	surface.visible = false
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
