extends RefCounted
## The sprinklers: when they come on, that everybody gets the same puddles, and that there
## is a dry way everywhere even when those are as big as they get.

static func run(t: Node) -> void:
	await t.fresh()
	await _when(t)
	await _dry(t)
	await _growing(t)
	await _lidar(t)
	t.g.level = Levels.MEDIUM

static func _when(t: Node) -> void:
	var g: Game = t.g
	for lv in Levels.ALL.size():
		g.level = lv
		for smashed: bool in [false, true]:
			await t.fresh()
			g.monster.set_physics_process(false)
			var early := false
			for i in range(0, g.facility.panels.size() - 1):
				early = early or g.raining and i < g.rules.sprinklers
				if smashed:
					g.entity_broke_panel(i)
				else:
					g.report_hack(i, true)
			t.check(not early and g.panels_left == 1 and g.raining == (lv > 0) and (g.facility.deluge != null) == (lv > 0), "%s, panels %s: %s with one left" % [["easy", "medium", "hard", "complex"][lv], "smashed" if smashed else "hacked", "the sprinklers come on" if lv else "no sprinklers"])
		if lv > 0:
			g.report_hack(g.facility.panels.size() - 1, true)
			g.end_hush()
			var was := g.rain_age
			await t.frames(20)
			t.check(g.escaping and g.raining and g.rain_age > was, "and they stay on for the escape")
	g.start_tutorial()
	await t.frames(3)
	g.monster.set_physics_process(false)
	for i in range(0, g.facility.panels.size() - 1):
		g._panel_down(i, false)
	t.check(not g.raining, "nor in the tutorial")
	g.tutorial = false

## Walk a fine net over the floor with a player's width, without the water and then
## with it: whatever could be reached before still can be.
static func _dry(t: Node) -> void:
	var g: Game = t.g
	var lost := 0
	var cells := 0
	var all := 0
	var narrow := INF
	var covered := 0.0
	var floor_all := 0
	var floor_wet := 0
	var laid := []
	for go in 8:
		g.level = 1 + go % 3
		await t.fresh()
		g.monster.set_physics_process(false)
		g.player.set_physics_process(false)
		var f := g.facility
		f.rain(go * 91 + 3)
		t.check(await t.until(func() -> bool: return f.deluge.laid, 20.0), "laid out")
		f.deluge.grow(1e5)
		laid.append(f.deluge.puddles.size())
		for p in f.deluge.lanes:
			for c: int in f.deluge._by_cell.get(Vector2i((p / Facility.CELL).floor()), []):
				narrow = minf(narrow, p.distance_to(f.deluge.puddles[c].at) - f.deluge.puddles[c].r)
		var space := f.get_world_3d().direct_space_state
		var body := CapsuleShape3D.new()
		body.radius = 0.35
		body.height = 1.5
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = body
		q.collision_mask = 1
		q.exclude = f.blast_doors.map(func(d: BlastDoor) -> RID: return d.get_rid()) # as if they were all open
		var step := 0.2
		var per := 20
		var free := {} # point -> whether it is dry for the whole width of a player
		for c: Vector2i in f.cells + f.voids.keys(): # the catwalks cut across corners
			for x in per:
				for y in per:
					var k := Vector2i(c.x * per + x, c.y * per + y)
					var at := Vector3((k.x + 0.5) * step, 0.95, (k.y + 0.5) * step)
					q.transform.origin = at
					if not space.intersect_shape(q, 1).is_empty():
						continue
					var dry := true
					for i: int in f.deluge._by_cell.get(c, []):
						if Vector2(at.x, at.z).distance_to(f.deluge.puddles[i].at) < f.deluge.puddles[i].r + 0.35:
							dry = false
					free[k] = dry
					if f.room_of.has(c) and not f.is_catwalk(f.kind_at(c)) and not f.tunnels.has(c):
						floor_all += 1
						floor_wet += 1 if f.in_puddle(at) else 0
		var start := f.exit_cell * per + Vector2i.ONE * (per / 2)
		var any := _flood(free, start, false)
		var dry := _flood(free, start, true)
		var of := func(reached: Dictionary) -> Dictionary:
			var out := {}
			for k: Vector2i in reached:
				out[Vector2i((Vector2(k) / per).floor())] = true
			return out
		var before: Dictionary = of.call(any)
		var after: Dictionary = of.call(dry)
		cells += f.cells.filter(func(c: Vector2i) -> bool: return before.has(c)).size()
		all += f.cells.size()
		for c: Vector2i in before:
			if not after.has(c):
				lost += 1
				print("  map %d: no dry way to %s (%s)" % [go, c, f.kind_at(c)])
		for c in f.cells: # and through every doorway, both ways being the same
			for n in f.ways(c):
				if f.cid(n) > f.cid(c) and before.has(c) and before.has(n) and not f.diagonals.get(c, []).has(n):
					var d := n - c
					var across := Vector2i(absi(d.y), absi(d.x))
					var edge := n * per if d.x + d.y > 0 else c * per
					var wide := func(from: Dictionary) -> bool: return range(per).any(func(i: int) -> bool: return from.has(edge + across * i) and from.has(edge + across * i - d.abs()))
					if wide.call(any) and not wide.call(dry):
						lost += 1
						print("  map %d: no dry way from %s to %s" % [go, c, n])
		for p in f.panels: # near enough to use it
			var near := dry.keys().any(func(k: Vector2i) -> bool: return Vector2((k.x + 0.5) * step, (k.y + 0.5) * step).distance_to(Vector2(p.global_position.x, p.global_position.z)) < 1.6)
			if not near:
				lost += 1
				print("  map %d: no dry way to the panel in %s" % [go, f.cell_of(p.global_position)])
	t.check(cells > all * 0.97 and lost == 0, "8 maps: a dry way for a whole player to every cell, through every doorway and to every panel (%d cells, %d cut off)" % [cells, lost])
	var share := float(floor_wet) / floor_all
	t.check(share > 0.12 and share < 0.5, "with %d%% of the floor under water in the end (%s puddles)" % [roundi(share * 100), laid])
	t.check(narrow > 0.45, "no puddle comes nearer than %.2f m to the middle of a dry way" % narrow)

static func _flood(free: Dictionary, start: Vector2i, dry: bool) -> Dictionary:
	var been := {start: true}
	var edge: Array[Vector2i] = [start]
	while not edge.is_empty():
		var at: Vector2i = edge.pop_back()
		for d: Vector2i in Facility.DIRS:
			var n := at + d
			if not been.has(n) and free.has(n) and (not dry or free[n]):
				been[n] = true
				edge.append(n)
	return been

static func _growing(t: Node) -> void:
	var g: Game = t.g
	g.level = Levels.HARD
	seed(40)
	await t.fresh()
	var f := g.facility
	g.monster.set_physics_process(false)
	g.break_system("sprinklers")
	await t.until(func() -> bool: return f.deluge.laid, 20.0)
	var d := f.deluge
	var other := Deluge.new() # somebody else's computer
	f.add_child(other)
	other.begin(f, int(d._rng.seed))
	await t.until(func() -> bool: return other.laid, 20.0)
	t.check(hash(other.puddles) == hash(d.puddles), "the same seed gives the same puddles")
	other.free()
	var total := []
	var worst := 0.0
	for s: float in [0.0, 19.0, 60.0, 120.0, 240.0, 400.0]:
		d.grow(s)
		total.append(range(d.puddles.size()).reduce(func(a: float, i: int) -> float: return a + PI * d.size_of(i) ** 2, 0.0))
		for i in d.puddles.size():
			var was := d.size_of(i)
			d.age += 1.0
			worst = maxf(worst, d.size_of(i) - was)
			d.age -= 1.0
	print("  square metres after 0, 19, 60, 120, 240 and 400 s: ", total.map(func(a: float) -> int: return roundi(a)))
	t.check(total[1] == 0.0 and total[2] > 0.0 and total[2] < total[5] * 0.2 and total[3] < total[5] * 0.65 and total[4] < total[5], "they come slowly")
	t.check(worst < 0.06, "the quickest spreads by %.0f mm a second" % (worst * 1000.0))
	d.grow(1e5)
	var t0 := Time.get_ticks_usec()
	for i in 20000:
		f.in_puddle(Vector3(randf() * 144, 0, randf() * 132))
	var each := (Time.get_ticks_usec() - t0) / 20000.0
	t.check(each < 10.0, "asking whether somewhere is wet takes %.2f us" % each)
	# The entity goes from the middle of one cell to the next
	var steps := 0
	var splashes := 0
	for i in 60:
		var way := f.path_cells(f.cell_pos(f.random_cell()), f.cell_pos(f.random_cell()))
		for k in way.size() - 1:
			for s in 4:
				var p := way[k].lerp(way[k + 1], s / 4.0) + Vector2.ONE * 0.5
				steps += 1
				splashes += 1 if f.in_puddle(Vector3(p.x, 0, p.y) * Facility.CELL) else 0
	print("  the entity splashes at %d%% of its steps, in the end" % roundi(100.0 * splashes / steps))

static func _lidar(t: Node) -> void:
	var g: Game = t.g
	var f := g.facility
	var l := g.player.lidar
	g.rain_age = 1.0
	f.deluge.grow(1.0)
	g.player.set_physics_process(false)
	l.load_dots(PackedVector3Array())
	f.deluge.grow(10.0)
	var at := f.cell_pos(f.exit_cell)
	g.player.global_position = at
	g.player.rotation = Vector3.ZERO
	await t.frames(2)
	var kept := g.record.beams
	for i in 2000:
		l._fire()
	var struck := 2000 - l.count
	t.check(struck > 25 and struck < 110, "%d of 2000 beams meet a drop" % struck)
	t.check(g.record.beams - kept <= l.count, "and those are not recorded")
	# Flooded dots go, a few at a time
	f.deluge.grow(1e5)
	var spots := PackedVector3Array()
	for p in f.deluge.puddles:
		spots.append(Vector3(p.at.x, 0.0, p.at.y))
	var dry := f.deluge.lanes[0]
	for i in 40000 - spots.size():
		spots.append(Vector3(dry.x, 0.0, dry.y))
	l.load_dots(spots)
	var changes := l.changes
	var slowest := 0
	for i in 161:
		var t0 := Time.get_ticks_usec()
		l._wash(1.0 / 60.0)
		slowest = maxi(slowest, Time.get_ticks_usec() - t0)
	var gone := spots.size() - l.kept().size()
	t.check(gone == f.deluge.puddles.size(), "dots under water are washed away, and no others (%d)" % gone)
	t.check(l.changes - changes <= 2, "the projector is told %d times" % (l.changes - changes))
	print("  the slowest frame of that took %.2f ms" % (slowest / 1000.0))
	# The picture in the puddles is taken every other frame, and looked up by where it was taken
	var at_wet := f.deluge.puddles[0].at as Vector2
	var eye := t.get_viewport().get_camera_3d()
	g.player.set_physics_process(false)
	g.player.process_mode = Node.PROCESS_MODE_DISABLED
	eye.top_level = true
	eye.global_position = Vector3(at_wet.x + 0.5, 1.6, at_wet.y)
	eye.look_at(Vector3(at_wet.x, 0.0, at_wet.y))
	g.rain_age = 1000.0 # they have all spread
	var mirrors: bool = Settings.gfx.mirrors
	Settings.gfx.mirrors = true
	f.set_red_lights(true)
	f.sight.again()
	await t.frames(3)
	var drawn := 0
	for i in 20:
		await t.get_tree().process_frame
		drawn += 1 if f.mirror.render_target_update_mode == SubViewport.UPDATE_ALWAYS else 0
	t.check(f.mirror.wanted and drawn == 10, "the puddles are mirrored on every other frame (%d of 20)" % drawn)
	var view: Projection = f.puddle_mat.get_shader_parameter("mirror_view")
	var there := view * Vector4(at_wet.x, 0.0, at_wet.y, 1.0)
	t.check(Vector2(there.x, there.y).length() / there.w < 0.02, "and show what is above them, where it belongs")
	Settings.gfx.mirrors = mirrors
