extends Node3D
## Pictures of the entity in a plain lit studio.
## Run: godot --path . res://tests/model.tscn -- /output/folder
func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0]
	get_window().size = Vector2i(1500, 900)
	var env := WorldEnvironment.new()
	env.environment = Looks.environment()
	env.environment.volumetric_fog_enabled = false
	env.environment.background_color = Color(0.03, 0.03, 0.035)
	add_child(env)
	for l: Array in [[Vector3(-2, 3.2, -2.5), 5.0, Color(1, 0.93, 0.85)], [Vector3(2.5, 1.5, -1.5), 1.2, Color(0.6, 0.75, 1)], [Vector3(1.5, 3, 2.5), 3.0, Color(0.8, 0.85, 1)]]:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.light_energy = l[1]
		o.light_color = l[2]
		o.omni_range = 9
		o.shadow_enabled = true
		add_child(o)
	Props.mesh(self, Vector3(0, -0.05, 0), Vector3(12, 0.1, 12), Looks.concrete(Color(0.3, 0.3, 0.3)))
	var cam := Camera3D.new()
	cam.fov = 38
	add_child(cam)
	var body := EntityBody.new()
	var stand := StaticBody3D.new()
	add_child(stand)
	stand.add_child(body)
	body.setup(stand)
	body.up = 1.0
	body.wants_up = true
	for v: Array in [
		["front", Vector3(0.7, 1.5, -4.6), Vector3(0, 1.27, 0), 0, 0], ["back", Vector3(2.8, 1.7, 3.6), Vector3(0, 1.27, 0), 0, 0],
		["side", Vector3(4.6, 1.4, 0), Vector3(0, 1.27, 0), 0, 0], ["face", Vector3(0.22, 2.2, -1.45), Vector3(0, 2.22, -0.3), 0, 0],
		["hand", Vector3(0.9, 1.0, -1.3), Vector3(0.45, 0.85, 0), 0, 0], ["creep", Vector3(2.6, 1.0, -3.4), Vector3(0, 1.1, 0), 0, 1],
		["chase", Vector3(1.9, 1.2, -3.9), Vector3(0, 1.2, -0.3), 1, 0], ["grab", Vector3(0.15, 1.6, -1.75), Vector3(0, 2.0, 0), 1, 0]]:
		body.fury = v[3]
		body.creep = v[4]
		for i in 40:
			body.walk(0.06 if v[3] else 0.02, 0.016, v[3] == 1, v[4] == 1)
		cam.look_at_from_position(v[1], v[2])
		await get_tree().create_timer(0.15).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("model_%s.png" % v[0]))
	# The face shut, close to
	body.fury = 0.0
	for i in 30:
		body.walk(0.0, 0.016, false, false)
	cam.look_at_from_position(body.face() - body.skel.global_basis.z * 0.0 + Vector3(0.25, 0.1, -0.8), body.face())
	await get_tree().create_timer(0.15).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("model_shut.png"))
	# On all fours
	body.wants_up = false
	body.kill = -1.0
	body.up = 0.0
	for v: Array in [["crawl", Vector3(2.6, 1.3, -2.6), 0.6, false, false, 9], ["crawl_side", Vector3(3.9, 0.7, -0.1), 0.6, false, false, 0], ["crawl_front", Vector3(0.3, 0.6, -3.6), 0.6, false, false, 13], ["crawl_low", Vector3(2.0, 0.6, -2.8), 0.6, false, true, 0], ["crawl_chase", Vector3(2.4, 0.9, -3.0), 5.0, true, false, 4], ["crawl_top", Vector3(0.2, 4.5, -0.3), 1.3, false, false, 6]]:
		body.fury = 1.0 if v[3] else 0.0
		body.creep = 1.0 if v[4] else 0.0
		for i in 60 + int(v[5]):
			body.walk(float(v[2]) * 0.016, 0.016, v[3], v[4])
		cam.look_at_from_position(v[1], Vector3(0, 0.6, -0.1))
		await get_tree().create_timer(0.15).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("model_%s.png" % v[0]))
	for v: Array in [["hunch", 0.4], ["fly", 0.65], ["land", 1.0]]:
		body.fury = 1.0
		for i in 3:
			body.leap = v[1]
			body.walk(0.0, 0.016, true, false)
		cam.look_at_from_position(Vector3(4.4, 1.2, -1.6), Vector3(0, 0.8, -0.1))
		await get_tree().create_timer(0.15).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("model_leap_%s.png" % v[0]))
	body.leap = -1.0
	body.up = 1.0
	for t: float in [0.1, 0.35, 0.55, 0.85]:
		body.fury = 1.0
		body.kill = t
		body.walk(0.0, 0.016, true, false)
		cam.look_at_from_position(Vector3(2.0, 2.0, -1.0), Vector3(0, 2.0, -0.35))
		await get_tree().create_timer(0.1).timeout
		body.kill = t
		body.walk(0.0, 0.016, true, false)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("model_kill%d.png" % int(t * 100)))
	for t: float in [0.3, 0.4, 0.45, 0.6, 0.8]:
		for i in 3:
			body.kill = t
			body.walk(0.0, 0.0, true, false)
		var at := body.face()
		var fwd := -(body.skel.global_transform * body.skel.get_bone_global_pose(body.bone.head)).basis.orthonormalized().z
		for v: Array in [["front", fwd * 0.95], ["side", (fwd + Vector3(1.0, 0.3, 0)).normalized() * 1.1]]:
			cam.look_at_from_position(at + v[1], at)
			await get_tree().create_timer(0.1).timeout
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("model_open%d_%s.png" % [int(t * 100), v[0]]))
	get_tree().quit()
