## The entity's chamber: by white light, by alarm light, in the dark as it is, and by
## lidar; from the ring round the vault, from inside it, and from the deck.
## With "time" as a third word it takes no pictures, and prints what a frame costs.
static func run(t: Node) -> void:
	var args := OS.get_cmdline_user_args()
	seed(int(args[3]) if args.size() > 3 else 5)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	g.god = true
	g.monster.global_position = f.cell_pos(f.exit_cell) # out of the picture
	var out := Vector3(f.deck_way.x, 0, f.deck_way.y)
	var at := Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), f.cell_pos(f.lair))
	var b := signf((at.affine_inverse() * f.cell_pos(f.breach)).x)
	var views := { # from, towards, tilt: X is to the side the ceiling fell on, Z towards the deck
		"front": [Vector3(0, 0, 5.2), Vector3.ZERO, 0.0],
		"front_side": [Vector3(4.4, 0, 5.0), Vector3(0, 0, 1.6), 0.0],
		"front_other": [Vector3(-4.6, 0, 4.0), Vector3(1, 0, 4.0), 0.0],
		"frame": [Vector3(0, 0, 1.7), Vector3(0, 0, -2), -0.05],
		"door": [Vector3(0, 0, 0.6), Vector3(0, 0, 5), -0.05],
		"door_near": [Vector3(1.4, 0, 3.7), Vector3(-2.2, 0, 5.2), 0.0],
		"hole": [Vector3(4.6, 0, 0.6), Vector3(2, 0, -0.9), 0.0],
		"side": [Vector3(4.6, 0, 4.4), Vector3(3.2, 0, -2), 0.0],
		"back": [Vector3(-4.6, 0, -4.4), Vector3(1.5, 0, -3), 0.0],
		"other": [Vector3(-4.6, 0, 4.4), Vector3(-3, 0, -3), 0.0],
		"breach": [Vector3(4.2, 0, 0.4), Vector3(4, 0, -4), 0.3],
		"deck": [Vector3(0, 0, 8.6), Vector3.ZERO, 0.0],
		"deck_side": [Vector3(4.6, 0, 8.6), Vector3(-1, 0, 2.5), 0.0],
	}
	if args.size() > 2 and args[2] == "time":
		await _time(t, at, b, ["front", "side", "back", "deck"].map(func(id: String) -> Array: return [id] + views[id]))
		return
	for id: String in views:
		if args.size() > 4 and not id in args[4].split(","):
			continue
		var v: Array = views[id]
		var flip := Vector3(b, 1, 1)
		await t.stand(at * (v[0] * flip), at * (v[1] * flip))
		g.player.cam.rotation.x = v[2]
		g._cheat_key(KEY_F2)
		await t.wait(0.2)
		await t.snap("c_%s_1white" % id)
		g._cheat_key(KEY_F2)
		g.player.lidar.spread = 0.75
		t.scan(9000)
		await t.snap("c_%s_3dots" % id)
		g.player.lidar.mm.visible_instance_count = 0
		g.player.lidar.count = 0
		g.player.lidar.next = 0
		await t.snap("c_%s_4dark" % id)
		f.alarm = true
		f.set_red_lights(true)
		await t.wait(0.4)
		await t.snap("c_%s_2red" % id)
		f.alarm = false
		f.set_red_lights(false)

	if args.size() <= 4 or "it" in args[4].split(","): # the entity on its way out
		for z: float in [0.0, 1.9, 2.9]:
			g.monster.global_position = at * Vector3(0, 0, z)
			g.monster.rotation.y = atan2(-out.x, -out.z)
			g.monster.body.squeeze = 1.0
			for i in 30:
				g.monster.body.walk(0.03, 0.016, false, false)
			await t.stand(at * Vector3(0, 0, 5.4), at * Vector3(0, 0, z))
			g._cheat_key(KEY_F2)
			await t.snap("c_it%d_1white" % int(z))
			g._cheat_key(KEY_F2)

static func _time(t: Node, at: Transform3D, b: float, spots: Array) -> void:
	var g: Game = t.g
	var view: RID = t.get_viewport().get_viewport_rid()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(view, true)
	for v: Array in spots:
		var flip := Vector3(b, 1, 1)
		await t.stand(at * (v[1] * flip), at * (v[2] * flip))
		for mode: String in ["dark", "alarm"]:
			g.facility.alarm = mode == "alarm"
			g.facility.set_red_lights(mode == "alarm")
			await t.wait(0.8)
			var card := []
			var whole := []
			for i in 240:
				var from := Time.get_ticks_usec()
				await t.get_tree().process_frame
				whole.append((Time.get_ticks_usec() - from) / 1000.0)
				card.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			card.sort()
			whole.sort()
			print("%-6s %-6s card %.2f ms   whole %.2f ms   draws %d" % [v[0], mode, card[120], whole[120], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	g.facility.alarm = false
	g.facility.set_red_lights(false)
