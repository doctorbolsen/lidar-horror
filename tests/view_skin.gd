extends RefCounted
## The entity's skin: in red light from afar and close to, and what it costs to draw
## when it fills the picture. With a third word, `cost`, only the cost; LOW to HIGH is 0 to 2.
static func run(t: Node) -> void:
	seed(5)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	var m := g.monster
	var args := OS.get_cmdline_user_args()
	var e := f.cell_pos(f.exit_cell)
	g.god = true
	g.player.set_physics_process(false)
	g.events.process_mode = Node.PROCESS_MODE_DISABLED
	g.grain.visible = false
	g.hud.visible = false
	f.set_red_lights(true)
	m.rotation.y = PI
	var cam := Camera3D.new()
	g.add_child(cam)
	cam.fov = 75
	if not args.has("cost"):
		for far: float in [3.0, 8.0, 15.0]:
			m.global_position = e + Vector3(0, 0, -far)
			for i in 47:
				m.body.walk(0.03, 0.016, false, false)
			await t.stand(e, m.global_position)
			await t.wait(0.5)
			await t.snap("skin_%02dm" % far)
	m.global_position = e + Vector3(0, 0, -3.0)
	m.body.wants_up = true
	m.body.up = 1.0
	m.body.hang = 1.0
	m.body.hangs = true
	m.body.walk(0.0, 0.01, false, false)
	m.set_process(false)
	var at := m.body.face()
	var head := (m.body.skel.global_transform * m.body.skel.get_bone_global_pose(m.body.bone.head)).basis.orthonormalized()
	cam.make_current()
	# from the face, and what to look at from there
	for v: Array in [["face", Vector3(0.05, 0.03, -0.42), Vector3.ZERO], ["chest", Vector3(0.2, -0.45, -0.75), Vector3(0.05, -0.55, 0.0)]]:
		cam.look_at_from_position(at + head * (v[1] as Vector3), at + head * (v[2] as Vector3))
		await t.wait(0.4)
		if not args.has("cost"):
			await t.snap("skin_" + v[0])
			continue
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		var view: RID = t.get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(view, true)
		for which: int in [0, 2]:
			Settings.gfx = Graphics.PRESETS[which].duplicate()
			Settings.changed.emit()
			var took := []
			for there: bool in [true, false, true, false]:
				m.visible = there
				for i in 30:
					await t.get_tree().process_frame
				var gpu := []
				for i in 120:
					await t.get_tree().process_frame
					gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
				gpu.sort()
				took.append(gpu[60])
			m.visible = true
			print("%-5s %-4s with %5.2f %5.2f  without %5.2f %5.2f" % [v[0], Graphics.NAMES[which], took[0], took[2], took[1], took[3]])
