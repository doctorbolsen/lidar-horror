## The office screen early, later, and late with things broken; the desk; and the halls.
static func run(t: Node) -> void:
	var g: Game = t.g
	g.level = Levels.HARD
	seed(12)
	await t.begin()
	var f := g.facility
	for s: Array in [["early", 8.0], ["call", 40.4], ["late", 700.0]]:
		g.run_time = s[1]
		g.open_board(f.boards[0])
		await t.wait(0.4)
		await t.snap("b_" + s[0])
		g.board.close()
	g.break_system("ventilation")
	g.break_system("doors")
	g.entity_broke_panel(0)
	g._panel_down(1, false)
	await t.wait(0.2)
	g.open_board(f.boards[-1])
	await t.wait(3.0)
	await t.snap("b_broken")
	g.board.close()
	for i in 3: # the entity goes by
		var way := f.path_cells(f.cell_pos(f.exit_cell), f.cell_pos(f.lair))
		g.board.felt.append([g.run_time - Tuning.FEED_LAG - 0.3 - Tuning.FEED_EVERY * (2 - i), f.cell_pos(Vector2i(way[way.size() / 2 + i * 2]))])
	g.open_board(f.boards[0])
	await t.wait(0.3)
	await t.snap("b_feed")
	g.board.close()
	var b := f.boards[0]
	var out := b.global_basis.z
	for lit: bool in [false, true]:
		if lit:
			g.god = true
			g._cheat_key(KEY_F2)
		await t.stand((b.global_position + out * 1.5) * Vector3(1, 0, 1), b.global_position)
		g.message_left = 0.0
		await t.wait(0.3)
		await t.snap("b_desk" + ("_lit" if lit else ""))
	var n := 0
	for c in f.cells: # bare patches in the halls
		for piece in f.get_children():
			if n < 2 and piece is StaticBody3D and f.room_of[c] < 0 and Vector2(piece.position.x - f.cell_pos(c).x, piece.position.z - f.cell_pos(c).z).length() < 2.0 and piece.get_child_count() > 0 and piece.get_child(0) is MeshInstance3D and piece.get_child(0).mesh == scar():
				await t.stand(f.cell_pos(c), piece.position)
				await t.snap("b_wall%d" % n)
				n += 1

static func scar() -> Mesh:
	var one := Furniture.make("scar", 0)
	var m := (one.get_child(0) as MeshInstance3D).mesh
	one.free()
	return m
