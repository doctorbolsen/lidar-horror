## The maintenance tunnels: a straight run, a junction, a recess, a ladder, each level of the
## water, the lamps at their brightest and dimmest, and the lids from above.
## A third word picks some of them: run, water, lid, cost.
static func run(t: Node) -> void:
	var args := OS.get_cmdline_user_args()
	var only: String = args[2] if args.size() > 2 else ""
	seed(5)
	t.g._begin(5, PackedInt32Array([1]), false, Levels.HARD)
	var g: Game = t.g
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.warning.visible = false
	g.tips.close()
	g.message_left = 0.0
	g.hud.visible = false
	g.monster.set_physics_process(false)
	g.events.process_mode = Node.PROCESS_MODE_DISABLED
	var p := g.player
	p.set_process_unhandled_input(false)
	p.set_physics_process(false)
	var w := g.facility.crawl
	w.set_process(false)
	var spots := {}
	var straight := func(c: Vector2i) -> bool: return w.bore[c].size() == 2 and w.bore[c][0] == -w.bore[c][1]
	for c: Vector2i in w.bore:
		for d: Vector2i in w.bore[c]:
			var n := 0
			while w.bore.has(c + d * n) and w.bore[c + d * n].has(d):
				n += 1
			if straight.call(c) and not w.mouth(c) and n > spots.get("run", [0, 0, 0])[2]:
				spots["run"] = [c, d, n]
			if w.bore[c + d].size() >= 3 and not w.mouth(c + d):
				spots["junction%d" % w.bore[c + d].size()] = [c, d, 0]
				if not w.bore[c + d].has(d):
					spots["tee_stem"] = [c, d, 0]
			if w.bore[c + d].size() == 2 and not straight.call(c + d) and not w.mouth(c + d):
				spots["corner"] = [c, d, 0]
			if w.niches.has(c):
				spots["niche"] = [c, d, 0]
			if w.mouth(c + d):
				spots["hatch%d" % w.bore[c + d].size()] = [c, d, 0]
	var place := func(c: Vector2i, d: Vector2i, back: float, high := 0.55, pitch := 0.0, yaw := 0.0) -> void:
		p.global_position = Crawlways.foot(c) - Vector3(d.x, 0, d.y) * back
		p.rotation.y = atan2(-d.x, -d.y) + yaw
		p.cam.position.y = high
		p.cam.rotation.x = pitch
		g.facility.sight.again()
		await t.wait(0.25)
	# The moment at which the lamp here is as bright, or as dim, as it gets
	var when := func(c: Vector2i, want: float) -> void:
		var best := 0.0
		var off := INF
		for i in 200:
			w.clock = i / 200.0 * Tuning.CRAWL_BREATH
			if absf(w.glow(c) - want) < off:
				off = absf(w.glow(c) - want)
				best = w.clock
		w.clock = best
	if only in ["", "run"]:
		for id: String in spots:
			var s: Array = spots[id]
			when.call(s[0] + s[1], 0.8)
			await place.call(s[0], s[1], 1.2 if id == "niche" else 0.4, 0.55, 0.0, 0.0)
			await t.snap("c_" + id)
			if id == "run":
				for b: Array in [["bright", 1.0], ["dim", 0.0]]:
					when.call(s[0], b[1])
					await place.call(s[0], s[1], 0.9)
					await t.snap("c_run_" + b[0])
			elif id == "niche":
				var side := Vector2i(w.niches[s[0]])
				when.call(s[0], 0.8)
				await place.call(s[0], side, 0.2)
				await t.snap("c_niche_in")
				await place.call(s[0], -side, 0.95)
				await t.snap("c_niche_out")
			elif id.begins_with("hatch"):
				await place.call(s[0] + s[1], s[1], 0.25, 0.55, 1.25)
				await t.snap("c_%s_up" % id)
				await place.call(s[0] + s[1], s[1], 0.9, 0.55, 0.35)
				await t.snap("c_%s_near" % id)
			elif id.begins_with("junction"):
				await place.call(s[0] + s[1], s[1], 0.0)
				await t.snap("c_%s_in" % id)
				await place.call(s[0] + s[1], s[1], 0.0, 0.55, 0.0, 0.8)
				await t.snap("c_%s_turn" % id)
	if only in ["", "water"]:
		for l: float in [0.06, 0.3, 0.47, 0.7, 0.9, 1.0]:
			w.level = l
			for id: String in ["run", "hatch2" if spots.has("hatch2") else spots.keys()[-1]]:
				when.call(spots[id][0], 0.8)
				await place.call(spots[id][0], spots[id][1], 0.4, maxf(0.55, minf(0.95, l * Crawlways.HEIGHT + 0.07)))
				await t.snap("w_%s_%03d" % [id, int(l * 100)])
		w.level = 0.0
	if only in ["", "lid"]:
		for i in mini(2, w.hatches.size()):
			var h := w.hatches[i]
			var c := g.facility.cell_of(h.position)
			var way := g.facility.ways(c)[0] - c
			when.call(c, 1.0)
			for id: String in ["dark", "far", "flooded", "open", "red", "dots"]:
				w.level = 1.0 if id == "flooded" else 0.0
				h.lid.rotation.z = CrawlHatch.OPEN if id == "open" else 0.0
				g.facility.set_red_lights(id == "red")
				if id == "dots":
					h.ways.clock += Tuning.CRAWL_BREATH / 2
					p.lidar.spread = 0.5
				await place.call(c, way, 5.0 if id == "far" else 1.5)
				p.global_position.y = 0.0
				p.cam.position.y = 1.6
				p.cam.rotation.x = -0.25 if id == "far" else -0.72
				g.facility.sight.again()
				if id == "dots":
					t.scan(5000)
					p.lidar.beam.visible = false
				await t.wait(0.25)
				await t.snap("l%d_%s" % [i, id])
			g.facility.set_red_lights(false)
			p.lidar.mm.visible_instance_count = 0
			h.lid.rotation.z = 0.0
	if only in ["cost"]:
		var view := g.get_viewport()
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
		w.set_process(true)
		for which in [0, 1, 2]:
			Settings.gfx = Graphics.PRESETS[which].duplicate()
			Settings.changed.emit()
			for l: float in [0.0, 0.5, 1.0]:
				w.level = l
				for id: String in spots:
					await place.call(spots[id][0], spots[id][1], 0.4)
					var gpu := []
					var all := []
					for i in 120:
						var was := Time.get_ticks_usec()
						await t.get_tree().process_frame
						if i >= 30:
							all.append((Time.get_ticks_usec() - was) / 1000.0)
							gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid()))
					gpu.sort()
					all.sort()
					var of := func(type: int, what: int) -> int: return RenderingServer.viewport_get_render_info(view.get_viewport_rid(), type, what)
					print("%-6s water %.1f %-10s gpu %5.2f  frame %5.2f  calls %4d + %4d  tris %6d + %6d" % [Graphics.NAMES[which], l, id, gpu[45], all[45], of.call(0, 2), of.call(1, 2), of.call(0, 1), of.call(1, 1)])
