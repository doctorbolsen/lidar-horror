extends RefCounted
## On hands and knees: what you see of the tunnels yourself, a hatch on the way down and up,
## the water, drowning, a teammate crawling and climbing, and the map at the end.

static func run(t: Node) -> void:
	var g: Game = t.g
	g._begin(9, PackedInt32Array([1, 2, 3]), false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.tips.close()
	g.events.timer = 1e9
	g.set_physics_process(false)
	g.monster.set_physics_process(false)
	g.player.set_process_unhandled_input(false)
	for id in [2, 3]:
		g.players[id].set_physics_process(false)
	var w := g.facility.crawl
	var p := g.player
	var mate: Player = g.players[2]
	Player.told_tools = false
	p.global_position = w.hatches[0].global_position + Vector3(0, 0, 1.4)
	await t.wait(0.3)
	await t.snap("crawl_0_hatch")
	p.climb(w.hatches[0])
	for i in 7:
		await t.wait(0.08)
		await t.snap("crawl_1_down%d" % i)
	await t.wait(1.0)
	await t.snap("crawl_2_in")
	Input.action_press("forward")
	for i in 4:
		await t.wait(0.25)
		await t.snap("crawl_3_going%d" % i)
	Input.action_release("forward")
	p.global_position = w.ladders[0].global_position
	p.climb(w.ladders[0])
	for i in 7:
		await t.wait(0.08)
		await t.snap("crawl_3_up%d" % i)
	await t.wait(1.0)
	p.global_position = w.ladders[0].global_position
	# Somebody else, in there
	g.god = true
	g._cheat_key(KEY_F2)
	g.hud.visible = false
	var way := w.path(w.ladders[0].global_position, w.ladders[1].global_position)
	var ahead := (way[2] - way[1]).normalized()
	p.global_position = way[1]
	p.look_at(way[1] + ahead)
	p.cam.rotation.x = -0.1
	for view: Array in [["behind", ahead, 2.0], ["front", -ahead, 2.0], ["side", ahead.cross(Vector3.UP), 2.0]]:
		mate.global_position = way[1] + ahead * view[2]
		mate.look_at(mate.global_position + view[1])
		for i in 3:
			for k in 12 + i * 3: # on the spot: the floor goes by instead
				await t.get_tree().process_frame
				mate.thief._was += mate.global_basis * Vector3(0, 0, 3.0) * t.get_process_delta_time()
			await RenderingServer.frame_post_draw
			t.get_viewport().get_texture().get_image().save_png(t.out.path_join("crawl_4_%s%d.png" % [view[0], i]))
	g._cheat_key(KEY_F2)
	mate.look_at(mate.global_position + ahead)
	await t.wait(0.4)
	await t.snap("crawl_5_mate_as_it_is")
	g._cheat_key(KEY_F2)
	# And through a hatch
	p.set_physics_process(false)
	p._fold(false)
	p.cam.position.y = 1.6
	p.global_position = w.hatches[0].global_position + Vector3(0, 0, 2.0)
	p.look_at(w.hatches[0].global_position)
	p.cam.rotation.x = -0.45
	mate.global_position = w.hatches[0].global_position
	mate.net_pos = mate.global_position
	await t.wait(0.3)
	for k: float in [0.1, 0.3, 0.45]:
		mate.climbing = Tuning.CRAWL_TIME * (1.0 - k)
		w.hatches[0]._turn(CrawlHatch.OPEN * minf(1.0, k * 3.0))
		await t.wait(0.1)
		await t.snap("crawl_6_mate_down%d" % int(k * 100))
	mate.climbing = 0.0
	g._cheat_key(KEY_F2)
	g.god = false
	g.hud.visible = true
	# The water
	mate.global_position = g.facility.cell_pos(g.facility.exit_cell)
	p.global_position = way[1]
	p.look_at(way[1] + ahead)
	p._fold(true)
	p.set_physics_process(true)
	p.cam.rotation.x = 0.0
	g.raining = true
	g.facility.rain(5)
	for share: float in [0.3, 0.6, 0.9, 0.97]:
		g.rain_age = Tuning.CRAWL_FILL * share
		await t.wait(0.6)
		await t.snap("crawl_7_water%d" % int(share * 100))
	g.rain_age = Tuning.CRAWL_FILL
	for left: float in [0.9, 0.5, 0.15]:
		await t.wait(0.2)
		p.air = left
		await t.wait(0.4)
		await t.snap("crawl_8_under%d" % int(left * 100))
	p.air = 0.005
	for i in 5:
		await t.wait(0.7)
		await t.snap("crawl_9_drowning%d" % i)
	await t.wait(1.5)
	g.watch(g.players[3])
	g.players[3].global_position = g.remains[1].global_position + Vector3(0, 0, 1.6)
	g.players[3].rotation = Vector3.ZERO
	g.players[3].cam.rotation.x = -0.5
	g.god = true
	g._cheat_key(KEY_F2)
	await t.wait(0.5)
	await t.snap("crawl_10_washed_up")
	# The map: one route under the floor
	g._cheat_key(KEY_F2)
	g.god = false
	for i in way.size():
		g.record.step(1, way[i], 1.0 + i * 0.8)
		if i:
			g.record.step(1, way[i - 1].lerp(way[i], 0.5), 0.6 + i * 0.8)
	g.run_time = 60.0
	for who: Player in g.living():
		g.drown_player(who)
	g.recap.clock = 60.0
	g.recap.flip()
	g.recap.age = 60.0
	await t.wait(0.5)
	await t.snap("crawl_11_map")
