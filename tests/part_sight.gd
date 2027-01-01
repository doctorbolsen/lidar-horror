## Leaving out what the camera cannot see: it never leaves out anything that is in
## plain view, and it only ever does so with things that stay where they are.
static func run(t: Node) -> void:
	var missed := 0
	var looks := 0
	var moved := 0
	var least := 1.0
	var unwatched := 0
	var touched := 0
	var dots := [0, 0, 0] # in plain view, of those not drawn, and lots of them left out
	for go in 8:
		await t.fresh()
		var g: Game = t.g
		var f := g.facility
		var s := f.sight
		g.monster.set_physics_process(false)
		g.player.set_physics_process(false)
		var before := {}
		for k in s._things.size():
			var n := s._things[k]
			if is_instance_valid(n) and s._layers[k] != Sight.FIXTURE and not f.outside.is_ancestor_of(n) and not f.beacons.is_ancestor_of(n) and not n.is_in_group("rain_warming"):
				before[n] = [n.global_transform, n is Light3D or n.visible] # lamps come and go with the view
		var strips := f.find_children("*", "AreaLight3D", true, false)
		t.check(not strips.is_empty() and strips.all(func(l: Node) -> bool: return s._things.has(l)), "the strips in the offices are only lit where they can be seen")
		for n: Node3D in f.blast_doors + f.panels + f.speakers + f.boards + f.batteries:
			var mine := range(s._things.size()).filter(func(k: int) -> bool: return is_instance_valid(s._things[k]) and n.is_ancestor_of(s._things[k]))
			if mine.is_empty() or mine.any(func(k: int) -> bool: return s._layers[k] != Sight.FIXTURE) or not s._near[Sight._id(f.cell_of(n.global_position))].has(mine[0]):
				unwatched += 1
		var space := f.get_world_3d().direct_space_state
		for i in 25:
			var c := f.random_cell()
			var from := f.cell_pos(c) + Vector3(randf_range(-1.5, 1.5), 1.6, randf_range(-1.5, 1.5))
			g.player.cam.global_position = from
			s.again()
			if s.everything: # over a pit, or the like
				continue
			least = minf(least, float(s._views.count(0)) / s._views.size())
			for ray in 80:
				var way := Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU)
				var q := PhysicsRayQueryParameters3D.create(from, from + way * 100.0, 1)
				q.hit_from_inside = false
				var hit := space.intersect_ray(q)
				if hit:
					looks += 1
					var p: Vector3 = hit.position - way * 0.25 # not inside the wall it met
					if floori(p.z / Facility.CELL) > f.exit_cell.y: # past the hatch it goes by whether that is in view
						continue
					if not s.seen.has(Sight._id(Vector2i(floori(p.x / Facility.CELL), floori(p.z / Facility.CELL)))):
						missed += 1
						if missed < 4:
							print("  from %s cannot see %s" % [from, p])
		_dots(t, dots)
		f.rain(go)
		f.vent_smoke()
		for i in f.blast_doors.size():
			f.set_blast_door(i, i % 2 == 0)
		f.open_exit()
		for p in f.panels: # what their own scripts do with their meshes stays as they want it
			p.cooldown = 9.0
		g.player.cam.global_position = f.cell_pos(f.exit_cell) + Vector3.UP * 1.6
		s.again()
		await t.frames(240)
		for p in f.panels:
			touched += 0 if p.count.visible and p.find_children("*", "MeshInstance3D", true, false).all(func(m: MeshInstance3D) -> bool: return m.visible and m.layers == 1 and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON) else 1
		for n: Variant in before:
			if not is_instance_valid(n) or n.global_transform != before[n][0] or (n is Light3D or n.visible) != before[n][1]:
				moved += 1
				if moved < 4:
					print("  changed: ", n.get_path() if is_instance_valid(n) else "one was removed")
	t.check(looks > 5000 and missed == 0, "whatever is in plain view is drawn (%d looks, %d missed)" % [looks, missed])
	t.check(moved == 0, "only things that stay put are ever left out (%d changed)" % moved)
	t.check(least > 0.2, "and a good deal is left out everywhere (at least %d%%)" % (least * 100.0))
	t.check(unwatched == 0 and touched == 0, "doors, panels, speakers, boards and batteries behind walls are left out too, and their own settings stay (%d, %d)" % [unwatched, touched])
	t.check(dots[0] > 3000 and dots[1] == 0, "every lidar dot in plain view is drawn (%d, %d missed)" % [dots[0], dots[1]])
	t.check(dots[2] > 1000, "and many that are behind walls are not (%d lots)" % dots[2])

## Scan from all over, more than there is room for, with some lost and some scrambled on
## the way. Then look from elsewhere.
static func _dots(t: Node, sums: Array) -> void:
	var g: Game = t.g
	var f := g.facility
	var l := g.player.lidar
	l.spread = 0.75
	f.sight.set_process(false)
	g.player.cam.position = Vector3(0, 1.6, 0)
	for i in 130:
		g.player.global_position = f.cell_pos(f.random_cell()) if i % 20 else f.cell_pos(f.exit_cell) + Vector3(0, 0, randf() * 8.0)
		g.player.rotation.y = randf() * TAU
		g.player.cam.rotation.x = randf_range(-1.0, 1.0)
		for n in 400:
			l._fire()
		if i % 30 == 0:
			l.corrupt(Tuning.LIDAR_CORRUPT_DOTS)
		if i % 7 == 0:
			l._run_glitches(0.3)
	l._run_glitches(2.0)
	var space := f.get_world_3d().direct_space_state
	for i in 25:
		var from := f.cell_pos(f.random_cell()) + Vector3(randf_range(-1.5, 1.5), 1.6, randf_range(-1.5, 1.5))
		g.player.cam.global_position = from
		f.sight.again()
		l.mm._process(0.0)
		sums[2] += l.mm._lots.filter(func(m: Node3D) -> bool: return not m.visible).size()
		for k in range(randi() % 60, l.count, 60):
			if l.pos[k].y <= Lidar.GONE:
				continue
			var q := PhysicsRayQueryParameters3D.create(from, l.pos[k] + (from - l.pos[k]).normalized() * 0.03, 1)
			if space.intersect_ray(q):
				continue
			sums[0] += 1
			var lot := l.mm._lots[k / DotCloud.EACH]
			if not lot.visible or not lot.custom_aabb.has_point(l.pos[k]) or lot.multimesh.visible_instance_count <= k % DotCloud.EACH:
				sums[1] += 1
				if sums[1] < 4:
					print("  not drawn: dot %d at %s from %s" % [k, l.pos[k], from])
	f.sight.set_process(true)
