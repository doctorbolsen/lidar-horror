extends RefCounted
## Every effect on a name at the sizes they are written in, the CUSTOMISE page, the names on
## the screen, and the map at the end with eight players.

const WHO := [["Ada", "red", "glow", "glow"], ["Żółw", "white", "frost", ""], ["WWWWWWWWWWWWWWWW", "blue", "outline", "fade"], ["", "orange", "", ""], ["Mara", "pink", "dots", "glow"], ["mara", "electric_blue", "fade", "fade"], ["a name this long", "electric_yellow", "frost", ""], ["Ünal", "light_electric_blue", "glow", "glow"]]

## All effects in every face and size, in a few colours; and the colours beside each other.
class Sheet extends Control:
	var hues: Array[String] = ["pink", "electric_blue", "yellow"]
	func _process(_dt: float) -> void:
		queue_redraw()
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.02, 0.022, 0.025))
		draw_rect(Rect2(0, size.y * 0.62, size.x, size.y), Color(0.34, 0.35, 0.34)) # steel is no darker than this
		var y := 26.0
		for face: Array in [[Style.DIAL, 14], [Style.DIAL, 15], [Style.BODY, 16], [Style.BODY, 18], [Style.HEAD, 24], [Style.HEAD, 46]]:
			for h in hues.size() if face[1] < 46 else 1:
				for i in Profiles.guises.size():
					NameTag.write(self, face[0], Vector2(20 + i * 210, y), "Mara Vex 7", face[1], Profiles.hue(hues[h]), Profiles.guises[i][0], 6)
				y += face[1] * 1.35 + 3
		y = size.y * 0.62 + 34
		for h in 2:
			for i in Profiles.guises.size():
				NameTag.write(self, Style.BODY, Vector2(20 + i * 210, y), "Mara Vex 7", 18, Profiles.hue(hues[h]), Profiles.guises[i][0], 4)
			y += 30
		draw_rect(Rect2(0, y, size.x, size.y), Color.BLACK)
		for i in Profiles.hues.size():
			var at := Vector2(20 + i % 6 * 210, y + 30 + i / 6 * 50)
			NameTag.write(self, Style.DIAL, at, Profiles.hues[i][1], 14, Profiles.hues[i][2])
			draw_rect(Rect2(at + Vector2(0, 8), Vector2(180, 2)), Profiles.hues[i][2])

static func run(t: Node) -> void:
	var g: Game = t.g
	var c := g.customise
	await t.wait(2.0)
	Feats.done = {}
	var sheet := Sheet.new()
	g.add_child(sheet)
	var top := CanvasLayer.new()
	g.add_child(top)
	sheet.reparent(top)
	sheet.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await t.snap("n_sheet")
	sheet.hues = ["white", "red", "electric_yellow"]
	await t.snap("n_sheet2")
	t.get_window().size = Vector2i(1920, 1080)
	await t.wait(0.4)
	await t.snap("n_sheet_big")
	t.get_window().size = Vector2i(1280, 720)
	top.queue_free()
	c.open()
	await t.snap("c_empty")
	Settings.called = "Mara"
	Settings.hue = "pink"
	c._write()
	await t.snap("c_typing")
	c._done(true)
	c._go(CustomiseUI.Part.HUE)
	c._look_at(8)
	await t.snap("c_hue_locked")
	Pad.active = true
	c._write()
	await t.snap("c_pad")
	Pad.active = false
	c._go(CustomiseUI.Part.GUISE)
	c._look_at(2)
	await t.snap("c_guise_locked")
	for a in Achievements.ALL:
		Feats.done[a[0]] = 1
	c._go(CustomiseUI.Part.HUE)
	c._look_at(9)
	c._go(CustomiseUI.Part.GUISE)
	for i in range(1, 6):
		c._look_at(i)
		await t.snap("c_guise_%d" % i)
	c._go(CustomiseUI.Part.TRAIL)
	c._look_at(1)
	await t.wait(1.0)
	await t.snap("c_trail")
	c._look_at(2)
	for i in 3:
		await t.wait(1.2)
		await t.snap("c_trail_fade_%d" % i)
	t.get_window().size = Vector2i(1920, 1080)
	await t.wait(0.4)
	await t.snap("c_big")
	t.get_window().size = Vector2i(1280, 720)
	await t.wait(0.4)
	c.close()
	seed(5)
	Settings.called = WHO[0][0]
	Settings.hue = WHO[0][1]
	Settings.guise = WHO[0][2]
	Settings.trail = WHO[0][3]
	# In the lobby
	for i in range(1, 8):
		g.profiles._who[i + 1] = Profiles.checked(WHO[i])
	g.state = Game.State.LOBBY
	g.reach.way = Reach.Way.HOME
	g.lobby.set_process(false)
	g.lobby.here.assign(range(1, 9))
	g.profiles._order.assign(range(1, 9))
	g.lobby.visible = true
	g.lobby.queue_redraw()
	await t.snap("l_names")
	g.lobby.set_process(true)
	g.state = Game.State.MENU
	# In a run
	g._begin(9, PackedInt32Array([1, 2, 3, 4, 5, 6, 7, 8]), false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.tips.close()
	g.events.timer = 1e9
	g.set_physics_process(false)
	g.monster.set_physics_process(false)
	g.player.set_process_unhandled_input(false)
	for i in range(1, 8):
		g.profiles._who[i + 1] = Profiles.checked(WHO[i])
	var f := g.facility
	var home := f.cell_pos(f.exit_cell)
	for p: Player in g.players.values():
		p.set_physics_process(false)
		if p != g.player:
			p.global_position = home + Vector3((p.number - 5) * 1.1, 0, -4.0 - p.number * 1.3)
	await t.stand(home + Vector3(0, 0, 1.5), home + Vector3(0, 0, -8))
	for id in [3, 7]:
		g.catch_player(g.players[id])
	g.ping_team()
	await t.snap("r_ping")
	g.player.alive = false
	g.dead_for = 60.0
	for id in [8, 5, 7]:
		g.watch(g.players[id])
		g.message_left = 0.0
		await t.wait(0.3)
		await t.snap("r_watching_%d" % id)
	g.player.alive = true
	g.watched = null
	await _map(t)

static func _map(t: Node) -> void:
	var g: Game = t.g
	var f := g.facility
	g.record = RunLog.new()
	for cell in f.cells:
		if randf() < 0.8:
			for i in 60:
				g.record.add(f.cell_pos(cell) + Vector3(randf_range(-1.9, 1.9), randf_range(0, 2.5), [-1.9, 1.9].pick_random()), RunLog.WALL, randf_range(0, 300))
	g.run_time = 300.0
	for id: int in g.players.keys() + [RunLog.IT]:
		var at := f.cell_pos(f.exit_cell if id else f.lair)
		var time := 0.0
		var off := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		while time < 300.0:
			for q in f.route(at, f.cell_pos(f.random_cell())):
				var to := f.cell_pos(Vector2i(q)) + off
				for k in 4:
					at = at.lerp(to, (k + 1) / 4.0) if k else at.lerp(to, 0.25)
					g.record.step(id, at, minf(time, 300.0))
					time += 0.9
		if id:
			g.players[id].global_position = at
		else:
			g.monster.global_position = at
	g.player.alive = true
	for id in [1, 3, 5, 6]:
		g.record.gone(g.players[id], false, 250.0 + id * 5)
	g._player_gone(8)
	g._finish(false)
	g.recap.clock = 60.0
	g.recap.flip()
	g.recap.age = 3.0
	await t.wait(0.2)
	await t.snap("e_early")
	for i in 3: # the fade, as it goes
		g.recap.age = 10.0
		await t.wait(1.1)
		await t.snap("e_half_%d" % i)
	g.recap.age = 20.0
	await t.wait(0.2)
	await t.snap("e_full")
	# With one other, close to, with each trail
	for trail: String in ["", "glow", "fade"]:
		g.to_menu()
		Settings.hue = "pink"
		Settings.trail = trail
		g._begin(9, PackedInt32Array([1]), false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		var at := g.facility.cell_pos(g.facility.exit_cell)
		for i in 70:
			g.record.step(1, at + Vector3(sin(i * 0.25) * 1.6, 0, -i * 0.25), i * 0.6)
		for i in 20:
			g.record.step(1, at + Vector3(sin(70 * 0.25) * 1.6 + i * 0.4, 0, -17.5), 42 + i * 0.6)
		g.run_time = 55.0
		g._finish(false)
		g.recap.clock = 60.0
		g.recap.flip()
		for i in 2:
			g.recap.age = 20.0
			await t.wait(1.3)
			await t.snap("e_%s_%d" % [trail if trail else "none", i])
