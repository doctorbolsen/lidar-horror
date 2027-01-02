extends RefCounted
## A contracted run from the title to the map at the end, with everything in its place.

static func run(t: Node) -> void:
	var g: Game = t.g
	Settings.called = "Mara"
	Settings.hue = "pink"
	await t.wait(2.5)
	await t.snap("w_title")
	g.title.choice = 0
	g.title.choose()
	await t.snap("w_mode")
	g.choose_mode(Game.Mode.CONTRACTED)
	g.choose_level(Levels.HARD)
	g.choose_wants({valuables = true, contract = true, challenge = true})
	seed(4)
	g.start()
	await t.wait(0.3)
	await t.snap("w_brief")
	g.launch({valuables = {any = 3}, contract = {id = "scan", room = Facility.Kind.LOBBY, share = 70, many = true}, challenge = {id = "boards"}})
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.monster.set_physics_process(false)
	g.message_left = 0.0
	g.player.set_process_unhandled_input(false)
	await t.wait(1.0)
	await t.snap("w_list")
	var ids: Array = g.loot.lying.keys()
	for id: String in ids:
		var v: Node3D = g.loot.lying[id]
		var at := g.facility.cell_pos(g.facility.cell_of(v.global_position)) if not Crawlways.inside(v.global_position) else v.global_position
		g.player.global_position = at
		g.player.cam.look_at(v.global_position)
		g.player.lidar.spread = 0.5
		t.scan(900)
		for i in 120: # and closely
			g.player.lidar.spread = 0.12
			t.scan(1)
		await t.wait(0.2)
		await t.snap("w_scan_" + id)
		g.loot.request(id)
	await t.wait(0.5)
	await t.snap("w_carry")
	var from := Time.get_ticks_msec()
	while g.job._rays >= 0 and Time.get_ticks_msec() < from + 20000: # it has to know the rooms first
		await t.get_tree().physics_frame
	print("rooms known after another %d ms" % (Time.get_ticks_msec() - from))
	for c in g.facility.cells:
		if g.facility.kind_at(c) == Facility.Kind.LOBBY or c.y > 24:
			g.player.global_position = g.facility.cell_pos(c)
			g.player.rotation.y = randf() * TAU
			g.player.cam.rotation.x = 0.0
			t.scan(250)
			g.record.step(1, g.player.global_position, g.run_time)
			await t.get_tree().physics_frame
	await t.wait(1.0)
	g.run_time = 611.0
	g.panels_left = 0
	g._alarm() # the hatch, and the forest behind it
	await t.wait(0.5)
	g.player.global_position = g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, 6)
	g.player.look_at(g.player.global_position + Vector3(0, 0, 5))
	g._player_out.rpc()
	await t.wait(5.5)
	await t.snap("w_end")
	g.recap.flip()
	await t.wait(19.0)
	await t.snap("w_recap")
