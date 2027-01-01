extends RefCounted
## Being caught, in many places and every way: your eyes stay inside the room, you are
## thrown down fast, its face comes to yours shut, and afterwards all is as it was.

static func run(t: Node) -> void:
	var k := Tuning.KILL_SLAM
	t.check(k < 0.35, "down in %.2f s" % k)
	for slow: bool in [false, true]:
		t.check(KillScene.there(slow) > k + 0.2 and KillScene.strike(slow) + Tuning.KILL_CUT < Tuning.KILL_TIME - 0.5, "room for each part of it (%.2f, %.2f s)" % [KillScene.there(slow), KillScene.strike(slow)])
	await t.fresh()
	var g: Game = t.g
	var f := g.facility
	var p := g.player
	var m := g.monster
	var space := p.get_world_3d().direct_space_state
	p.set_physics_process(false)
	m.set_physics_process(false)
	g.god = true
	# Every kind of place, up against a wall as well as in the middle
	var dice := RandomNumberGenerator.new()
	dice.seed = 4
	var ball := SphereShape3D.new()
	ball.radius = 0.06
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.collision_mask = 1
	var worst := {low = 9.0, inside = 0, wide = 0.0, far = 0.0, look = 1.0, bloom = 0.0, off = 0.0}
	var ways := {}
	var tries := 0
	var tunnels: Array = f.tunnels.keys()
	while tries < 60:
		var c: Vector2i = tunnels[tries % tunnels.size()] if tries < 6 and not tunnels.is_empty() else f.cells[dice.randi() % f.cells.size()]
		var at := f.cell_pos(c) + Vector3(dice.randf_range(-1.6, 1.6), 0, dice.randf_range(-1.6, 1.6)) * (0.1 if tries < 6 else 1.0)
		var body := CapsuleShape3D.new()
		body.radius = 0.35
		body.height = 1.7
		var stand := PhysicsShapeQueryParameters3D.new()
		stand.shape = body
		stand.collision_mask = 1
		stand.transform.origin = at + Vector3.UP * 0.95
		if not space.intersect_shape(stand, 1).is_empty():
			continue # nobody could stand there
		tries += 1
		p.global_position = at
		p.rotation.y = dice.randf() * TAU
		var side := Vector3.FORWARD.rotated(Vector3.UP, dice.randf() * TAU)
		m.global_position = at + side * 1.2
		m._was = m.global_position
		g.hunted = 9.0 if tries % 2 else 0.0
		g.catch_player(p)
		ways[g.kill_way] = true
		var last := p.cam.global_position
		while g.kill_clock >= 0.0 and not KillScene.black(g.kill_clock, g.kill_slow):
			m._animate(1.0 / 60.0)
			await t.get_tree().process_frame
			if g.kill_clock < 0.0:
				break
			var eye := p.cam.global_position
			worst.low = minf(worst.low, eye.y)
			worst.wide = maxf(worst.wide, eye.distance_to(last))
			last = eye
			q.transform.origin = eye
			if not space.intersect_shape(q, 1).is_empty():
				worst.inside += 1
				print("  in %s, at %.2f s, %s from %s, way %d" % [space.intersect_shape(q, 1)[0].collider, g.kill_clock, eye, at, g.kill_way])
			if g.kill_clock > KillScene.there(g.kill_slow) + 0.05 and g.kill_clock < KillScene.strike(g.kill_slow) - 0.04:
				worst.far = maxf(worst.far, eye.distance_to(m.body.face()))
				worst.look = minf(worst.look, (-p.cam.global_basis.z).dot(eye.direction_to(m.body.face())))
				worst.bloom = maxf(worst.bloom, m.body.bloom)
		g.kill_clock = Tuning.KILL_TIME - 0.001
		await t.frames(2)
		m.state = Monster.S.WANDER
		m._animate(1.0 / 60.0)
		worst.off = maxf(worst.off, p.cam.position.distance_to(Vector3(0, 1.6, 0)))
	t.check(worst.low >= 0.08, "never under the floor (%.2f m)" % worst.low)
	t.check(worst.inside == 0, "nor inside a wall or anything else (%d frames)" % worst.inside)
	t.check(worst.wide < 0.5, "and no jump on the way (%.2f m in a frame)" % worst.wide)
	t.check(worst.far < 0.6 and worst.look > 0.85 and worst.bloom == 0.0, "its face over yours, shut (%.2f m, %.2f)" % [worst.far, worst.look])
	t.check(ways.size() == 3, "in three ways")
	t.check(worst.off < 0.01 and g.kill_clock < 0.0 and not p.busy and not is_instance_valid(g.kill_lamp), "and lets you go again, on your feet")
	m.body.walk(0.0, 1.0 / 60.0, false, false)
	t.check(m.body.kill < 0.0 and m.body.bloom == 0.0 and m.body.kill_at == Vector3.INF, "and has let go of its pose")
	p.global_position = f.cell_pos(f.exit_cell) # the last place may have been the echo test chamber
	await t.until(func() -> bool: return g.held_breath == 0.0 and g.stillness == 0.0, 3.0)
	t.check(g.held_breath == 0.0 and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("World")) > -1.0, "the world can be heard again")
	# The light: it goes out once, and no more than that
	m.set_physics_process(true)
	m.global_position = p.global_position + Vector3(0, 0, -1.2)
	g.hunted = 0.0
	g.catch_player(p)
	var falls := 0
	var falling := false
	var was := 0.0
	while g.kill_clock >= 0.0 and not KillScene.black(g.kill_clock, g.kill_slow):
		await t.get_tree().process_frame
		var now := g.kill_lamp.light_energy
		if now < was - 0.001 and not falling:
			falls += 1
			falling = true
		elif now > was + 0.001:
			falling = false
		was = now
	t.check(falls <= 2, "no flicker (%d)" % falls)
	g.god = false
