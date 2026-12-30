## The heavy plant, by white light, by alarm light and by lidar.
static func run(t: Node) -> void:
	seed(5)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	g.god = true
	var views := []
	var of := func(kind: int) -> Facility.Room: return f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == kind)[0]
	var cold: Rect2i = of.call(Facility.Kind.COOLANT).rect
	var last := cold.end - Vector2i.ONE
	views.append(["cold1", cold.position, last])
	views.append(["cold2", Vector2i(last.x, cold.position.y), Vector2i(cold.position.x, last.y)])
	views.append(["cold3", last, last - Vector2i(1, 0)])
	var walk: Array[Vector2i] = f.generator_room().walk
	views.append(["gen1", walk[0], walk[2]])
	views.append(["gen2", walk[2], walk[2] + walk[2] - walk[1]])
	views.append(["gen3", walk[4], walk[3]])
	var n := 0
	for c in f.cells:
		if n >= 6 or f.room_of[c] >= 0 or f.tunnels.has(c) or c.y > Facility.GH - 9 or (c.x * 7 + c.y) % 3:
			continue
		for d: Vector2i in Facility.DIRS:
			if range(1, 4).all(func(i: int) -> bool: return f.room_of.get(c + d * i, 0) < 0 and f.is_open(c + d * (i - 1), c + d * i)):
				views.append(["hall%d" % n, c, c + d])
				n += 1
				break
	for c in f.cells: # doorways seen from the hall
		if f.room_of[c] >= 0 or c.y > Facility.GH - 6:
			continue
		for o in f.ways(c):
			if f.is_door(c, o) and f.is_open(c, c + c - o) and views.size() < 15:
				views.append(["door%d" % (views.size() - 12), c + c - o, o])
	for kind: int in [Facility.Kind.LAB, Facility.Kind.LOBBY]:
		var r: Rect2i = of.call(kind).rect
		views.append(["room%d" % kind, r.position, r.end - Vector2i.ONE])
	views.append(["entry", f.exit_cell, f.exit_cell + Vector2i.UP])
	for v: Array in views:
		var id: String = v[0]
		await t.stand(f.cell_pos(v[1]), f.cell_pos(v[2]))
		if id.begins_with("gen"):
			g.player.cam.rotation.x = 0.12
		g._cheat_key(KEY_F2)
		await t.snap(id + "_white")
		g._cheat_key(KEY_F2)
		if id in ["cold1", "gen1", "gen2", "hall0", "hall2"]:
			g.player.lidar.count = 0
			g.player.lidar.next = 0
			t.scan(9000)
			await t.snap(id + "_dots")
			g.player.lidar.mm.visible_instance_count = 0
		f.alarm = true
		f.set_red_lights(true)
		await t.wait(0.3)
		await t.snap(id + "_red")
		f.alarm = false
		f.set_red_lights(false)
		g.player.cam.rotation.x = 0.0
