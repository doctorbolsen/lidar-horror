## The coolant bay, the generator, and what the hallways are dressed with.
static func run(t: Node) -> void:
	var clear := true
	var dark := true
	var tanks := 0
	var signs := 0
	var same := []
	for go in 8:
		await t.fresh()
		var f: Facility = t.g.facility
		t.g.monster.set_physics_process(false)
		t.g.player.set_physics_process(false)
		var space: PhysicsDirectSpaceState3D = f.get_world_3d().direct_space_state
		var me := CapsuleShape3D.new()
		me.radius = 0.4
		me.height = 1.7
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = me
		q.collision_mask = 1
		for c in f.cells: # every way through a hall, a coolant bay or the generator hall
			if f.kind_at(c) not in [-1, Facility.Kind.COOLANT, Facility.Kind.GENERATOR]:
				continue
			for n in f.ways(c):
				for step in 21:
					var p := f.cell_pos(c).lerp(f.cell_pos(n), step / 20.0)
					q.transform = Transform3D(Basis(), p + Vector3.UP * (f.floor_at(p) + 0.9))
					var hits := space.intersect_shape(q, 4).filter(func(h: Dictionary) -> bool: return not h.collider is BlastDoor)
					if not hits.is_empty():
						clear = false
						print("  blocked in ", f.kind_at(c), " at ", p, " by ", hits[0].collider)
						break
		for room in f.rooms:
			if room.kind == Facility.Kind.COOLANT:
				tanks += (room.rect.size.x - 1) * (room.rect.size.y - 1)
				var c := room.rect.position
				if f.has_ceiling(c):
					clear = false
					print("  the entity would crawl through the pipes")
		if f.lights_on or f.beacons.visible:
			dark = false
		signs += f.find_children("*", "MeshInstance3D", false, false).filter(func(m: MeshInstance3D) -> bool: return m.mesh is TextMesh).size()
	t.check(clear, "8 maps: the way is clear past the new plant")
	t.check(tanks >= 8 and dark, "every coolant bay has its tanks, and the building is dark (%d)" % tanks)
	t.check(signs > 60, "rooms are named beside their doors (%d signs)" % signs)
	for go in 2: # everything comes from the seed, whatever ran before
		seed(77)
		var f := Facility.new()
		t.add_child(f)
		f.build()
		same.append(hash(f.get_children().map(func(n: Node) -> Variant: return (n as Node3D).position if n is Node3D else null)))
		f.free()
		randf()
	t.check(same[0] == same[1], "the same seed dresses the building the same way")
	# The lidar feels the tanks, and the machine from the walkway
	await t.fresh()
	var f: Facility = t.g.facility
	var walk: Array[Vector2i] = f.generator_room().walk
	var p: Player = t.g.player
	p.set_physics_process(false)
	p.global_position = f.cell_pos(walk[2])
	p.look_at(f.cell_pos(walk[2]) * 2.0 - f.cell_pos(walk[1]))
	await t.frames(2)
	p.lidar.spread = 0.6
	for i in 800:
		p.lidar._fire()
	var at: Vector3 = f.get_tree().get_nodes_in_group("generator")[-1].global_position
	var on := Array(p.lidar.pos.slice(0, p.lidar.count)).filter(func(d: Vector3) -> bool: return Vector2(d.x - at.x, d.z - at.z).length() < 3.6).size()
	t.check(on > 300, "the lidar draws the machine (%d of 800 dots)" % on)
