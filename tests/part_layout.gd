extends RefCounted
## Two offices, and a panel or two that no speaker can help with.

static func run(t: Node) -> void:
	var ok := true
	var nearest := INF
	var most := 0
	var fives := 0
	for go in 40:
		await t.fresh()
		var f: Facility = t.g.facility
		var lone := f.panels.filter(func(p: Panel3D) -> bool: return p.lone)
		var want := 2 if f.panels.size() == 5 else 1
		fives += want - 1
		if f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.SECURITY).size() != 2 or f.boards.size() != 2 or lone.size() != want:
			ok = false
			print("  offices %d, lone panels %d of %d" % [f.boards.size(), lone.size(), f.panels.size()])
		for p in f.panels:
			var here := f.cell_pos(f.cell_of(p.global_position))
			for s in f.speakers:
				var d := f.path_distance(here, f.cell_pos(f.cell_of(s.global_position)))
				if p.lone:
					nearest = minf(nearest, d)
			var beside := f.speakers.any(func(s: Speaker) -> bool: return s.near_panel and f.cell_of(s.global_position) == f.cell_of(p.global_position))
			if beside == p.lone:
				ok = false
				print("  a speaker where there should be none, or the other way round")
		var wired := []
		var doors := []
		for b in f.boards:
			most = maxi(most, b.speakers.size() + b.doors.size())
			wired.append_array(b.speakers)
			doors.append_array(b.doors)
			if b.speakers.size() < 2 or b.speakers.size() > 3 or b.doors.size() != Tuning.BLAST_DOORS / 2:
				ok = false
				print("  board with %d speakers and %d doors" % [b.speakers.size(), b.doors.size()])
		if wired.size() != f.speakers.size() or not f.speakers.all(func(s: Speaker) -> bool: return wired.has(s)) or doors.size() != Tuning.BLAST_DOORS:
			ok = false
			print("  something is not wired to a board")
	t.check(ok, "40 maps: 2 offices share every speaker and door; 1 lone panel, or 2 of 5 (%d times)" % fives)
	t.check(nearest >= Tuning.LONE_PATH, "no speaker within %d m of a lone panel (%d m at the closest)" % [Tuning.LONE_PATH, nearest])
	t.check(most <= 9, "a board never needs more than the 9 number keys (%d)" % most)
	# The entity cannot do that one for you
	var g: Game = t.g
	var f := g.facility
	var m := g.monster
	m.set_physics_process(false)
	var left := g.panels_left
	for p in f.panels:
		m.global_position = f.cell_pos(f.cell_of(p.global_position))
		m._smash_nearby_panels()
	t.check(f.panels.all(func(p: Panel3D) -> bool: return p.dead != p.lone) and g.panels_left < left and not g.escaping, "it smashes the others, but never a lone one")
	for p in f.panels:
		if p.lone:
			g.report_hack(p.index, true)
	t.check(g.escaping, "hacking it lifts the lockdown")
