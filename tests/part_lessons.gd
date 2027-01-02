extends RefCounted
## What the game explains: the cards at the start of a run, which depend on the mode, and the
## words of both tutorials with the keyboard and with a controller.

static func _begin(t: Node, mode: Game.Mode, goals := {}) -> Game:
	var g: Game = t.g
	Settings.tips = true
	g._begin(9, PackedInt32Array([1]), false, Levels.EASY, {mode = mode, goals = goals})
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.monster.set_physics_process(false)
	return g

static func _names(g: Game) -> Array:
	return g.tips.cards().map(func(c: Array) -> String: return c[0])

static func run(t: Node) -> void:
	await t.fresh()
	var had := Settings.tips
	var g := _begin(t, Game.Mode.ESCAPE)
	t.check(g.tips.at == 0 and g.tips.count() == 5 and not _names(g).has("objectives"), "no card about objectives where there are none")
	g = _begin(t, Game.Mode.PRACTICE)
	t.check(g.tips.count() == 5, "nor in practice")
	g = _begin(t, Game.Mode.CONTRACTED, {valuables = {}, contract = {}, challenge = {}})
	t.check(g.tips.count() == 5, "nor in a contracted run that asks for nothing")
	g = _begin(t, Game.Mode.CONTRACTED, {valuables = {}, contract = {}, challenge = {id = "alive"}})
	t.check(g.job.any() and g.tips.count() == 6 and _names(g)[5] == "objectives" and not g.tips.cards()[5][3].contains("amber"), "alone it is the last one, and says nothing of valuables if nobody wants any")
	g = _begin(t, Game.Mode.CONTRACTED, {valuables = {any = 2}, contract = {}, challenge = {}})
	t.check(g.tips.holding() and g.tips.cards()[5][3].contains("amber"), "with valuables it says how to know them")
	for i in 6:
		t.check(g.tips.at == i and g.tips.holding(), "card %d" % (i + 1))
		g.tips.age = 1.0
		g.tips.queue_redraw()
		t.press(KEY_ENTER)
		await t.get_tree().process_frame
	t.check(g.tips.at == -1 and not t.get_tree().paused, "and after the last one the world goes on")
	g.players[2] = g.player
	t.check(g.tips.count() == 7 and _names(g)[0] == "objectives" and _names(g)[6] == "tool_pinger", "in co-op it comes first, and the pinger last")
	g.players.erase(2)
	t.check(not TipsUI.words(TipsUI.OBJECTIVES[2] + TipsUI.VALUABLES).contains("{") and TipsUI.words(TipsUI.OBJECTIVES[2]).contains("Press [Tab]:"), "it names the key")
	var was := Pad.active
	Pad.active = true
	t.check(TipsUI.words(TipsUI.OBJECTIVES[2]).contains("Hold [%s]:" % Pad.name_of(JOY_BUTTON_BACK)), "and the button, which is held")
	var ok := true
	for s: Array in Tutorial.STEPS + AdvancedTutorial.MORE:
		for line: String in [s[1], s[2]]:
			var says := Tutorial.words(line)
			if says.contains("{") or says.contains("mouse") or says.contains("not bound") or says.contains("[1]") or says.contains("[2]"):
				ok = false
				print("  with a controller: ", says)
	Pad.active = was
	t.check(ok, "both tutorials make sense with a controller")
	Settings.tips = had
	g.mode = Game.Mode.ESCAPE
	g.to_menu()
