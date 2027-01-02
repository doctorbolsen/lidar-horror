## Every menu, and the cards about the tools.
static func run(t: Node) -> void:
	var g: Game = t.g
	await t.wait(3.5)
	await t.snap("m_title")
	g.title.choice = 2
	g.title._out = 4
	g.title._out_for = 1.0
	await t.snap("m_title2")
	g.title.open(Title.Sheet.MODE)
	await t.snap("m_mode")
	g.title.open(Title.Sheet.LEVEL)
	Settings.best = {1: 754.0, 101: 1190.0}
	await t.snap("m_level")
	g.title.open(Title.Sheet.WANTS)
	g.title.choice = 1
	await t.snap("m_wants")
	g.choose_level(Levels.CUSTOM)
	g.title.open(Title.Sheet.WANTS)
	await t.snap("m_wants_custom")
	g.title.open(Title.Sheet.CUSTOM)
	await t.snap("m_custom")
	g.choose_level(Levels.MEDIUM)
	g.title.open(Title.Sheet.TUTORIAL)
	await t.snap("m_tutorial")
	g.title.open(Title.Sheet.CO_OP)
	await t.snap("m_coop")
	g.title.choice = 1
	g.ask_address()
	await t.snap("m_address")
	g.address.visible = false
	g.state = Game.State.LOBBY
	await t.snap("m_lobby")
	g.reach.way = Reach.Way.HOME
	await t.snap("m_lobby_levels")
	g.reach.way = Reach.Way.NONE
	Settings.best = {}
	g.title.back()
	g.state = Game.State.MENU
	g.options.open(OptionsUI.Page.OPTIONS)
	g.options.choice = 1
	await t.snap("m_options")
	var had := g.options.channels
	g.options.channels = [["master", "Master"], ["ambience", "Ambience"], ["entity", "Entity"], ["tools", "Tools"], ["ui", "Interface"], ["voice", "Building"]]
	g.options.choice = 0
	await t.snap("m_options_many")
	g.options._go(OptionsUI.Page.SOUND)
	g.options.choice = 2
	await t.snap("m_sound")
	g.options.channels = had
	g.options._go(OptionsUI.Page.CONTROLS)
	g.options.choice = 9
	g.options.note = "Radar was on that key. The two have swapped."
	await t.snap("m_controls")
	g.options.note = ""
	g.options.taking = "crank"
	g.options.choice = 14
	await t.snap("m_rebinding")
	g.options.close()
	Settings.tips = true
	await t.begin()
	t.scan(5000)
	for i in 4:
		g.tips.at = i
		await t.snap("m_tip%d" % i)
	g.tips.close()
	g.player.select(Player.Tool.FLASH)
	await t.wait(1.0)
	await t.snap("m_hud")
	g.set_paused(true)
	await t.snap("m_pause")
	g.set_paused(false)
	g.players[2] = g.player
	g.tips.start()
	g.tips.at = 4
	await t.snap("m_tip_coop")
	g.set_paused(true)
	await t.snap("m_pause_coop")
	g.set_paused(false)
	g.players.erase(2)
	g.message_left = 0.0
	g.tips.close()
	g.board.open(g.facility.boards[0])
	await t.wait(0.5)
	await t.snap("m_board")
	g.board.close()
	g.hack.open(g.facility.panels[0])
	await t.snap("m_hack")
	g.hack.close()
	# How it ends
	g._finish(false)
	await t.wait(2.2)
	await t.snap("m_dead")
	await t.wait(1.0)
	g.recap.flip()
	await t.wait(3.6)
	await t.snap("m_map")
	g.start()
	await t.wait(0.3)
	g.escaping = true
	g.player.escaped = true
	g.facility.open_exit()
	g._finish(true)
	await t.wait(5.0)
	await t.snap("m_won")
	g.start_tutorial()
	await t.wait(0.5)
	await t.snap("m_lesson")
	g.lesson.hint = "It caught you. Out there, that is the end."
	g.lesson._enter(17)
	await t.wait(1.0)
	await t.snap("m_lesson2")
	g._finish(true)
	await t.wait(4.0)
	await t.snap("m_lesson_end")
	g.to_menu()
	await t.wait(3.0)
	for px: Vector2i in [Vector2i(2560, 1440), Vector2i(900, 900)]:
		t.get_window().size = px
		await t.wait(0.4)
		await t.snap("m_title_%d" % px.x)
		g.options.open(OptionsUI.Page.CONTROLS)
		await t.snap("m_controls_%d" % px.x)
		g.options.close()
