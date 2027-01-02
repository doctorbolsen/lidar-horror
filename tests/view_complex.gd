extends RefCounted
## The biggest building: the plan at each of its desks, both lidar test rooms in use, a fork
## in the tunnels with its signs, a hatch, a sector sign at the far end, and the map after
## the run. With "fps" in the folder's name: how fast it draws next to FACILITY.

static func run(t: Node) -> void:
	if "fps" in t.out:
		await _fps(t)
		return
	var g: Game = t.g
	g.level = Levels.COMPLEX
	seed(12)
	await t.begin()
	g.events.process_mode = Node.PROCESS_MODE_DISABLED
	var f := g.facility
	var p := g.player
	g.unseen = true
	for i in 3:
		g.open_board(f.boards[i])
		await t.wait(0.6)
		await t.snap("x_board_%d" % i)
		g.board.close()
	load("res://tests/view_ranging.gd").fill(t, 24000)
	p.set_physics_process(false)
	for i in 2:
		var r := f.rangings[i]
		var at := func(v: Vector3) -> Vector3: return r.to_global(v) * Vector3(1, 0, 1)
		await t.stand(at.call(Vector3(0.9, 0, 3.0)), at.call(Vector3(0, 0, -4)))
		g.request_dock(true)
		g.request_dock(true, true)
		await t.stand(at.call(Vector3(0.9, 0, 3.0)), at.call(Vector3(0, 0, -4)))
		await t.wait(8.0)
		r.clock = 4.0
		await t.wait(0.3)
		await t.snap("x_lidar_%d" % i)
		g.request_dock(false)
		g.request_dock(false, true)
		await t.wait(0.5)
	# Down below
	var w := f.crawl
	g.hud.visible = false
	var n := 0
	for c: Vector2i in w.bore:
		if w.bore[c].size() >= 3 and not w.mouth(c) and n < 4:
			var d: Vector2i = w.bore[c][n % w.bore[c].size()]
			p.global_position = Crawlways.foot(c) - Vector3(d.x, 0, d.y) * (-2.2 if n % 2 else -0.2)
			p.rotation.y = atan2(d.x, d.y)
			p.cam.position.y = 0.55
			p.cam.rotation.x = 0.0
			f.sight.again()
			await t.wait(0.3)
			await t.snap("x_fork_%d" % n)
			n += 1
	var lid := w.hatches[11 if w.hatches.size() > 11 else 0]
	g._cheat_key(KEY_F2)
	p.cam.position.y = 1.6
	p.global_position = lid.global_position + Vector3(1.2, 0, 1.2)
	p.look_at(lid.global_position)
	p.cam.rotation.x = -0.75
	await t.wait(0.3)
	await t.snap("x_lid")
	g._cheat_key(KEY_F2)
	# A run, to every panel
	p.cam.rotation.x = 0.0
	g.report_hack(0, true)
	var at := f.cell_pos(f.exit_cell)
	for panel in f.panels:
		for c in f.route(at, panel.global_position):
			p.global_position = f.cell_pos(Vector2i(c))
			p.rotation.y = randf() * TAU
			p.lidar.spread = 0.75
			for i in 40:
				p.lidar._fire()
			g.run_time += 1.5
			g.record._wait = 0.0
			await t.get_tree().process_frame
		at = panel.global_position
	g.unseen = false
	g.hud.visible = true
	g.catch_player(p)
	await t.wait(Recap.AFTER_DEATH + Tuning.KILL_TIME + 1.0)
	g.recap.flip()
	await t.wait(Recap.PLAY_TIME + 3.0)
	await t.snap("x_recap")

static func _fps(t: Node) -> void:
	var g: Game = t.g
	for lv: int in [Levels.HARD, Levels.COMPLEX]:
		g.level = lv
		for s in [5, 6]:
			seed(s)
			var from := Time.get_ticks_usec()
			await t.begin()
			print("fps %s %d: began after %d ms" % [Levels.NAMES[lv], s, (Time.get_ticks_usec() - from) / 1000])
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
			var f := g.facility
			var p := g.player
			g.unseen = true
			p.set_physics_process(false)
			var spots := [["start", f.cell_pos(f.exit_cell), Vector3(0, 0, -1), 0]]
			var long := [0, Vector2i.ZERO, Vector2i.UP]
			for c in f.cells: # the longest view down a hallway
				for d in Facility.DIRS:
					var n := 0
					while f.room_of.has(c + d * n) and f.room_of[c + d * n] < 0 and f.is_open(c + d * n, c + d * (n + 1)):
						n += 1
					if n > long[0]:
						long = [n, c, d]
			spots.append(["hall of %d" % long[0], f.cell_pos(long[1]), Vector3(long[2].x, 0, long[2].y), 0])
			var w := f.crawl
			long[0] = 0
			for c: Vector2i in w.bore:
				for d: Vector2i in w.bore[c]:
					var n := 0
					while w.bore.has(c + d * n) and w.bore[c + d * n].has(d):
						n += 1
					if n > long[0]:
						long = [n, c, d]
			spots.append(["bore of %d" % long[0], Crawlways.foot(long[1]), Vector3(long[2].x, 0, long[2].y), 0])
			for mode: String in ["dark", "alarm", "rain"]:
				f.set_red_lights(mode != "dark")
				if mode == "rain":
					f.rain(1)
					g.raining = true
					await t.wait(4.0)
				for spot: Array in spots:
					p.global_position = spot[1]
					p.rotation.y = atan2(-spot[2].x, -spot[2].z)
					p.cam.position.y = 0.55 if Crawlways.inside(p.global_position) else 1.6
					f.sight.again()
					await t.wait(1.7)
					print("fps %s %d %s %s: %d" % [Levels.NAMES[lv], s, mode, spot[0], Engine.get_frames_per_second()])
