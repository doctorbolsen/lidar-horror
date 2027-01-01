extends RefCounted
## The entity in the maintenance tunnels: coming, in a corner, at the hatch, and what it
## does to somebody in there. A third word: cost, what it takes
## to draw it in there instead.
static func run(t: Node) -> void:
	seed(4)
	await t.begin()
	var g: Game = t.g
	var m := g.monster
	var w := g.facility.crawl
	var p := g.player
	g.god = true
	g.unseen = true
	m.threat_set = 0.8
	m.stalk_rest = 1e9
	p.set_physics_process(false)
	g.hud.visible = false
	w.set_process(false) # every lamp as it is at some one moment
	# A straight stretch of four cells, and a corner after it
	var best: Array = []
	for c: Vector2i in w.bore:
		for d: Vector2i in w.bore[c]:
			var n := 0
			while w.bore.has(c + d * (n + 1)) and w.bore[c + d * n].has(d) and n < 9:
				n += 1
			if n >= 4 and w.bore[c + d * n].size() == 2 and not w.bore[c + d * n].has(d) and n > best.size():
				best = [c, d, n]
	if best.is_empty():
		print("no such stretch")
		return
	var c: Vector2i = best[0]
	var d: Vector2i = best[1]
	var n: int = best[2]
	var corner := c + d * n
	var side: Vector2i = w.bore[corner].filter(func(x: Vector2i) -> bool: return x != -d)[0]
	var way := Vector3(d.x, 0, d.y)
	var across := Vector3(side.x, 0, side.y)
	var most := 0.0
	for i in 200: # the lamp nearest to you at its brightest
		w.clock = i / 200.0 * Tuning.CRAWL_BREATH
		if w.glow(c + d) > most:
			most = w.glow(c + d)
			best = [w.clock]
	w.clock = best[0]
	m.set_physics_process(true)
	var place := func(at: Vector3, to: Vector3) -> void:
		m.global_position = at
		m.state = Monster.S.INVESTIGATE
		m.target = to
		m.rotation.y = atan2(at.x - to.x, at.z - to.z)
		m.burrow.stage = Burrow.ABOVE
		m.burrow._nose.clear()
	var look := func(at: Vector3, to: Vector3) -> void:
		p.global_position = at - Vector3.UP * 0.55
		p.cam.position = Vector3(0, 0.55, 0)
		p.rotation.y = 0.0
		p.cam.global_basis = Basis.looking_at(to - at)
	# Coming, down the length of it
	var eye := Crawlways.foot(c) + Vector3.UP * 0.55 - way * 1.0
	look.call(eye, eye + way)
	if OS.get_cmdline_user_args().size() > 2:
		await cost(t, c, way, place)
		return
	place.call(Crawlways.foot(corner) + across * 3.0, Crawlways.foot(c) - way * 1.5)
	await until(t, func() -> bool: return m.global_position.distance_to(Crawlways.foot(corner)) < 0.2)
	for i in 30:
		if m.global_position.distance_to(eye) < 0.9:
			break
		await shot(t, "come%02d" % i)
		for k in 4:
			await t.get_tree().physics_frame
	# From the side of the corner, above it
	look.call(Crawlways.foot(corner) + Vector3.UP * 0.9 - way * 2.4, Crawlways.foot(corner) + Vector3.UP * 0.3)
	place.call(Crawlways.foot(corner) + across * 3.5, Crawlways.foot(c))
	await until(t, func() -> bool: return m.global_position.distance_to(Crawlways.foot(corner)) < 1.2)
	for i in 8:
		await shot(t, "corner%d" % i)
		for k in 3:
			await t.get_tree().physics_frame
	# Seen from behind going away round it
	look.call(Crawlways.foot(corner) + Vector3.UP * 0.85 - way * 3.2, Crawlways.foot(corner) + Vector3.UP * 0.3)
	place.call(Crawlways.foot(corner) - way * 2.2, Crawlways.foot(corner) + across * 4.0)
	for i in 8:
		await shot(t, "away%d" % i)
		for k in 3:
			await t.get_tree().physics_frame
	# The hatch: in, and out
	g._cheat_key(KEY_F2)
	var h := w.hatches[0].global_position
	var open: Vector2i = g.facility.ways(g.facility.cell_of(h))[0]
	var along := (g.facility.cell_pos(open) - h).normalized()
	p.global_position = h + along * 3.0 + along.cross(Vector3.UP) * 0.9
	p.cam.position = Vector3(0, 1.5, 0)
	p.cam.look_at(h + Vector3.UP * 0.4)
	m.global_position = h - along * 1.8
	m.burrow.stage = Burrow.ABOVE
	m.state = Monster.S.INVESTIGATE
	m.target = Crawlways.foot(g.facility.cell_of(h)) + Vector3(0, 0, 0)
	m.rotation.y = atan2(-along.x, -along.z)
	await until(t, func() -> bool: return m.burrow.on())
	for i in 16:
		await shot(t, "in%02d" % i)
		for k in 13:
			await t.get_tree().physics_frame
	m.global_position = w.ladders[0].global_position
	m.target = h + along * 8.0
	m.burrow.begin(Burrow.POUNDING)
	m.burrow.at = 0
	m.burrow.t = 1.9
	await until(t, func() -> bool: return m.burrow.stage == Burrow.UP)
	for i in 14:
		await shot(t, "out%02d" % i)
		for k in 9:
			await t.get_tree().physics_frame
	g._cheat_key(KEY_F2)
	# The kill, both ways
	for slow: bool in [false, true]:
		for from: float in [1.0, -1.0]: # facing it, and with your back to it
			var spot := Crawlways.foot(c + d * 2)
			p.velocity = Vector3.ZERO
			p.global_position = spot
			p.cam.transform = Transform3D(Basis(), Vector3(0, 0.55, 0))
			p.rotation.y = atan2(-way.x, -way.z) + (0.0 if from > 0.0 else PI)
			place.call(spot + way * 1.1, spot)
			m.rotation.y = atan2(way.x, way.z)
			await t.get_tree().physics_frame
			await t.get_tree().physics_frame
			m.global_position = spot + way * 1.1
			g.hunted = 0.0 if slow else 9.0
			g.catch_player(p)
			var hit := KillScene.strike(slow)
			var times := [0.03, 0.1, 0.18, 0.26, 0.34, 0.45, 0.6, 0.78, hit - 0.02, hit + 0.05, hit + 0.1]
			if slow:
				times.append_array([1.1, 1.4, 1.7])
				times.sort()
			for i in times.size():
				while g.kill_clock < times[i] - 0.001:
					await t.get_tree().process_frame
				await shot(t, "kill_%s%s_%02d" % ["slow" if slow else "quick", "" if from > 0.0 else "_back", i])
				var e := p.cam.global_position
				if not in_bore(w, e):
					print("camera outside the bore at ", g.kill_clock, " ", e)
			while g.kill_clock >= 0.0:
				await t.get_tree().process_frame

static func in_bore(w: Crawlways, e: Vector3) -> bool:
	var c := Vector2i(floori(e.x / Facility.CELL), floori(e.z / Facility.CELL))
	var off := e - Crawlways.foot(c)
	return off.y > 0.03 and off.y < Crawlways.HEIGHT and w.bore.has(c) and minf(absf(off.x), absf(off.z)) < Crawlways.WIDTH / 2

static func until(t: Node, what: Callable) -> void:
	for i in 900:
		if what.call():
			return
		await t.get_tree().physics_frame
	print("gave up waiting")

static func shot(t: Node, id: String) -> void:
	await RenderingServer.frame_post_draw
	t.get_viewport().get_texture().get_image().save_png(t.out.path_join(id + ".png"))

static func cost(t: Node, c: Vector2i, way: Vector3, place: Callable) -> void:
	var m: Monster = t.g.monster
	var view: RID = t.get_viewport().get_viewport_rid()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(view, true)
	m.set_physics_process(false)
	for which in 3:
		Settings.gfx = Graphics.PRESETS[which].duplicate()
		Settings.changed.emit()
		for what: String in ["empty", "there", "unshadowed"]:
			m.visible = what != "empty"
			place.call(Crawlways.foot(c) + way * 3.0, Crawlways.foot(c))
			m.burrow.settle()
			for n: GeometryInstance3D in m.find_children("*", "GeometryInstance3D", true, false):
				n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if what == "there" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var gpu := []
			for i in 150:
				m._animate(1.0 / 60)
				m.body.phase += 0.03 # so that nothing can be kept from the last frame
				await t.get_tree().process_frame
				if i >= 40:
					gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view))
			gpu.sort()
			print("%-6s %-10s gpu %5.2f ms" % [Graphics.NAMES[which], what, gpu[gpu.size() / 2]])
