## The bench of the opening scene from close by, and then every moment of putting the
## eyepiece on and taking the lidar.
static func run(t) -> void:
	var g: Game = t.g
	g.skip_intro = false
	seed(5)
	g.start()
	while g.intro.clock < 1.5:
		await t.get_tree().process_frame
	g.intro.set_process(false)
	g.intro.scanner.visible = true
	g.intro.radar.visible = false
	var cam := Camera3D.new()
	g.world.add_child(cam)
	cam.fov = 50.0
	cam.near = 0.01
	cam.make_current()
	var bench := g.facility.global_transform * g.facility.cradle * Transform3D(Basis(), -Research.CRADLE)
	var views := {"bench": [Vector3(0, 1.75, 1.35), Vector3(0, 1.05, 0.3)], "eyepiece": [Vector3(0.36, 1.22, 0.70), Vector3(0.315, 0.99, 0.43)], "eyepiece_side": [Vector3(0.55, 1.08, 0.58), Vector3(0.315, 0.99, 0.43)],
		"trap": [Vector3(-0.34, 1.28, 0.80), Vector3(-0.10, 1.07, 0.42)], "trap_top": [Vector3(-0.18, 1.45, 0.62), Vector3(-0.10, 1.07, 0.35)], "wall": [Vector3(-0.45, 1.30, 0.45), Vector3(-0.17, 1.08, 0.05)]}
	for sprung: bool in [false, true]:
		if sprung:
			g.intro.clock = Intro.SPRING + 1.0
			g.intro.scanner.visible = false
			g.intro._spring(func(_when: float) -> bool: return true)
		for id: String in views:
			if sprung and not id.begins_with("trap"):
				continue
			cam.global_position = bench * (views[id][0] as Vector3)
			cam.look_at(bench * (views[id][1] as Vector3))
			await t.snap("close_%s%s" % [id, "_sprung" if sprung else ""])
	cam.queue_free()
	for map: int in [5, 6]:
		g.to_menu()
		await t.wait(0.1)
		seed(map)
		g.start()
		var when := Intro.FETCH - 0.4
		while when < Intro.CUT:
			while g.intro.clock < when:
				await t.get_tree().process_frame
			await RenderingServer.frame_post_draw
			t.get_viewport().get_texture().get_image().save_png(t.out.path_join("wear%d_%04d.png" % [map, int(g.intro.clock * 100)]))
			when += 0.1
	g.to_menu()
	g.skip_intro = true
