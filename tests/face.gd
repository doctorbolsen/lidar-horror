extends Node3D
## Its face, close to: shut and coming apart, in white light and in red, and a lidar view.
## Run: godot --path . res://tests/face.tscn -- /output/folder
func _ready() -> void:
	seed(3) # it holds its head the same way every time
	var out := OS.get_cmdline_user_args()[0]
	get_window().size = Vector2i(1500, 1050)
	var env := WorldEnvironment.new()
	env.environment = Looks.environment()
	env.environment.volumetric_fog_enabled = false
	add_child(env)
	var lamp := OmniLight3D.new()
	lamp.omni_range = 9
	lamp.shadow_enabled = true
	add_child(lamp)
	var cam := Camera3D.new()
	add_child(cam)
	var stand := StaticBody3D.new()
	add_child(stand)
	var body := EntityBody.new()
	stand.add_child(body)
	body.setup(stand)
	body.up = 1.0
	body.wants_up = true
	body.hangs = true
	body.hang = 1.0
	body.walk(0.0, 0.01, false, false)
	var sheet := Image.create(3000, 2100, false, Image.FORMAT_RGB8)
	var n := 0
	# name, share open, jaw, camera from the face, field of view, lamp from the face, energy, red
	for v: Array in [
		[0.0, 0.10, Vector3(0.0, -0.02, -0.75), 40, Vector3(-0.6, 0.7, -1.0), 2.2, false],
		[0.0, 0.10, Vector3(0.50, 0.04, -0.55), 40, Vector3(-0.3, 0.8, -1.0), 2.2, false],
		[0.0, 0.10, Vector3(0.75, 0.0, 0.0), 45, Vector3(0.5, 0.7, -0.6), 2.2, false],
		[0.0, 0.06, Vector3(0.05, -0.25, -0.75), 50, Vector3(0.28, -0.35, -0.55), 1.2, true],
		[0.0, -0.25, Vector3(0.05, -0.15, -0.75), 50, Vector3(0.28, 0.45, -0.45), 1.2, true],
		[0.25, -0.1, Vector3(0.05, -0.15, -0.75), 50, Vector3(0.28, 0.25, -0.55), 1.2, true],
		[0.5, -0.2, Vector3(0.05, -0.1, -0.75), 50, Vector3(0.28, 0.25, -0.55), 1.4, true],
		[1.0, -0.25, Vector3(0.05, -0.1, -0.75), 50, Vector3(0.28, 0.25, -0.55), 1.4, true],
		[1.0, -0.25, Vector3(0.45, 0.0, -0.6), 50, Vector3(-0.3, 0.4, -0.8), 2.0, false]]:
		for i in 60:
			body.walk(0.0, 0.01, false, false)
		body._split(v[0])
		body._jaw(v[1], 0.02 * v[0])
		var at := body.face()
		var head := (body.skel.global_transform * body.skel.get_bone_global_pose(body.bone.head)).basis.orthonormalized()
		cam.fov = v[3] - 10.0
		cam.look_at_from_position(at + head * (v[2] as Vector3), at)
		lamp.global_position = at + head * (v[4] as Vector3)
		lamp.light_energy = v[5]
		lamp.light_color = Color(1.0, 0.42, 0.34) if v[6] else Color.WHITE
		await get_tree().create_timer(0.1).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		img.resize(1000, 700)
		sheet.blit_rect(img, Rect2i(0, 0, 1000, 700), Vector2i(n % 3 * 1000, n / 3 * 700))
		if n in [0, 1, 4]:
			img = get_viewport().get_texture().get_image()
			img.save_png(out.path_join("face_%d.png" % n))
		n += 1
	sheet.resize(1800, 1260)
	sheet.save_png(out.path_join("face.png"))
	get_tree().quit()
