extends RefCounted
## The lidar test room: dark, docked, by white light and by lidar, and what is on the
## screen as time goes by. Add "fps" to the folder's name to measure it instead.

## Walk about the building in jumps, scanning, until the lidar has `n` dots.
static func fill(t: Node, n: int) -> void:
	var g: Game = t.g
	var f := g.facility
	var p := g.player
	p.set_physics_process(false)
	p.lidar.spread = 0.75
	var route := f.cells.duplicate()
	route.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return f.path_distance(f.cell_pos(f.exit_cell), f.cell_pos(a)) < f.path_distance(f.cell_pos(f.exit_cell), f.cell_pos(b)))
	var each := maxi(1, ceili(float(n) / (route.size() * 4)))
	for turn in 4:
		for c: Vector2i in route:
			p.global_position = f.cell_pos(c)
			p.rotation.y = turn * PI / 2 + 0.4
			for i in each:
				if p.lidar.count < n:
					p.lidar._fire()
	p.set_physics_process(true)

static func run(t: Node) -> void:
	seed(5)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	var r := f.ranging
	g.god = true
	g.unseen = true
	g.player.set_physics_process(false)
	var at := func(v: Vector3) -> Vector3: return r.to_global(v) * Vector3(1, 0, 1)
	var look := func(from: Vector3, to: Vector3, tilt: float) -> void:
		await t.stand(at.call(from), at.call(to))
		g.player.cam.rotation.x = tilt
	var views := {"behind": [Vector3(0.9, 0, 3.2), Vector3(0, 0, -4), 0.05], "close": [Vector3(-0.1, 0, 1.9), Vector3(0, 0, -4), -0.1], "side": [Vector3(3.3, 0, 1.2), Vector3(-1.5, 0, -2.0), 0.08], "back": [Vector3(-2.6, 0, -3.0), Vector3(1.2, 0, 2.2), 0.08], "cradle": [Vector3(0.65, 0, 1.75), Vector3(0.0, 0, 0.7), -0.5]}
	if "fps" in t.out:
		await _fps(t, look)
		return
	g._cheat_key(KEY_F2)
	for id: String in views:
		await look.callv(views[id])
		await t.snap("white_" + id)
	g._cheat_key(KEY_F2)
	g.god = false
	fill(t, 20000)
	g.player.set_physics_process(false)
	await look.callv(views.behind)
	t.scan(6000)
	await t.snap("dots_behind")
	await look.callv(views.back)
	await t.snap("dots_back")
	g.player.global_position = at.call(Vector3(0, 0, 2.0))
	var mine: MultiMesh = g.player.lidar.mm
	mine.visible_instance_count = 0
	g.player.lidar.beam.visible = false
	g.player.global_position = at.call(Vector3(0, 0, 2.0))
	g.request_dock(true)
	await look.callv(views.behind)
	for i in 9:
		await t.wait(0.65)
		await t.snap("start_%02d" % i)
	await look.callv(views.close)
	await t.snap("on_close")
	r.clock = 4.0
	for id: String in views:
		await look.callv(views[id])
		await t.wait(0.3)
		await t.snap("on_" + id)
	await look.callv(views.close)
	for s: float in [6.0, 15.0, 20.5, 25.0, 30.0, 36.0]:
		r.clock = s
		await t.wait(0.15)
		await t.snap("clock_%02d" % int(s))
	for d: Vector2i in Facility.DIRS: # its light on the hallway outside
		for x in f.cells:
			if f.kind_at(x) == Facility.Kind.RANGING and f.room_of.has(x + d) and f.is_door(x, x + d):
				for b in f.blast_doors:
					f.set_blast_door(b.index, false)
				await t.wait(1.5)
				await t.stand(f.cell_pos(x + d) + Vector3(d.y, 0, d.x) * 1.7 + Vector3(d.x, 0, d.y) * 0.6, f.cell_pos(x))
				g.player.cam.rotation.x = 0.0
				await t.snap("door_%d_%d" % [x.x, x.y])
	await look.callv(views.behind)
	r.clock = 5.0
	g.god = true
	g._cheat_key(KEY_F2)
	await t.wait(0.2)
	await t.snap("on_white")
	g._cheat_key(KEY_F2)
	g.god = false
	g.request_dock(false)
	r.set_process(false)
	for i in 6:
		r.collapse = i * 0.18
		r._apply()
		await t.snap("stop_%d" % i)
	r.set_process(true)
	await t.wait(3.0)
	await t.snap("stop_end")

## Idle and docked by turns, three times over, so that a computer warming up or
## slowing down cannot pass for a difference.
static func _fps(t: Node, look: Callable) -> void:
	var g: Game = t.g
	var r := g.facility.ranging
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	fill(t, Tuning.LIDAR_MAX_DOTS)
	g.player.set_physics_process(false)
	g.player.lidar.beam.visible = false
	var vp: RID = t.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await look.call(Vector3(0.9, 0, 3.2), Vector3(0, 0, -4), 0.05)
	g.events.timer = 1e9
	await t.wait(6.0)
	print("dots %d at %s" % [g.player.lidar.count, t.get_window().size])
	for red: bool in [false, true]:
		g.facility.set_red_lights(red)
		for turn in 3:
			for on: bool in [false, true]:
				g.request_dock(on)
				await t.wait(7.5)
				var gpu := []
				var frame := []
				while frame.size() < 300:
					await t.get_tree().process_frame
					frame.append(t.get_process_delta_time() * 1000.0)
					gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
				frame.sort()
				gpu.sort()
				print("%s %s  on %s lamp %.1f shown %d  frame %.2f ms (1%% worst %.2f)  gpu %.2f  draws %d" % ["red " if red else "dark", "docked" if on else "idle  ", r.on, r.lamp, r.shown, frame[150], frame[297], gpu[150], Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
				if turn == 0:
					await t.snap("%s_%s" % ["red" if red else "dark", "docked" if on else "idle"])
