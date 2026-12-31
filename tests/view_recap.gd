extends RefCounted
## Panels in each state, the board, and the map after a run that was really walked.

static func run(t: Node) -> void:
	seed(11)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	var p := g.player
	g.unseen = true
	p.set_physics_process(false)
	for s: Array in [["panel_locked", 0], ["panel_hacked", 0], ["panel_smashed", 1]]:
		var panel := f.panels[s[1]]
		if s[0] == "panel_hacked":
			g.report_hack(0, true)
		elif s[0] == "panel_smashed":
			g.entity_broke_panel(1)
			await t.wait(1.2)
		for lit in 2:
			g.message_left = 0.0
			var way: Vector3 = panel.global_basis.z
			p.global_position = panel.global_position * Vector3(1, 0, 1) + way * (1.3 if lit else 2.6) + way.cross(Vector3.UP) * 0.5
			p.look_at(panel.global_position * Vector3(1, 0, 1))
			g.god = lit == 1
			if lit:
				g._cheat_key(KEY_F2)
			await t.wait(0.3)
			while s[0] == "panel_locked" and not panel.glow.visible:
				await t.get_tree().process_frame
			await t.snap(s[0] + ("_lit" if lit else "_dark"))
			if lit:
				g._cheat_key(KEY_F2)
			g.god = false
	g.open_board(f.boards[0])
	await t.wait(3.0)
	await t.snap("board")
	g.board.close()
	# A run: from the exit to every panel, scanning along the way
	var at := f.cell_pos(f.exit_cell)
	var it := f.cell_pos(f.lair)
	for panel in f.panels:
		var path := f.route(at, panel.global_position)
		var chase := f.route(it, f.cell_pos(f.random_cell()))
		for i in path.size():
			p.global_position = f.cell_pos(Vector2i(path[i])) + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
			if i + 1 < path.size():
				p.look_at(f.cell_pos(Vector2i(path[i + 1])))
			g.monster.global_position = f.cell_pos(Vector2i(chase[mini(i, chase.size() - 1)]))
			p.cam.rotation.x = randf_range(-0.3, 0.1)
			p.lidar.spread = 0.75
			await t.get_tree().physics_frame
			for k in 160:
				p.lidar._fire()
			g.run_time += 1.4
			g.record._wait = 0.0
			await t.get_tree().process_frame
		at = p.global_position
		it = g.monster.global_position
	g.monster.global_position = p.global_position - p.global_basis.z * 1.2
	print("dots kept ", g.record.points.size(), " of ", g.record.beams)
	g.catch_player(p)
	await t.wait(3.4)
	await t.wait(1.0)
	await t.snap("dead_text")
	g.recap.flip()
	await t.wait(8.0)
	await t.snap("map_early")
	print("fps ", Engine.get_frames_per_second())
	g.recap.age += 16.0
	await t.wait(0.2)
	await t.snap("map_full")
