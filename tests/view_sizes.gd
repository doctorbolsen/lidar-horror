extends RefCounted
## Every screen at every shape of window, with the longest things that can stand on them.
## Drawn off screen, so that the window may be bigger than the monitor.
const SIZES := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(2560, 1080)]

static func run(t: Node) -> void:
	var g: Game = t.g
	seed(4)
	var glass := SubViewport.new()
	glass.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	glass.size_2d_override_stretch = true
	t.add_child(glass)
	g.reparent(glass)
	await t.wait(2.5)
	var snap := func(id: String) -> void:
		await t.wait(0.1)
		await RenderingServer.frame_post_draw
		glass.get_texture().get_image().save_png(t.out.path_join(id + ".png"))
	for px: Vector2i in SIZES:
		glass.size = px
		glass.size_2d_override = Vector2i(Vector2(px) * maxf(1280.0 / px.x, 720.0 / px.y))
		await t.wait(0.4)
		var s := "%dx%d_" % [px.x, px.y]
		g.menu_note = "No answer from that address."
		await snap.call(s + "title")
		g.title.open(Title.Sheet.LEVEL)
		await snap.call(s + "level")
		g.title.open(Title.Sheet.CO_OP)
		g.title.choice = 1
		g.ask_address()
		await snap.call(s + "address")
		g.address.visible = false
		g.title.back()
		g.menu_note = ""
		g.state = Game.State.LOBBY
		g.reach.way = Reach.Way.SHUT
		g.reach.code = Reach.encode("44.44.44.10", 24565, Reach.Kind.HOST)
		g.choose_mode(Game.Mode.CONTRACTED)
		await snap.call(s + "lobby")
		g.choose_mode(Game.Mode.ESCAPE)
		g.reach.way = Reach.Way.NONE
		g.reach.code = ""
		g.state = Game.State.MENU
		g.options.open(OptionsUI.Page.OPTIONS)
		await snap.call(s + "options")
		g.options._go(OptionsUI.Page.SOUND)
		await snap.call(s + "sound")
		g.options._go(OptionsUI.Page.CONTROLS)
		Settings.bind("crouch", KEY_BACKSPACE)
		Settings.bind("crank", KEY_SCROLLLOCK)
		Settings.bind("forward", KEY_KP_SUBTRACT)
		Settings.bind("interact", -MOUSE_BUTTON_MIDDLE)
		await snap.call(s + "controls")
		g.options.close()
		await t.begin()
		t.scan(1500)
		g.player.set_physics_process(false)
		g.player.lidar.charge = 0.0
		g.player.lidar.heat = 0.7
		await t.wait(0.4)
		await snap.call(s + "play")
		g.player.tool = Player.Tool.FLASH
		g.player.flash_charge = 0.4
		await t.wait(0.3)
		await snap.call(s + "play2")
		Settings.tips = true
		g.tips.at = 2
		g.tips.visible = true
		await snap.call(s + "tip")
		g.players[2] = g.player
		g.tips.at = 3
		g.set_paused(true)
		g.pause.choice = 3
		await snap.call(s + "pause")
		g.set_paused(false)
		g.tips.close()
		g.players.erase(2)
		g.board.open(g.facility.boards[0])
		await t.wait(0.6)
		await snap.call(s + "board")
		g.board.close()
		for kind in 6:
			g.facility.panels[0].puzzle = kind
			g.hack.open(g.facility.panels[0])
			await snap.call(s + "hack%d" % kind)
			g.hack.close()
		for i in 4:
			g.record.tracks[90 + i] = g.record.tracks.values()[0]
		g.report_hack(0, true)
		g._finish(false)
		await t.wait(5.4)
		await snap.call(s + "map")
		Settings.tips = false
		Settings.keys = {}
		Settings.save()
		g.to_menu()
		await t.wait(1.6)
