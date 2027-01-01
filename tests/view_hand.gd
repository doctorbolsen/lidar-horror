extends RefCounted
## The opening, where the hand goes to the bench and where the lidar fires.
static func run(t: Node) -> void:
	var g: Game = t.g
	g.to_menu()
	await t.wait(0.2)
	g.skip_intro = false
	seed(4)
	g.start()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await t.get_tree().process_frame
	g.intro.set_process(false)
	for c: float in [8.9, 9.1, 9.2, 9.3, 9.4, 9.5, 9.6, 9.75, 9.9, 10.6, 11.9, 12.1, 12.2, 12.3, 12.4, 12.5, 12.7, 12.9, 13.1, 13.4, 16.3, 29.2]:
		while g.intro.clock < c:
			g.intro._process(1.0 / 60)
		await t.get_tree().physics_frame
		await RenderingServer.frame_post_draw
		t.get_viewport().get_texture().get_image().save_png(t.out.path_join("hand_%04d.png" % int(c * 100)))
