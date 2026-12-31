extends RefCounted
## The lidar map at the end of a run, the record behind it, and the panels' lights.

static func run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var f := g.facility
	var p := g.player
	g.monster.set_physics_process(false)
	# The record keeps what the screen loses
	p.lidar.spread = 0.75
	for turn in 4:
		p.rotation.y = turn * PI / 2
		await t.frames(1)
		for i in 400:
			p.lidar._fire()
	var kept := g.record.points.size()
	t.check(g.record.beams > 1200 and kept > 300 and kept < g.record.beams, "dots are recorded, without the doubles (%d of %d)" % [kept, g.record.beams])
	p.lidar.corrupt(400)
	await t.frames(100)
	t.check(g.record.points.size() == kept and Array(g.record.points).all(func(d: Vector3) -> bool: return d.y > -10.0), "a corrupted scan does not touch it")
	# The entity, scanned, is told apart from the building
	g.monster.global_position = p.global_position + Vector3(0, 0, -4)
	p.rotation.y = 0.0
	p.cam.rotation.x = -0.25
	p.lidar.spread = 0.3
	await t.frames(3)
	for i in 300:
		p.lidar._fire()
	t.check(g.record.kinds.has(RunLog.ENTITY), "dots on the entity are marked as such")
	# There and back over the network
	var a := RunLog.new()
	var b := RunLog.new()
	var some := g.record.points.slice(0, 700)
	for d in some:
		a.queue(d, RunLog.ENTITY)
	var got := PackedVector3Array()
	var packets := 0
	while true:
		var data := a.packet()
		if data.is_empty():
			break
		packets += 1
		got.append_array(b.take(7, data, 1.0))
	var worst := 0.0
	for i in mini(got.size(), some.size()):
		worst = maxf(worst, got[i].distance_to(some[i]))
	t.check(got.size() == 700 and packets == 2 and worst < 0.005 and b.kinds[0] == RunLog.ENTITY, "sent in 6 bytes each, %.1f mm off at worst" % (worst * 1000))
	# Panels
	g.report_hack(0, true)
	g.entity_broke_panel(1)
	await t.frames(5)
	var hacked := f.panels[0]
	var smashed := f.panels[1]
	t.check(hacked.dead and not hacked.smashed and hacked.glow.visible and hacked.glow.light_color == Panel3D.HACKED, "a hacked panel shines green")
	t.check(smashed.smashed and not smashed.glow.visible and smashed.led.albedo_color == Color.BLACK, "a smashed one has no light")
	var still: Panel3D = f.panels[2]
	t.check(await t.until(func() -> bool: return still.glow.visible, 60.0) and still.glow.light_color == Panel3D.LOCKED, "one that holds blinks red")
	# Boards
	g.open_board(f.boards[-1])
	await t.frames(3)
	t.check(g.board.visible and g.board.systems().size() == 10, "a board opens without any sensors")
	g.board.close()
	# Walk, die, and look at the map
	p.global_position = f.cell_pos(f.exit_cell + Vector2i.UP * 3)
	await t.frames(40)
	g.monster.global_position = p.global_position + Vector3(0, 0, -1.2)
	g.catch_player(p)
	t.check(g.state == Game.State.DEAD and g.recap.clock >= 0.0 and not g.recap.visible, "the ending plays first")
	t.check(g.recap.mapped.size() > 2 and g.recap.share > 0.0 and g.recap.share < 0.3, "only what was scanned is on the map (%d of %d cells)" % [g.recap.mapped.size(), f.cells.size()])
	t.check(g.record.tracks[1][0].size() > 1 and g.record.ends.size() == 1 and not g.record.ends[0].out, "with your route, and where it caught you")
	t.check(g.recap.stats.any(func(s: Array) -> bool: return s[1] == "2 of %d down" % f.panels.size()) and g.recap.stats.any(func(s: Array) -> bool: return s[1] == "1 smashed"), "and honest figures")
	g.recap.clock = 1.0
	await t.frames(5)
	t.press(KEY_TAB)
	t.check(not g.recap.visible, "it cannot be asked for before the last words")
	g.recap.clock = 30.0
	await t.frames(5)
	t.check(not g.recap.visible and "[Tab] Stats" in g.hud._again(), "it does not come by itself, but is offered")
	t.press(KEY_TAB)
	t.check(g.recap.visible and "[Tab] Back" in g.hud._again(), "Tab opens it")
	t.press(KEY_TAB)
	await t.frames(2)
	t.check(not g.recap.visible, "and closes it")
	t.press(KEY_TAB)
	g.recap.age = 20.0
	await t.frames(5)
	t.check(g.recap.visible and g.recap.modulate.a == 1.0, "then the map comes")
	var end: Dictionary = g.record.ends[0]
	t.check(g.recap._played().x >= end.time and g.recap.where(RunLog.IT, g.recap._played().y).distance_to(end.pos) < 1.5, "and ends with the entity on top of you")
	t.press(KEY_ENTER)
	await t.frames(3)
	t.check(g.state == Game.State.PLAY and not g.recap.visible and g.recap.scene == null and g.record.beams == 0, "Enter goes straight to a new run with an empty record")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	# Winning, and the tutorial
	g._finish(true)
	t.check(g.recap.clock >= 0.0 and g.recap.delay > 2.0 and not g.recap.visible, "after a win the walk into the snow comes first")
	t.press(KEY_ESCAPE)
	await t.frames(3)
	t.check(g.state == Game.State.MENU and g.recap.clock < 0.0, "Esc leaves at once")
	await t.fresh()
	g.tutorial = true
	g._finish(false)
	t.check(g.recap.clock < 0.0, "no map after the tutorial")
	g.tutorial = false
