## Leaving out what the camera cannot see: it never leaves out anything that is in
## plain view, and it only ever does so with things that stay where they are.
static func run(t: Node) -> void:
	var missed := 0
	var looks := 0
	var moved := 0
	var least := 1.0
	for go in 8:
		await t.fresh()
		var g: Game = t.g
		var f := g.facility
		var s := f.sight
		g.monster.set_physics_process(false)
		g.player.set_physics_process(false)
		var before := {}
		for n in s._things:
			if is_instance_valid(n) and not f.outside.is_ancestor_of(n) and not f.beacons.is_ancestor_of(n):
				before[n] = [n.global_transform, n is Light3D or n.visible] # lamps come and go with the view
		var strips := f.find_children("*", "AreaLight3D", true, false)
		t.check(not strips.is_empty() and strips.all(func(l: Node) -> bool: return s._things.has(l)), "the strips in the offices are only lit where they can be seen")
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
		f.burst_sprinklers()
		f.vent_smoke()
		for i in f.blast_doors.size():
			f.set_blast_door(i, i % 2 == 0)
		f.open_exit()
		await t.frames(240)
		for n: Variant in before:
			if not is_instance_valid(n) or n.global_transform != before[n][0] or (n is Light3D or n.visible) != before[n][1]:
				moved += 1
				if moved < 4:
					print("  changed: ", n.get_path() if is_instance_valid(n) else "one was removed")
	t.check(looks > 5000 and missed == 0, "whatever is in plain view is drawn (%d looks, %d missed)" % [looks, missed])
	t.check(moved == 0, "only things that stay put are ever left out (%d changed)" % moved)
	t.check(least > 0.2, "and a good deal is left out everywhere (at least %d%%)" % (least * 100.0))
