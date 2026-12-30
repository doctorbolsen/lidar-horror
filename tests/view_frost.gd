extends RefCounted
## The coolant bay as it bursts, and the ice after it.

static func run(t: Node) -> void:
	seed(5)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	g.god = true
	g.unseen = true
	var bay: Rect2i = f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.COOLANT)[0].rect
	var a := f.cell_pos(bay.position)
	var b := f.cell_pos(bay.end - Vector2i.ONE)
	var vat := Frost.vats(f)[0].position
	g.monster.global_position = vat
	g._cheat_key(KEY_F2)
	await t.stand(b, a)
	if OS.get_cmdline_user_args().size() > 2:
		await fps(t, a, b, vat)
		return
	g.message_left = 0.0
	await t.snap("f_before")
	g.look_env.volumetric_fog_enabled = true
	g.burst_coolant()
	g.monster.global_position = f.cell_pos(f.lair)
	for i in 5:
		await t.snap("f_blast%d" % i)
		await t.wait([0.05, 0.2, 0.5, 1.0, 0.1][i])
	while g.cold.clock < 30.0:
		g.cold._process(0.25)
	await t.stand(f.cell_pos(f.cell_of(vat + Vector3(2.5, 0, 2.5))), vat)
	g.look_env.volumetric_fog_enabled = false
	await t.snap("f_wreck_clear")
	g.look_env.volumetric_fog_enabled = true
	var hall: Vector2i = g.cold.zone.keys().filter(func(c: Vector2i) -> bool: return g.cold.zone[c] == 1 and f.room_of[c] < 0)[0] if g.cold.zone.keys().any(func(c: Vector2i) -> bool: return g.cold.zone[c] == 1 and f.room_of[c] < 0) else bay.position
	var next := f.ways(hall).filter(func(c: Vector2i) -> bool: return g.cold.zone.get(c, 9) != 0)
	var rim: Vector2i = g.cold.zone.keys().filter(func(c: Vector2i) -> bool: return g.cold.zone[c] == Tuning.COLD_REACH)[0]
	var past := f.ways(rim).filter(func(c: Vector2i) -> bool: return not g.cold.zone.has(c))
	var spots := {
		"bay": [b, a], "vat": [f.cell_pos(f.cell_of(vat + Vector3(2.5, 0, 2.5))), vat],
		"hall": [f.cell_pos(hall), f.cell_pos(next[0]) if not next.is_empty() else a],
		"rim": [f.cell_pos(past[0]) if not past.is_empty() else a, f.cell_pos(rim)],
	}
	g.player.set_physics_process(true)
	for id: String in spots:
		for light: String in ["white", "red", "dark"]:
			if g.bright != (light == "white"):
				g._cheat_key(KEY_F2)
			g.look_env.volumetric_fog_enabled = true
			f.set_red_lights(light == "red")
			await t.stand(spots[id][0], spots[id][1])
			g.message_left = 0.0
			g.player.lidar.load_dots(PackedVector3Array())
			if light == "dark":
				g.god = false
				t.scan(5000)
			await t.wait(0.9)
			if light == "dark":
				g.player._ice[Player.Tool.LIDAR] = 1.0
			await t.snap("f_%s_%s" % [id, light])
			g.god = true
			g.player.lidar.load_dots(PackedVector3Array())

	# The blast again as you would meet it: in the dark, in the next run
	await t.begin()
	g.unseen = true
	f = g.facility
	bay = f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.COOLANT)[0].rect
	vat = Frost.vats(f)[0].position
	g.monster.global_position = vat
	await t.stand(f.cell_pos(bay.end - Vector2i.ONE), vat)
	g.player.set_physics_process(true)
	g.god = false
	await t.wait(0.5)
	g.burst_coolant()
	g.monster.global_position = f.cell_pos(f.lair)
	for i in 5:
		await t.snap("f_dark_blast%d" % i)
		await t.wait([0.05, 0.2, 0.6, 1.5, 0.1][i])

static func fps(t: Node, a: Vector3, b: Vector3, _vat: Vector3) -> void:
	var g: Game = t.g
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	g._cheat_key(KEY_F2)
	for when: String in ["before", "blast", "settled"]:
		if when == "blast":
			g.burst_coolant()
		if when == "settled":
			while g.cold.clock < 40.0:
				g.cold._process(0.25)
		for red: bool in [false, true]:
			g.facility.set_red_lights(red)
			await t.stand(b, a)
			await t.wait(1.8)
			print("fps %s %s %d" % [when, "alarm" if red else "dark", Engine.get_frames_per_second()])
