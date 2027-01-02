extends RefCounted
## Eight players: room for all of them at the start of every map, and nobody like another.

static func run(t) -> void:
	await t.fresh()
	var g: Game = t.g
	var all := PackedInt32Array([1, 2, 3, 4, 5, 6, 7, 8])
	t.check(Game.MAX_PLAYERS == all.size() and Thief.SCALES.size() == all.size(), "eight can play, and there are eight to look at")
	var ok := true
	var stood := {}
	for go in 36:
		g._begin(600 + go, all, false, go % Levels.ALL.size())
		g.set_physics_process(false)
		g.monster.set_physics_process(false)
		await t.frames(1)
		var f := g.facility
		var space := g.get_world_3d().direct_space_state
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = CapsuleShape3D.new()
		q.shape.radius = 0.35
		q.shape.height = 1.7
		q.collision_mask = 1
		stood.clear()
		for p: Player in g.players.values():
			p.set_physics_process(false)
			stood[p.global_position.snapped(Vector3.ONE * 0.1)] = true
			q.transform = Transform3D(Basis(), p.global_position + Vector3.UP * 0.87)
			var hit := space.intersect_shape(q, 1)
			if not f.cells.has(f.cell_of(p.global_position)) or not hit.is_empty() or f.path_distance(p.global_position, f.cell_pos(f.exit_cell)) > 16.0:
				ok = false
				print("  map %d, player %d stands in %s" % [go, p.number, hit])
		ok = ok and stood.size() == 8
	t.check(ok, "36 maps, easy to hard: eight free places to begin from")
	var looks := {}
	for p: Player in g.players.values():
		if p != g.player:
			looks[p.thief.number] = true
			g.recap.colour(p.peer_id)
	t.check(looks.size() == 7, "seven others, all different")
	t.check(Profiles.hues.size() >= 8, "and colours enough on the map at the end")
	var gloves := {}
	for h: Array in Research.HANDS:
		gloves[h[2]] = true
	t.check(gloves.size() == 8, "and sleeves of their own")
	# Out in the snow nobody stands in anybody else
	var out: Array[Vector3] = []
	for p: Player in g.players.values():
		if p != g.player:
			p.escaped = true
			p.remove_from_play()
			out.append(p.thief.global_position)
	var gap := INF
	for i in out.size():
		for j in i:
			gap = minf(gap, out[i].distance_to(out[j]))
	t.check(gap > 0.8, "they wait outside with room between them (%.1f m)" % gap)
	g.to_menu()
