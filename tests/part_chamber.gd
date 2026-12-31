## The vault in the entity's chamber: one way in, wide enough, on every map; the entity
## can start in it and get out; the tracker can be taken from inside it.
static func run(t: Node) -> void:
	var sealed := true
	var clear := true
	var taken := true
	var sides := {}
	var q := PhysicsShapeQueryParameters3D.new()
	var me := CapsuleShape3D.new()
	me.radius = 0.4
	me.height = 1.7
	q.shape = me
	q.collision_mask = 1
	for go in 24:
		await t.fresh()
		var g: Game = t.g
		var f := g.facility
		g.monster.set_physics_process(false)
		g.player.set_physics_process(false)
		var front := f.lair + f.deck_way
		sides[[f.deck_way, f.breach - f.lair]] = true
		if f.ways(f.lair).size() != 1 or f.ways(f.lair)[0] != front or not f.is_door(f.lair, front) or f.blast_door_at(f.lair, front) or f.blast_doors.any(func(d: BlastDoor) -> bool: return f.lair in d.cells):
			sealed = false
			print("  wrong way into the vault")
		if f.path_distance(f.cell_pos(f.lair), f.cell_pos(f.exit_cell)) <= 0.0 or f.route(f.cell_pos(f.exit_cell), f.cell_pos(f.lair)).size() < 2:
			sealed = false
			print("  the vault is cut off")
		# Out of the vault, then all the way round it, and through every door of the room
		var space := g.get_world_3d().direct_space_state
		for c in f.cells:
			if f.kind_at(c) != Facility.Kind.CONTAINMENT:
				continue
			for n in f.ways(c):
				for step in 21:
					var p := f.cell_pos(c).lerp(f.cell_pos(n), step / 20.0)
					q.transform = Transform3D(Basis(), p + Vector3.UP * 0.88)
					var hits := space.intersect_shape(q, 4).filter(func(h: Dictionary) -> bool: return not h.collider is BlastDoor)
					if not hits.is_empty():
						clear = false
						print("  blocked at ", p - f.cell_pos(f.lair))
						break
		# Standing in the middle, and just inside the doorway
		for z: float in [0.0, 0.9]:
			g.player.global_position = f.cell_pos(f.lair) + Vector3(f.deck_way.x, 0, f.deck_way.y) * z
			g.player.look_at(Vector3(g.tracker.global_position.x, 0, g.tracker.global_position.z))
			await t.frames(1)
			if g.player.find_interactable() != g.tracker:
				taken = false
				print("  tracker out of reach")
	t.check(sealed, "24 maps: the vault has its one doorway, and never a blast door in it")
	t.check(clear, "the way out of it and round it is clear")
	t.check(taken, "the tracker can be taken from inside")
	t.check(sides.size() >= 6, "facing every way, patched on either side (%d of 8)" % sides.size())
	await _leaves(t)
	await _dots(t)
	var same := []
	for go in 2: # everything comes from the seed, whatever ran before
		seed(91)
		var f := Facility.new()
		t.add_child(f)
		f.build()
		var points := []
		for m: MeshInstance3D in f.find_children("*", "MeshInstance3D", true, false):
			if m.mesh is ArrayMesh and f.kind_at(f.cell_of(m.global_position)) == Facility.Kind.CONTAINMENT:
				points.append([m.global_transform, (m.mesh as ArrayMesh).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]])
		same.append(hash(points))
		f.free()
		randf()
	t.check(same[0] == same[1], "the same seed builds it the same way")

## It walks out by itself, on its feet through the doorway, touching nothing solid.
static func _leaves(t: Node) -> void:
	var out := true
	var touched := false
	for go in 4:
		await t.fresh()
		var g: Game = t.g
		var f := g.facility
		var m := g.monster
		g.player.set_physics_process(false)
		g.player.global_position = f.cell_pos(f.exit_cell)
		m.passive = true
		m.set_physics_process(false)
		var point := PhysicsPointQueryParameters3D.new()
		point.collision_mask = 1
		var left := false
		for i in 60 * 30:
			m.move_to(f.cell_pos(f.exit_cell), 4.0, 1.0 / 60.0)
			point.position = m.global_position + Vector3.UP * 0.6
			if not left and g.get_world_3d().direct_space_state.intersect_point(point, 1):
				touched = true
			await t.get_tree().physics_frame
			if f.kind_at(f.cell_of(m.global_position)) != Facility.Kind.CONTAINMENT:
				left = true
				break
		out = out and left
	t.check(out and not touched, "the entity finds its way out of it, through nothing solid")

## The lidar draws the wall, the frame inside it, both halves of the door, and the
## steel people; and from the deck it goes through the glass, as far as the vault.
static func _dots(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var f := g.facility
	g.monster.set_physics_process(false)
	g.monster.global_position = f.cell_pos(f.exit_cell)
	g.player.set_physics_process(false)
	var out := Vector3(f.deck_way.x, 0, f.deck_way.y)
	var at := Transform3D(Basis(Vector3.UP.cross(out), Vector3.UP, out), f.cell_pos(f.lair))
	var lidar := g.player.lidar
	var on := [0, 0, 0, 0, 0, 0]
	for look: Array in [[Vector3(0, 0, 4.9), Vector3.ZERO], [Vector3(0, 0, 4.4), Vector3(2.7, 0, 3.0)], [Vector3(0, 0, 4.4), Vector3(-2.7, 0, 3.0)], [Vector3(0, 0, 3.0), Vector3(-1.45, 0, 5.2)], [Vector3(0, 0, 3.0), Vector3(1.45, 0, 5.2)], [Vector3(0, 0, 8.4), Vector3.ZERO]]:
		g.player.global_position = at * look[0]
		g.player.look_at(at * look[1])
		await t.frames(1)
		lidar.count = 0
		lidar.next = 0
		lidar.spread = 0.7
		for i in 1500:
			lidar._fire()
		for d in lidar.pos.slice(0, lidar.count):
			var p := at.affine_inverse() * d
			if look[0].z > 6.0:
				on[5] += int(p.z < 3.6)
			elif absf(p.x) < 1.7 and p.z > 2.2 and p.z < 2.55:
				on[0] += 1
			elif absf(p.x) < 1.3 and p.z < -0.8 and p.z > -1.6:
				on[1] += 1
			elif absf(p.x) > 1.75 and absf(p.x) < 3.5 and p.z > 2.65 and p.z < 3.6 and p.y > 0.3 and p.y < 2.65:
				on[2 if p.x > 0.0 else 3] += 1
			elif absf(absf(p.x) - 1.43) < 0.4 and absf(p.z - Chamber.RANGE) < 0.3 and p.y > 0.1 and p.y < 2.0:
				on[4] += 1
	t.check(on[0] > 200 and on[1] > 40 and mini(on[2], on[3]) > 150 and on[4] > 100, "the lidar draws the wall, the frame, both halves of the door and the targets (%s)" % [on.slice(0, 5)])
	t.check(on[5] > 150, "and goes through the deck's glass (%d)" % on[5])
