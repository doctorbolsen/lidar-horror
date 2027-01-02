extends RefCounted
## What only the biggest building has: a grid that goes on past the usual one, two lidar
## test rooms that are used apart from each other, and a real network of tunnels.

static func run(t: Node) -> void:
	await t.fresh()
	t.g.level = Levels.COMPLEX
	await _grid(t)
	await _maps(t)
	await _two_rooms(t)
	await _signs(t)
	t.g.level = Levels.MEDIUM

static func _grid(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var f := g.facility
	var ids := {}
	var zones := {}
	var there := true
	for x in range(f.grid.position.x, f.grid.end.x):
		for y in range(f.grid.position.y, f.grid.end.y):
			var c := Vector2i(x, y)
			ids[f.cid(c)] = true
			zones[f.zone_of(c)] = true
			there = there and f.cell_of(f.cell_pos(c)) == (c if not f.voids.has(c) else f.cell_of(f.cell_pos(c)))
			there = there and f._edge(c, c + Vector2i.RIGHT) == f._edge(c + Vector2i.RIGHT, c)
	t.check(ids.size() == f.grid.get_area() and ids.keys().min() == 0 and ids.keys().max() < 10000, "every cell of the grid has a number of its own")
	t.check(there and f.grid.position.y < 0 and f.grid.encloses(f.bounds()), "and its own place, north of nought as well")
	t.check(f.exit_cell == Vector2i(Facility.GW / 2, Facility.GH - 1), "the way out is where it always is")
	var end := Vector3(f.grid.end.x, 0, f.grid.end.y) * Facility.CELL + Vector3(0, 0, 40)
	var start := Vector3(f.grid.position.x, 0, f.grid.position.y) * Facility.CELL
	t.check(start.x > RunLog.LOW.x and start.z > RunLog.LOW.z and end.x < RunLog.LOW.x + 65535 * RunLog.SCALE and end.z < RunLog.LOW.z + 65535 * RunLog.SCALE, "a dot anywhere in there fits in a packet")
	# What the camera sees, at the far end as well
	var far := f.cells[0]
	for c in f.cells:
		if c.y < far.y and f.room_of[c] < 0:
			far = c
	g.monster.set_physics_process(false)
	g.player.global_position = f.cell_pos(far)
	await t.frames(3)
	f.sight.again()
	t.check(not f.sight.everything and f.sight.seen.has(Sight._id(far)) and f.sight.seen.size() < f.cells.size() / 2, "the walls hide what is behind them up there too (%d cells of %d in view)" % [f.sight.seen.size(), f.cells.size()])

static func _maps(t: Node) -> void:
	var g: Game = t.g
	var least := {cells = 1 << 30, bore = 1 << 30, loops = 1 << 30, hatches = 1 << 30}
	var ok := true
	var furthest := 0.0
	var flooded := 0.0
	var twice := INF
	for go in 8:
		await t.fresh()
		var f := g.facility
		var w := f.crawl
		g.monster.set_physics_process(false)
		least.cells = mini(least.cells, f.cells.size())
		least.bore = mini(least.bore, w.bore.size())
		least.hatches = mini(least.hatches, w.hatches.size())
		var ends := 0
		for c: Vector2i in w.bore:
			ends += w.bore[c].size()
			var foot := Crawlways.foot(c)
			var way := w.distance(foot, w.nearest(foot).global_position)
			furthest = maxf(furthest, way)
			if w.bore[c].size() == 1 and not w.mouth(c):
				ok = false
				print("  a dead end at ", c)
		least.loops = mini(least.loops, ends / 2 - w.bore.size() + 1)
		# Under the middle of the building, not only round it
		var middle := f.bounds()
		middle = middle.grow_individual(-middle.size.x / 4, -middle.size.y / 4, -middle.size.x / 4, -middle.size.y / 4)
		ok = ok and w.hatches.any(func(h: CrawlHatch) -> bool: return middle.has_point(f.cell_of(h.position)))
		ok = ok and f.boards.size() == 3 and f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.ANECHOIC).size() == 2
		for kind: int in [Facility.Kind.ANECHOIC, Facility.Kind.RANGING]:
			var two := f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == kind)
			ok = ok and Facility.gap(two[0].rect, two[1].rect) >= Facility.PAIR_GAP
		# Locks: six kinds on eight panels, and no two of a kind near each other
		var locks := {}
		for p in f.panels:
			if locks.has(p.puzzle):
				twice = minf(twice, p.global_position.distance_to(locks[p.puzzle].global_position))
				ok = ok and p.lone
			locks[p.puzzle] = p
		ok = ok and locks.size() == HackUI.Kind.size()
	t.check(ok, "8 maps: three offices, two pairs of test rooms far apart, all six locks, hatches in the middle too, no dead ends")
	t.check(least.cells > 400 and least.bore > 105 and least.loops >= 8 and least.hatches >= 10, "they are big (at least %s)" % least)
	t.check(twice > 20.0, "a lock you have met before is somewhere else (%d m at the nearest)" % twice)
	# From the worst place, starting when the water begins to drag, as slow as it ever gets
	flooded = Tuning.CRAWL_FILL * Tuning.CRAWL_DEEP + furthest / (Tuning.CRAWL_SPEED * Tuning.CRAWL_DRAG)
	t.check(flooded < Tuning.CRAWL_FILL * 0.75, "never more than %d m to a ladder: whoever goes when the water drags is out after %d s of %d" % [furthest, flooded, Tuning.CRAWL_FILL])

static func _stand(t: Node, r: Ranging, at := Vector3(0, 0, 2.2)) -> void:
	await t.face(r.cradle, r.to_global(at) * Vector3(1, 0, 1))

static func _two_rooms(t: Node) -> void:
	var g: Game = t.g
	g._begin(4242, PackedInt32Array([1, 2]), false, Levels.COMPLEX)
	g.monster.set_physics_process(false)
	g.events.timer = 1e9
	var f := g.facility
	g.monster.global_position = f.cell_pos(f.exit_cell)
	var p := g.player
	var other: Player = g.players[2]
	other.set_physics_process(false)
	other.safe = 1e9
	var a := f.rangings[0]
	var b := f.rangings[1]
	t.check(a.index == 0 and b.index == 1 and f.ranging == a, "two lidar test rooms")
	await _stand(t, b)
	p.lidar.spread = 0.75
	for i in 300:
		p.lidar._fire()
	g.request_dock(true)
	t.check(g.docked(1) == 1 and g.docked(0) == 0 and g.dock_of(1) == b and not p.has_lidar() and b.on and not a.on, "yours goes into the one you stand in")
	# With it gone there is nothing to put in the other, but the radar is another matter
	await _stand(t, a)
	t.check(a.cradle.prompt() == "", "nothing is offered in the other room")
	g.request_dock(true)
	t.check(g.docked(0) == 0, "and nothing happens there")
	g.request_dock(true, true)
	t.check(g.docked(0, true) == 1 and g.dock_of(1, true) == a and a.radar_in and not b.radar_in, "the radar can go in that one")
	await t.frames(2)
	t.check(p.radar._in == a, "where it sweeps")
	g.radar_echo(a.global_position + Vector3(5, 0, 5), Radar.PULSE)
	t.check(a.echoes.size() == 1 and b.echoes.is_empty(), "and is drawn")
	# Somebody else in the first, at the same time
	g._dock_set(2, false, 0)
	t.check(g.dock_of(2) == a and g.dock_of(1) == b and a.holder == 2 and b.holder == 1 and not other.has_lidar(), "two players have theirs in two rooms")
	g.request_dock(false)
	t.check(g.docked(0) == 2 and g.docked(1) == 0 and p.has_lidar() and not b.on and a.on, "yours comes out of yours, from wherever you are, and theirs stays")
	g._empty_dock(other)
	g._empty_dock(p)
	t.check(g.lidar_docks.values().max() == 0 and g.radar_docks.values().max() == 0 and not a.on, "both are free again")
	await t.fresh()

static func _signs(t: Node) -> void:
	var g: Game = t.g
	var f := g.facility
	var ok := f.boards.size() == 3
	for i in f.boards.size(): # SEC 2 on the plan is where STATION 2 is
		ok = ok and f.number_of(f.room_of[f.cell_of(f.boards[i].global_position)]) == " %d" % (i + 1)
	t.check(ok, "the offices on the plan are numbered like their stations")
	for b in f.boards:
		ok = ok and b.speakers.size() + b.doors.size() == 9
	t.check(ok, "nine switches at each")
	var letters := {}
	for d in f.blast_doors.slice(0, f.rules.doors):
		letters[BoardUI.LETTERS[d.index % BoardUI.LETTERS.length()]] = true
	t.check(letters.size() == f.rules.doors, "and every door has its own letter")
