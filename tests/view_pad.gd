extends RefCounted
## Every screen that has words of its own for a controller.
static func run(t: Node) -> void:
	var g: Game = t.g
	await t.wait(2.5)
	Pad.active = true
	await t.snap("p_title")
	g.options.open(OptionsUI.Page.CONTROLS)
	await t.snap("p_controls")
	g.options.close()
	g.options.open(OptionsUI.Page.OPTIONS)
	await t.snap("p_options")
	g.options.close()
	g.title.sheet = Title.Sheet.CO_OP
	g.ask_address()
	g.address.text = "K7QM-2XRD"
	await t.snap("p_join")
	g.close_address()
	g.state = Game.State.LOBBY
	g.reach.way = Reach.Way.KNOCK
	g.reach.code = Reach.encode("44.44.44.10", 24565, Reach.Kind.HOST)
	await t.snap("p_lobby")
	g.ask_address()
	await t.snap("p_lobby_typing")
	g.close_address()
	g.reach.way = Reach.Way.NONE
	g.state = Game.State.MENU
	await t.begin()
	Pad.active = true
	Settings.tips = true
	g.tips.start()
	await t.wait(0.3)
	await t.snap("p_card")
	g.tips.close()
	g.open_board(g.facility.boards[0])
	g.board.picked = 1
	await t.wait(0.5)
	await t.snap("p_board")
	g.board.close()
	for k in HackUI.Kind.values():
		g.player.busy = true
		g.hack.open(g.facility.panels[0])
		g.hack.kind = k
		g.hack.left = 20.0
		g.hack._next_lock()
		await t.snap("p_hack_%d" % k)
		g.hack.close()
	g.start_tutorial()
	g.player.set_process_unhandled_input(false)
	await t.wait(0.4)
	g.lesson._enter(1)
	await t.snap("p_lesson")
