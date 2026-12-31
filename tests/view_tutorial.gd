extends RefCounted
## Pictures of the tutorial: the text at each step, and the map lit up.

static func run(t: Node) -> void:
	var g: Game = t.g
	g.start_tutorial()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.player.set_process_unhandled_input(false)
	await t.wait(0.5)
	var f := g.facility
	var l := g.lesson
	var go := func(id: String) -> void:
		for i in Tutorial.STEPS.size():
			if Tutorial.STEPS[i][0] == id:
				l._enter(i)
	await t.snap("u_look")
	g.player.lidar.spread = 0.75
	go.call("scan")
	t.scan(4000)
	await t.wait(0.4)
	await t.snap("u_scan")
	l.set_physics_process(false)
	g.monster.set_physics_process(false)
	g.sun.visible = true
	g.look_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	g.look_env.ambient_light_color = Color.WHITE
	g.look_env.ambient_light_energy = 0.55
	g.look_env.volumetric_fog_enabled = false
	g.player.lidar.mm.visible_instance_count = 0
	for at: Array in [["leave", TutorialMap.O + Vector2i(4, 10), TutorialMap.O + Vector2i(5, 11)], ["puddle", TutorialMap.O + Vector2i(6, 11), TutorialMap.O + Vector2i(9, 11)], ["battery", TutorialMap.O + Vector2i(12, 11), TutorialMap.O + Vector2i(11, 10)], ["office", TutorialMap.O + Vector2i(13, 13), TutorialMap.O + Vector2i(11, 13)], ["clear", TutorialMap.O + Vector2i(13, 15), TutorialMap.O + Vector2i(13, 18)], ["panel", TutorialMap.O + Vector2i(14, 19), TutorialMap.O + Vector2i(15, 18)], ["last", TutorialMap.O + Vector2i(12, 21), TutorialMap.O + Vector2i(11, 20)], ["run", TutorialMap.O + Vector2i(14, 22), TutorialMap.O + Vector2i(14, 26)]]:
		go.call(at[0])
		await t.stand(f.cell_pos(at[1]), f.cell_pos(at[2]))
		await t.wait(0.4)
		await t.snap("u_" + at[0])
	go.call("speaker")
	g.open_board(f.boards[0])
	l.since = 1.0
	await t.wait(0.5)
	await t.snap("u_board")
	g.board.close()
	go.call("stun")
	l.put_back()
	l.since = 1.0
	await t.wait(0.4)
	await t.snap("u_hint")
	g.open_hack(f.panels[0])
	go.call("hack")
	l.since = 1.0
	await t.wait(0.4)
	await t.snap("u_hack")
	g.hack.close()
	g.player.escaped = true
	g.escaping = true
	f.set_hatch(true)
	g._finish(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await t.wait(4.0)
	await t.snap("u_end")
