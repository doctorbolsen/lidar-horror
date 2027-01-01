class_name PuddleMirror
extends SubViewport
## Planar reflection for puddles. All puddles lie on the floor, so one camera
## mirrored below it serves them all. Runs only when there is something to see.

var facility: Facility
var cam := Camera3D.new()
var wanted := false ## there is something to see
var _rest := false ## it was drawn last frame, so not in this one

func _ready() -> void:
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	positional_shadow_atlas_size = 1024
	cam.cull_mask = 0xFFFFF & ~(Looks.FLOOR_LAYER | Looks.DATA_LAYER)
	cam.environment = Environment.new() # plain: no fog or ambient occlusion
	cam.environment.background_mode = Environment.BG_COLOR
	cam.environment.background_color = Color.BLACK
	add_child(cam)
	cam.make_current()

func _process(_dt: float) -> void:
	var eye := get_parent().get_viewport().get_camera_3d()
	wanted = Settings.gfx.mirrors and eye != null and not Crawlways.inside(eye.global_position) and facility.lit_near(eye.global_position) and (facility.deluge != null and facility.deluge.in_view(eye, 16.0) or facility.puddles.any(
		func(p: Vector3) -> bool: return Vector2(p.x - eye.global_position.x, p.y - eye.global_position.z).length() < 16.0))
	facility.puddle_mat.set_shader_parameter("mirror_on", 1.0 if wanted else 0.0)
	if not wanted:
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		_rest = false
		return
	# In the rain it hardly ever gets a rest, and the ripples blur it anyway
	var raining := facility.deluge != null
	# and every other frame will do. The shader looks things up by where the camera was.
	_rest = raining and not _rest
	if raining and not _rest:
		render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var want := Vector2i(get_window().size) / (3 if raining else 2)
	cam.far = 20.0 if raining else 4000.0
	if size != want:
		size = want.max(Vector2i(2, 2))
	# Reflect position and axes in the floor. Flipping the up axis keeps it a
	# proper rotation; the shader turns the picture the right way up again.
	var m := Vector3(1, -1, 1)
	var b := eye.global_basis.orthonormalized()
	cam.global_transform = Transform3D(Basis(b.x * m, -(b.y * m), b.z * m), eye.global_position * m)
	cam.fov = eye.fov
	cam.near = eye.near
	facility.puddle_mat.set_shader_parameter("mirror_view", cam.get_camera_projection() * Projection(cam.global_transform.affine_inverse()))
