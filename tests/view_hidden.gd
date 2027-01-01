## Does leaving out what is behind you and behind walls change the picture: lidar dots,
## furniture, doors, panels? Looks from many places, in the dark and by red light, draws each
## view both ways, and compares every pixel. In a few red views out of 120 some dozens of pixels on edges differ,
## whichever things are shown or not; anything more is a mistake.
static func run(t: Node) -> void:
	var g: Game = t.g
	var bad := 0
	var views := 0
	var with_dots := 0
	var hidden := 0
	var restless := 0
	g.warning.visible = false
	for map in 3:
		g._begin(5 + map, PackedInt32Array([1]), false, Levels.HARD)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var f := g.facility
		var l := g.player.lidar
		for n: Node in [g.monster, g.player]:
			n.set_physics_process(false)
		g.player.set_process_unhandled_input(false)
		g.events.process_mode = Node.PROCESS_MODE_DISABLED
		g.tips.close()
		f.outside.visible = true
		f.door.rotation.y = Facility.HATCH_OPEN
		seed(map)
		l.spread = 0.75
		while l.count < Tuning.LIDAR_MAX_DOTS:
			g.player.global_position = f.cell_pos(f.random_cell()) if randf() > 0.05 else f.cell_pos(f.exit_cell) + Vector3(0, 0, randf_range(0, 12))
			g.player.rotation.y = randf() * TAU
			for i in 200:
				l._fire()
		l.beam.visible = false
		Settings.gfx = Graphics.PRESETS[0].duplicate()
		Settings.gfx.scale = 1.0
		Settings.changed.emit()
		for n: Node in g.find_children("*", "GPUParticles3D", true, false) + [g.hud, g.monster, g.grain]: # whatever never holds still
			n.visible = false
		g.get_tree().paused = true
		Engine.time_scale = 0.0
		for i in 40:
			g.player.global_position = f.cell_pos(f.random_cell()) + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5))
			g.player.rotation.y = randf() * TAU
			if i < 4: # round the hatch, in and out
				g.player.global_position = f.cell_pos(f.exit_cell) + Vector3(0, 0, i * 3.0)
				g.player.rotation.y = PI * (i % 2)
			g.player.cam.rotation.x = randf_range(-0.6, 0.5)
			f.set_red_lights(i % 2 == 0)
			var pictures: Array[PackedByteArray] = []
			for all: bool in [false, true, false]:
				f.sight.again()
				for k in f.sight._things.size():
					f.sight._show(k, f.sight.everything or f.sight._views[k] > 0)
				if all:
					for k in f.sight._things.size(): # but not the lamps: all at once may be more than the renderer has room for
						if not f.sight._things[k] is Light3D:
							f.sight._show(k, true)
				l.mm._seen = {}
				l.mm._process(0.0) # by hand, as the game is paused
				for m in l.mm._lots:
					hidden += 0 if m.visible else 1
					m.visible = m.visible or all
					m.extra_cull_margin = 500.0 if all else 0.0
				for k in 12:
					await t.get_tree().process_frame
				await RenderingServer.frame_post_draw
				pictures.append(g.get_viewport().get_texture().get_image().get_data())
			views += 1
			with_dots += 1 if Array(pictures[0]).count(255) > 300 else 0
			if pictures[0] != pictures[2]:
				restless += 1 # something in it moves by itself
			elif pictures[0] != pictures[1]:
				bad += 1
				var bytes := 0
				var most := 0
				for k in pictures[0].size():
					bytes += 1 if pictures[0][k] != pictures[1][k] else 0
					most = maxi(most, absi(pictures[0][k] - pictures[1][k]))
				print("  differs in cell %s of map %d, %s: %d values, at most by %d of 255" % [f.cell_of(g.player.global_position), 5 + map, "red" if i % 2 == 0 else "dark", bytes, most])
		Engine.time_scale = 1.0
		g.get_tree().paused = false
	print("%d views, %d of them with dots: %d differ, %d cannot be told. Left out as behind walls: %d lots of %d" % [views, with_dots, bad, restless, hidden / 3 / views, Tuning.LIDAR_MAX_DOTS / DotCloud.EACH])
