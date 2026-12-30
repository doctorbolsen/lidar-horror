## Every menu, and the cards about the tools.
static func run(t: Node) -> void:
	var g: Game = t.g
	await t.wait(3.5)
	await t.snap("m_title")
	g.options.open(OptionsUI.Page.OPTIONS)
	g.options.choice = 1
	await t.snap("m_options")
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
