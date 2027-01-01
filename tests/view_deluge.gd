extends RefCounted
## The sprinklers: by red light, by white light and by lidar, early and late; the heads;
## and what all of it costs, with "fps" instead of pictures at the end.
static func run(t: Node) -> void:
	await t.wait(0.5)
	t.g.level = Levels.HARD
	seed(5)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	g.god = true
	g.unseen = true
	var of := func(kind: int) -> Facility.Room: return f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == kind)[0]
	var views := [["entry", f.exit_cell, f.exit_cell + Vector2i.UP * 2]]
	for c in f.cells:
		if f.room_of[c] >= 0 or f.tunnels.has(c) or c.y > Facility.GH - 9:
			continue
		for d: Vector2i in Facility.DIRS:
			if views.size() < 3 and range(1, 4).all(func(i: int) -> bool: return f.room_of.get(c + d * i, 0) < 0 and f.is_open(c + d * (i - 1), c + d * i)):
				views.append(["hall%d" % views.size(), c, c + d])
	for k: int in [Facility.Kind.LAB, Facility.Kind.STORAGE, Facility.Kind.COOLANT, Facility.Kind.SECURITY, Facility.Kind.ANECHOIC]:
		var r: Rect2i = of.call(k).rect
		views.append([Facility.SIGNS[k].to_lower(), r.position, r.end - Vector2i.ONE])
	var walk: Array[Vector2i] = f.generator_room().walk
	views.append(["generator", walk[0], walk[2]])
	var shaft: Array[Vector2i] = of.call(Facility.Kind.SHAFT).walk
	views.append(["shaft", shaft[0], shaft[-1]])
	var light := func(red: bool) -> void:
		f.alarm = red
		f.set_red_lights(red)
	var base := await _cost(t, views, light)
	# The head, dry
	g._cheat_key(KEY_F2)
	await t.stand(f.cell_pos(views[1][1]), f.cell_pos(views[1][2]))
	var head := f.cell_pos(views[1][1]) + Deluge._turn(views[1][1]) * Deluge.HEAD + Vector3.UP * 2.95
	g.player.set_physics_process(false)
	g.player.cam.global_position = head + Vector3(-0.35, -0.3, 0.25)
	g.player.cam.look_at(head)
	await t.snap("head")
	g.player.cam.transform = Transform3D(Basis(), Vector3.UP * 1.6)
	g.player.set_physics_process(true)
	g._cheat_key(KEY_F2)
	var t0 := Time.get_ticks_usec()
	g.break_system("sprinklers")
	print("switching them on took %.1f ms" % ((Time.get_ticks_usec() - t0) / 1000.0))
	var longest := 0
	var frames := 0
	while not f.deluge.laid:
		t0 = Time.get_ticks_usec()
		await t.get_tree().process_frame
		longest = maxi(longest, Time.get_ticks_usec() - t0)
		frames += 1
	print("laying out the puddles: %d frames, the longest %.1f ms" % [frames, longest / 1000.0])
	for when: Array in [["early", 6.0], ["late", 420.0]]:
		g.rain_age = when[1]
		f.deluge.grow(g.rain_age)
		await t.wait(4.0)
		for v: Array in views:
			if when[0] == "early" and not v[0] in ["hall1", "generator"]:
				continue
			await t.stand(f.cell_pos(v[1]), f.cell_pos(v[2]))
			g.player.cam.rotation.x = -0.18
			light.call(true)
			await t.wait(0.3)
			await t.snap("%s_%s_red" % [v[0], when[0]])
			light.call(false)
			g._cheat_key(KEY_F2)
			await t.snap("%s_%s_white" % [v[0], when[0]])
			g._cheat_key(KEY_F2)
			if v[0] in ["hall1", "laboratory", "generator"]:
				g.player.lidar.load_dots(PackedVector3Array())
				for i in 30: # as it is when you hold the button, to catch drops in the air
					t.scan(200)
					await t.get_tree().process_frame
				g.player.lidar.beam.visible = false
				await t.snap("%s_%s_dots" % [v[0], when[0]])
				g.player.lidar.load_dots(PackedVector3Array())
	var now := await _cost(t, views, light)
	for id: String in base:
		print("%-22s %5.2f ms dry, %5.2f ms in the rain" % [id, base[id], now[id]])

## Milliseconds the graphics card takes for each of them, and the processor.
static func _cost(t: Node, views: Array, light: Callable) -> Dictionary:
	var g: Game = t.g
	var out := {}
	var all := t.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(all, true)
	var mirror := g.facility.mirror.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(mirror, true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for red: bool in [false, true]:
		light.call(red)
		for v: Array in views:
			await t.stand(g.facility.cell_pos(v[1]), g.facility.cell_pos(v[2]))
			await t.wait(0.4)
			var sum := 0.0
			var cpu := 0.0
			for i in 60:
				await t.get_tree().process_frame
				sum += RenderingServer.viewport_get_measured_render_time_gpu(all)
				cpu += RenderingServer.viewport_get_measured_render_time_cpu(all) + Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
				if g.facility.mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS:
					sum += RenderingServer.viewport_get_measured_render_time_gpu(mirror)
			out["%s %s gpu" % [v[0], "red" if red else "dark"]] = sum / 60
			if v[0] == "hall1":
				out["%s %s cpu" % [v[0], "red" if red else "dark"]] = cpu / 60
	light.call(false)
	return out
