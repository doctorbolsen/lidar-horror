## The graphics page, the warning, the best times, and the same views on LOW, MEDIUM and HIGH.
static func run(t: Node) -> void:
	var g: Game = t.g
	g.warning.open()
	await t.wait(1.2)
	await t.snap("g_warning")
	g.warning.visible = false
	Settings.best = {0: 411.0, 1: 754.0, 5: 1190.0}
	await t.wait(2.5)
	g.title.open(Title.Sheet.LEVEL)
	await t.snap("g_best")
	g.title.sheet = Title.Sheet.MAIN
	g.options.open(OptionsUI.Page.OPTIONS)
	await t.snap("g_options")
	g.options._go(OptionsUI.Page.GRAPHICS)
	await t.snap("g_page")
	g.options.close()
	g.state = Game.State.LOBBY
	g.reach.way = Reach.Way.HOME
	await t.snap("g_lobby")
	g.reach.way = Reach.Way.NONE
	g.state = Game.State.MENU
	seed(5)
	g._begin(5, PackedInt32Array([1]), false, 2)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	g.player.set_process_unhandled_input(false)
	g.player.set_physics_process(false)
	g.message_left = 0.0
	var f := g.facility
	var hall: Vector2i = f.cells.filter(func(c: Vector2i) -> bool: return f.room_of[c] < 0 and c.y < 28)[7]
	g.monster.global_position = f.cell_pos(f.lair)
	t.scan(6000)
	for red: bool in [true, false]:
		f.set_red_lights(red)
		for s: Array in [["tank", f.to_global(f.clone_lab.out_spot), 2.4], ["hall", f.cell_pos(hall), 0.0], ["vault", f.cell_pos(f.lair + f.deck_way), 0.0]]:
			g.player.global_position = s[1]
			g.player.rotation.y = s[2]
			t.scan(5000)
			for q in 3:
				Settings.gfx = Graphics.PRESETS[q].duplicate()
				Settings.save()
				await t.wait(0.5)
				await t.snap("g_%s_%s_%s" % [s[0], "red" if red else "dark", Graphics.NAMES[q].to_lower()])
	g.set_paused(true)
	g.options.open(OptionsUI.Page.GRAPHICS)
	await t.snap("g_page_in_run")
	g.options.close()
	g.set_paused(false)
	g.escaping = true
	g.player.escaped = true
	g.run_time = 640.0
	f.open_exit()
	g._finish(true)
	await t.wait(5.0)
	await t.snap("g_won")
