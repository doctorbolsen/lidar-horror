extends Node
## Measures maps, and shows whether they have changed. Not part of run.sh:
##   godot --headless --path . res://tests/mapstat.tscn -- LEVEL FIRST_SEED LAST_SEED [draw]
## For each seed: how often the plan had to be tried, milliseconds for the plan and for all of
## it, what is in it, and sums of the plan, the things in it, the tunnels and every node. Those
## are the same before and after a change that should leave the maps of a level alone. `draw`
## prints the building, a letter for each kind of room, with the tunnels (#) under it.
func _ready() -> void:
	Settings.persist = false
	Reach.online = false
	var a := OS.get_cmdline_user_args()
	var g := Game.new()
	g.skip_intro = true
	add_child(g)
	for s in range(int(a[1]), int(a[2]) + 1):
		var t := Time.get_ticks_usec()
		seed(s)
		var trial := Facility.new()
		trial.rules = Levels.ALL[int(a[0])]
		var tries := 1
		while not trial._layout():
			tries += 1
		var lay := (Time.get_ticks_usec() - t) / 1000
		trial.free()
		t = Time.get_ticks_usec()
		g._begin(s, PackedInt32Array([1]), false, int(a[0]))
		var all := (Time.get_ticks_usec() - t) / 1000
		_say(g.facility, s, tries, lay, all)
		print("SUMS level %s seed %d: %s" % [a[0], s, _sum(g.facility)])
		if a.size() > 3:
			_draw(g.facility)
	if a[0] == "0":
		for second: bool in [false, true]:
			g.start_tutorial(second)
			print("SUMS tutorial %d: %s" % [2 if second else 1, _sum(g.facility)])
	get_tree().quit()

func _say(f: Facility, s: int, tries: int, lay: int, all: int) -> void:
	var w := f.crawl
	var links := 0
	for c: Vector2i in w.bore:
		links += w.bore[c].size()
	var worst := 0.0
	for c: Vector2i in w.bore:
		worst = maxf(worst, w.distance(Crawlways.foot(c), w.nearest(Crawlways.foot(c)).position))
	var near := INF
	for i in w.hatches.size():
		for j in i:
			near = minf(near, f.path_distance(w.hatches[i].position, w.hatches[j].position))
	var n := {}
	for r in f.rooms:
		n[Facility.KIND_NAMES[r.kind]] = n.get(Facility.KIND_NAMES[r.kind], 0) + 1
	var far := 0.0
	for c in f.cells:
		far = maxf(far, f.path_distance(f.cell_pos(f.exit_cell), f.cell_pos(c)))
	var to := f.panels.map(func(p: Panel3D) -> int: return int(f.path_distance(f.cell_pos(f.exit_cell), p.global_position)))
	var least := INF
	for i in f.panels.size():
		for j in i:
			least = minf(least, f.panels[i].global_position.distance_to(f.panels[j].global_position))
	print("STAT %d tries %d layout %d build %d | cells %d rooms %d air %d tun %d doors %d | bore %d loops %d hatches %d apart %d worst %d joined %s | far %d lair %d panels %s apart %d spk %s" % [s, tries, lay, all, f.cells.size(), f.rooms.size(), f.airlocks.size(), f.tunnels.size(), f.blast_doors.size(), w.bore.size(), links / 2 - w.bore.size() + 1, w.hatches.size(), near, worst, w.ladders.all(func(l: CrawlHatch) -> bool: return w.distance(l.position, w.ladders[0].position) < INF), far, f.path_distance(f.cell_pos(f.exit_cell), f.cell_pos(f.lair)), to, least, f.boards.map(func(b: SecurityBoard) -> int: return b.speakers.size() + b.doors.size())])
	print("ROOMS ", n)

func _draw(f: Facility) -> void:
	for y in range(f.grid.position.y, f.grid.end.y):
		var line := ""
		for x in range(f.grid.position.x, f.grid.end.x):
			var c := Vector2i(x, y)
			var up := " "
			if f.room_of.has(c):
				up = "." if f.room_of[c] < 0 else "abcdefghijklmno"[f.kind_at(c)]
			if f.voids.has(c): up = "~"
			var i: int = f.crawl.hatches.find_custom(func(h: CrawlHatch) -> bool: return f.cell_of(h.position) == c)
			line += up + (str(i + 1) if i >= 0 else ("#" if f.crawl.bore.has(c) else " "))
		print(line)

func _sum(f: Facility) -> String:
	var open := []
	for c in f.cells:
		for d in Facility.DIRS:
			if f.is_open(c, c + d):
				open.append([c, d, f.is_door(c, c + d)])
	var plan := [f.cells, open, f.rooms.map(func(r: Facility.Room) -> Array: return [r.rect, r.kind, r.walk]), f.tunnels, f.taken.keys(), f.voids]
	var things := [f.panels.map(func(p: Panel3D) -> Array: return [p.global_position, p.puzzle, p.lone]), f.batteries.map(func(p: Node3D) -> Vector3: return p.global_position), f.speakers.map(func(p: Node3D) -> Vector3: return p.global_position), f.blast_doors.map(func(p: Node3D) -> Vector3: return p.global_position)]
	var bore := [f.crawl.bore, f.crawl.niches, f.crawl.hatches.map(func(h: Node3D) -> Vector3: return h.position)] if f.crawl else []
	var all := []
	for n: Node3D in f.find_children("*", "Node3D", true, false):
		if not f.rangings.any(func(r: Ranging) -> bool: return r.is_ancestor_of(n)):
			all.append([(n.global_position * 1000).round(), n.get_class()])
	return "plan %d things %d bore %d all %d (%d) cells %d" % [hash(plan), hash(things), hash(bore), hash(all), all.size(), f.cells.size()]
