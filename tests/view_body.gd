extends RefCounted
## The entity down a hallway, the way it is met: by light, and by lidar in the dark.
## Then what it costs to draw with its face in yours.
static func run(t: Node) -> void:
	seed(5)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	var m := g.monster
	var e := f.cell_pos(f.exit_cell)
	g.player.set_physics_process(false)
	m.rotation.y = PI
	for v: Array in [["near", 3.2, 0.0, 0.0, 0.0], ["mid", 6.0, 0.0, 0.0, 0.0], ["far", 11.0, 0.0, 0.0, 0.0], ["stalk", 5.0, 0.0, 1.0, 0.0], ["chase", 5.0, 0.0, 0.0, 1.0], ["ceiling", 5.0, PI, 1.0, 0.0], ["wall", 5.0, PI / 2, 0.0, 0.0]]:
		m.global_position = e + Vector3(0.0, 0, -float(v[1]))
		m.body.climb = v[2]
		m.body.wall_gap = 1.72 if v[0] == "wall" else 0.0
		m.body.creep = v[3]
		m.body.fury = v[4]
		for i in 47:
			m.body.walk(0.07 if v[4] else 0.03, 0.016, v[4] > 0.5, v[3] > 0.5)
		m.body.fit_hulls()
		await t.stand(e, m.global_position)
		g.player.cam.rotation.x = 0.12 if v[0] == "ceiling" else -0.10
		if not g.god:
			g.god = true
		g._cheat_key(KEY_F2)
		await t.snap("body_%s_lit" % v[0])
		g._cheat_key(KEY_F2)
		g.player.lidar.spread = 0.45
		t.scan(5000)
		await t.snap("body_%s_dots" % v[0])
		g.player.lidar.mm.visible_instance_count = 0
		g.player.lidar.count = 0
		g.player.lidar.next = 0
	m.body.climb = 0.0
	m.body.creep = 0.0
	m.global_position = e + Vector3(0, 0, -1.8)
	m.body.wall_gap = 0.0
	m.body.walk(0.0, 0.016, false, false)
	g._cheat_key(KEY_F2)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(t.get_viewport().get_viewport_rid(), true)
	for there: bool in [true, false]:
		m.visible = there
		await t.wait(1.0)
		var gpu := 0.0
		for i in 200:
			await t.get_tree().process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(t.get_viewport().get_viewport_rid()) / 200.0
		print("GPU %s it: %.2f ms" % ["with" if there else "without", gpu])
	var was := Time.get_ticks_usec()
	for i in 2000:
		m.body.walk(0.03, 0.016, false, false)
	print("posing: %.3f ms a frame" % ((Time.get_ticks_usec() - was) / 2000000.0))
