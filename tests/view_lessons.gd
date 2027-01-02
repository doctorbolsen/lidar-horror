extends RefCounted
## Pictures of the cards of a contracted run, alone and in co-op, with keys and with a
## controller; and of the step with the valuable, as it really looks.

static func run(t: Node) -> void:
	var g: Game = t.g
	var was := Settings.tips
	Settings.tips = true
	for asked: Dictionary in [{any = 3}, {}]:
		g._begin(9, PackedInt32Array([1]), false, Levels.MEDIUM, {mode = Game.Mode.CONTRACTED, goals = {valuables = asked, contract = {}, challenge = {id = "alive"}}})
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		g.monster.set_physics_process(false)
		t.scan(3000)
		g.tips.at = g.tips.count() - 1
		g.tips.age = 1.0
		await t.snap("l_card_%s" % ("any" if asked else "none"))
		if asked:
			Pad.active = true
			await t.snap("l_card_pad")
			Pad.active = false
			g.players[2] = g.player
			g.tips.at = 0
			g.freeze()
			await t.wait(0.6)
			await t.snap("l_card_coop")
			Pad.active = true
			await t.snap("l_card_coop_pad")
			Pad.active = false
			g.players.erase(2)
	g.tips.close()
	Settings.tips = was
	g.start_tutorial(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.player.set_process_unhandled_input(false)
	var l := g.lesson
	var enter := func(id: String) -> void:
		for i in l.steps().size():
			if l.steps()[i][0] == id:
				l._enter(i)
		l.since = 1.0
	g.player.global_position = g.facility.cell_pos(Vector2i(11, 5))
	enter.call("wind")
	g.player.lidar.charge = 1.0
	await t.wait(0.3)
	enter.call("worth")
	var it: Valuable = g.loot.lying[AdvancedTutorial.LOOT]
	g.player.look_at(it.global_position * Vector3(1, 0, 1))
	g.player.lidar.spread = 0.6
	t.scan(2500)
	await t.wait(0.4)
	await t.snap("l_worth_far")
	g.player.global_position = it.global_position * Vector3(1, 0, 1) + (g.player.global_position - it.global_position).slide(Vector3.UP).normalized() * 1.5
	g.player.cam.look_at(it.global_position)
	t.scan(2500)
	await t.wait(0.4)
	await t.snap("l_worth_near")
	g.player.cam.rotation.x = 0.0
	g.player.global_position = g.facility.cell_pos(Vector2i(11, 5))
	g.player.look_at(it.global_position * Vector3(1, 0, 1))
	g.player.cam.rotation.x = -0.3
	l.since = AdvancedTutorial.STUCK + 1.0
	await t.wait(0.3)
	await t.snap("l_worth_mark")
	Pad.active = true
	await t.snap("l_worth_pad")
	Pad.active = false
	it.interact(g)
	await t.wait(0.5)
	await t.snap("l_worth_taken")
	l.set_physics_process(false) # or it goes on by itself
	for id: String in ["silence", "take", "tracker", "water"]:
		enter.call(id)
		await t.wait(0.3)
		await t.snap("l_" + id)
