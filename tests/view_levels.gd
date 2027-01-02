extends RefCounted
## The difficulties: on the title, in the lobby, and on the office screen; and the test
## room with the radar on its stand.
static func run(t: Node) -> void:
	var g: Game = t.g
	await t.wait(2.5)
	g.title.open(Title.Sheet.LEVEL)
	await t.snap("v_title_pick")
	g.title.sheet = Title.Sheet.MAIN
	g.state = Game.State.LOBBY
	g.reach.way = Reach.Way.KNOCK
	g.reach.code = Reach.encode("44.44.44.10", 24565, Reach.Kind.HOST)
	g.level = Levels.HARD
	await t.wait(0.3)
	await t.snap("v_lobby")
	g.reach.way = Reach.Way.NONE
	g.reach.code = ""
	g.state = Game.State.MENU
	for lv in Levels.ALL.size():
		g.level = lv
		seed(12)
		await t.begin()
		g.open_board(g.facility.boards[0])
		await t.wait(0.6)
		await t.snap("v_board_%d" % lv)
		g.board.close()
	# The stand, by white light
	var r := g.facility.ranging
	var at := func(v: Vector3) -> Vector3: return r.to_global(v) * Vector3(1, 0, 1)
	g.god = true
	g.unseen = true
	g._cheat_key(KEY_F2)
	await t.stand(at.call(Vector3(-0.4, 0, 2.3)), at.call(Vector3(-0.45, 0, 0.8)))
	g.player.cam.rotation.x = -0.35
	await t.snap("v_stand_empty")
	load("res://tests/view_ranging.gd").fill(t, 24000)
	g.player.global_position = at.call(Vector3(-0.4, 0, 2.3))
	g.monster.global_position = g.facility.cell_pos(g.facility.cell_of(r.global_position + Vector3(24, 0, 10)))
	g.request_dock(true)
	g.request_dock(true, true)
	await t.stand(at.call(Vector3(-0.4, 0, 2.3)), at.call(Vector3(-0.45, 0, 0.8)))
	g.player.cam.rotation.x = -0.35
	await t.snap("v_stand_full")
	g._cheat_key(KEY_F2)
	g.god = false
	await t.wait(9.0)
	for s: float in [4.0, 15.0, 30.0]:
		r.clock = s
		await t.stand(at.call(Vector3(-0.1, 0, 1.6)), at.call(Vector3(0, 0, -4)))
		g.player.cam.rotation.x = -0.02
		await t.wait(0.2)
		await t.snap("v_screen_%02d" % int(s))
	g.request_dock(false)
	await t.wait(1.0)
	r.clock = 5.0
	await t.snap("v_radar_only")
