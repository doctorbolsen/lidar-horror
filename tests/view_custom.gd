## The page of the custom difficulty, and the smallest and the biggest building from above.
const Stat := preload("res://tests/mapstat.gd")

static func run(t: Node) -> void:
	var g: Game = t.g
	await t.wait(3.0)
	g.choose_custom(CustomRules.DEFAULTS)
	g.custom_ui.open()
	await t.snap("page")
	g.custom_ui.set_value("size", 0)
	g.custom_ui.set_value("offices", 0)
	g.custom_ui.choice = 12
	await t.snap("page_tiny")
	g.custom_ui.load_level(3)
	g.custom_ui.set_value("size", 5)
	g.custom_ui.set_value("temper", 5)
	g.custom_ui.choice = 8
	await t.snap("page_vast")
	g.custom_ui.close()
	g.state = Game.State.LOBBY
	g.reach.way = Reach.Way.HOME
	g.custom_ui.open()
	await t.snap("page_lobby")
	g.reach.way = Reach.Way.NONE
	g.custom_ui.close()
	g.state = Game.State.MENU
	for what: String in ["least", "most"]:
		g.choose_custom(Stat._choices(what, 1))
		g.level = Levels.CUSTOM
		g.mode = Game.Mode.ESCAPE
		g.start()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		g.monster.set_physics_process(false)
		await t.wait(0.5)
		if g.facility.boards:
			g.board.open(g.facility.boards[0])
			await t.wait(0.5)
			await t.snap("board_" + what)
			g.board.close()
		if what == "most":
			g.facility.set_red_lights(true)
			await t.wait(2.5)
			print("fps with every lamp on, by the way out: %d" % Engine.get_frames_per_second())
			g.player.global_position = g.facility.cell_pos(g.facility.cells[g.facility.cells.size() / 2])
			await t.wait(2.5)
			print("and in the middle: %d" % Engine.get_frames_per_second())
			g.facility.set_red_lights(false)
		await _above(t, what)
	# How it ends, in the biggest one
	for c in g.facility.cells:
		for i in 12:
			g.record.add(g.facility.cell_pos(c) + Vector3(-1.7 + 0.3 * i, 0.5, 1.6), RunLog.WALL, 0.1)
	g._finish(false)
	await t.wait(4.0)
	await t.snap("end")
	g.recap.flip()
	await t.wait(5.0)
	await t.snap("recap")

## Its plan: every kind of room in a colour of its own, hatches white, panels yellow.
static func _above(t: Node, what: String) -> void:
	var g: Game = t.g
	var f := g.facility
	var box := f.bounds()
	var cam := Camera3D.new()
	var marks := Node3D.new()
	g.world.add_child(marks)
	marks.add_child(cam)
	marks.position.y = 60.0 # clear of the building
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = maxf(box.size.y, box.size.x * 9.0 / 16.0) * Facility.CELL + 6.0
	cam.position = Vector3(box.get_center().x + 0.5, 0, box.get_center().y + 0.5) * Facility.CELL + Vector3.UP * 20.0
	cam.rotation.x = -PI / 2
	cam.far = 40.0
	cam.make_current()
	g.hud.visible = false
	g.grain.visible = false
	var block := func(p: Vector3, size: Vector3, col: Color) -> void:
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.disable_fog = true
		m.albedo_color = col
		Props.mesh(marks, p, size, m)
	for c in f.cells:
		var k := f.kind_at(c)
		block.call(f.cell_pos(c), Vector3(4, 0.1, 4), Color(0.16, 0.16, 0.16) if k < 0 else Color.from_hsv(k * 0.381, 0.75, 0.5))
		for d in f.wall_dirs(c):
			block.call(f.cell_pos(c) + Vector3(d.x, 0.5, d.y) * 1.9, Vector3(absf(d.y) * 4 + 0.3, 0.1, absf(d.x) * 4 + 0.3), Color(0.8, 0.8, 0.8))
	for p in f.panels:
		block.call(p.global_position * Vector3(1, 0, 1) + Vector3.UP * 2, Vector3(2, 0.1, 2), Color.YELLOW)
	for h in (f.crawl.hatches if f.crawl else []):
		block.call(h.global_position * Vector3(1, 0, 1) + Vector3.UP * 2, Vector3(1.8, 0.1, 1.8), Color.WHITE)
	await t.wait(0.4)
	await t.snap("above_" + what)
	marks.queue_free()
	g.hud.visible = true
	g.player.cam.make_current()
