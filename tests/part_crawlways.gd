extends RefCounted
## The maintenance tunnels: where they go, and that you can get through them.

static func run(t: Node) -> void:
	_layouts(t)
	await _through(t)
	t.g.to_menu()

## Made as the game makes them, without the furniture, which they do not ask about.
static func _layouts(t: Node) -> void:
	var few := 0
	var broken := 0
	var gain: Array[PackedFloat32Array] = [[], [], [], []]
	for i in 60:
		seed(i * 17 + 3)
		var f := Facility.new()
		f.rules = Levels.ALL[i % 4]
		while not f._layout():
			pass
		f._choose_airlocks()
		f._choose_blast_doors()
		f._choose_tunnels()
		f._build_astar()
		var w := Crawlways.new()
		f.add_child(w)
		w.build(f)
		few += 1 if w.hatches.size() < 3 else 0
		for a in w.hatches:
			broken += 0 if f.room_of.get(f.cell_of(a.position), 0) < 0 else 1
			for b in w.hatches:
				if a != b:
					var down := w.distance(w.ladders[a.index].position, w.ladders[b.index].position)
					var up := f.path_distance(a.position, b.position)
					broken += 1 if is_inf(down) else 0
					if a.index < b.index:
						gain[i % 4].append(up / Tuning.WALK_SPEED - down / Tuning.CRAWL_SPEED - Tuning.CRAWL_TIME * 2)
		if i < 4:
			print("  level %d: %d hatches, %d m of bore, %d recesses" % [i, w.hatches.size(), (w.bore.size() - 1) * 4, w.niches.size()])
		f.free()
	t.check(few == 0 and broken == 0, "60 maps: three hatches or more, all in hallways and all joined (%d, %d)" % [few, broken])
	for i in 4:
		gain[i].sort()
		var g := gain[i]
		var better := Array(g).filter(func(s: float) -> bool: return s > 0.0).size()
		print("  %s: seconds won on foot over all pairs: worst %.0f, median %.0f, best %.0f; %d of %d quicker" % [Levels.NAMES[i], g[0], g[g.size() / 2], g[-1], better, g.size()])

static func _through(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	g.monster.set_physics_process(false)
	g.events.timer = 1e9
	var p := g.player
	var w := g.facility.crawl
	p.global_position = w.hatches[0].global_position + Vector3(0.3, 0, 0)
	p.climb(w.hatches[0])
	t.check(await t.until(func() -> bool: return p.crawling() and p.climbing <= 0.0, 3.0), "down the hatch")
	var to := w.ladders[1].global_position
	var way := w.path(p.global_position, to)
	Input.action_press("forward")
	var clock := g.run_time
	for spot in way:
		await t.until(func() -> bool:
			p.rotation.y = atan2(p.global_position.x - spot.x, p.global_position.z - spot.z)
			return p.global_position.distance_to(spot) < 0.25, 10.0)
	Input.action_release("forward")
	t.check(p.global_position.distance_to(to) < 0.4, "and on hands and knees to the next one (%.0f s)" % (g.run_time - clock))
	p.climb(w.ladders[1])
	t.check(await t.until(func() -> bool: return not p.crawling() and p.climbing <= 0.0, 3.0) and p.global_position.y == 0.0, "and up again")
