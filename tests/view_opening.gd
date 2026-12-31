## Pictures of the whole opening scene, on two maps with the room on either side.
static func run(t) -> void:
	var g: Game = t.g
	var sides := {}
	for map in 30:
		g.skip_intro = false
		g.to_menu()
		await t.wait(0.1)
		seed(map + 3)
		g.start()
		if sides.has(g.facility.devices):
			continue
		sides[g.facility.devices] = true
		for i in int(Intro.END / 0.45):
			while g.intro and g.intro.clock < i * 0.45 + 0.4:
				await t.get_tree().process_frame
			await RenderingServer.frame_post_draw
			t.get_viewport().get_texture().get_image().save_png(t.out.path_join("open%d_%02d.png" % [sides.size(), i]))
		while g.intro:
			await t.get_tree().process_frame
		if sides.size() == 2:
			break
	g.to_menu()
	await t.wait(0.1)
	g._begin(9, PackedInt32Array([1, 2, 3, 4]), true) # and with company
	for when: float in [1.6, 4.2, 5.6, 8.0, 9.9, 11.2, 16.6, 17.3, 18.2, 19.6, 22.0]:
		while g.intro.clock < when:
			await t.get_tree().process_frame
		await RenderingServer.frame_post_draw
		t.get_viewport().get_texture().get_image().save_png(t.out.path_join("together_%04d.png" % int(when * 100)))
	g.to_menu()
	g.skip_intro = true
