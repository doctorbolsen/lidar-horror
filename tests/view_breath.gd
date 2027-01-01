extends RefCounted
## Holding your breath, from fresh to nearly out of it, the controls page, and its card.
static func run(t: Node) -> void:
	var g: Game = t.g
	g.options.open(OptionsUI.Page.CONTROLS)
	await t.snap("breath_controls")
	g.options.close()
	await t.begin()
	Settings.tips = true
	g.tips.start()
	g.tips.at = 4
	await t.wait(0.3)
	await t.snap("breath_card")
	g.tips.close()
	t.scan(4000)
	for s: float in [1.0, 0.5, 0.05]:
		g.player.set_physics_process(false)
		g.player.holding = true
		g.player.stamina = s
		await t.wait(0.3)
		await t.snap("breath_%d" % int(s * 100))
