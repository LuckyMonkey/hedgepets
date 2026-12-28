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


## Rest, and give its picture's memory back until it's next used.
func let_go() -> void:
	rest()
	view.size = Vector2i(2, 2)
