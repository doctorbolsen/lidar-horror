extends RefCounted
## Every valuable where it lies, lit and by lidar in the dark; what you carry, on the steel;
## and the sheet about them at the end.

static func run(t: Node) -> void:
	seed(5)
	var g: Game = t.g
	if "screen" in t.out: # only that
		_begin(g, 101)
		g.monster.set_physics_process(false)
		g.player.set_physics_process(false)
		await _screen(t)
		return
	var seen := {}
	for map_seed in [9, 12, 21, 33, 40, 52]:
		_begin(g, map_seed)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		g.tips.close()
		g.events.timer = 1e9
		g.monster.set_physics_process(false)
		g.monster.global_position = g.facility.cell_pos(g.facility.exit_cell)
		g.player.set_process_unhandled_input(false)
		g.player.set_physics_process(false)
		await t.wait(0.3)
		for id: String in g.loot.lying:
			var at_home: bool = Crawlways.inside(g.loot.lying[id].global_position) if id == "pda" else g.facility.kind_at(g.facility.cell_of(g.loot.lying[id].global_position)) == Loot.ITEMS[id].home
			if seen.has(id) or not at_home and map_seed != 52:
				continue
			seen[id] = true
			await _look(t, g.loot.lying[id], id)
	# The other way for the coolant to hang, and the screen in the lidar test room
	_begin(g, 101)
	g.monster.set_physics_process(false)
	g.player.set_physics_process(false)
	for id: String in ["coolant", "blueprints"]:
		await _look(t, g.loot.lying[id], id + "_2")
	await _screen(t)
	# The steel, and the end
	_begin(g, 9)
	g.events.timer = 1e9
	g.tips.close()
	g.monster.set_physics_process(false)
	g.player.set_physics_process(false)
	var ids := g.loot.lying.keys()
	for i in ids.size():
		if i == 1 or i == 4 or i == ids.size() - 1:
			await t.wait(0.3)
			await t.snap("steel_%d" % i)
		g.loot._taken(ids[i], 1)
	g.message_left = 0.0
	await t.wait(0.3)
	await t.snap("steel_all")
	for many: int in [2, 6]:
		_begin(g, 9)
		g.monster.set_physics_process(false)
		g.player.set_physics_process(false)
		for id: String in g.loot.lying.keys().slice(0, many):
			var v: Valuable = g.loot.lying[id]
			_stand(g, v)
			await t.wait(0.1)
			t.scan(1500)
			g.run_time += 20.0
			g.loot._taken(id, 1)
		g.escaping = true
		g.player.global_position = g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, 2.5 + Tuning.WAY_OUT)
		g._player_out.rpc()
		await t.wait(0.5)
		g.recap.clock = 60.0
		if not g.recap.visible:
			g.recap.flip()
		g.recap.age = 60.0
		await t.wait(0.5)
		await t.snap("recap_%d" % many)

static func _begin(g: Game, map_seed: int) -> void:
	g._begin(map_seed, PackedInt32Array([1]), false, Levels.MEDIUM, {mode = Game.Mode.CONTRACTED, goals = {valuables = {any = 9}, contract = {}, challenge = {}}})

static func _stand(g: Game, v: Valuable, far := 1.25) -> void:
	var at := v.global_position
	var low := Crawlways.inside(at)
	var space := g.get_world_3d().direct_space_state
	var best := Vector3.INF
	var most := -INF
	for i in 24:
		var way := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 24)
		var p := Vector3(at.x, Crawlways.FLOOR if low else 0.0, at.z) + way * (0.8 if low else far)
		var eye := p + Vector3.UP * (0.6 if low else 1.6)
		if low and not g.facility.crawl.bore.has(g.facility.cell_of(p)) or not low and not g.facility.room_of.has(g.facility.cell_of(p)):
			continue
		if not space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, at, 1)).is_empty() or not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, eye, 1)).is_empty():
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 0.25
		q.shape = ball
		q.transform.origin = eye
		q.collision_mask = 1
		var good := way.dot(v.global_basis.z) - (5.0 if not space.intersect_shape(q, 1).is_empty() else 0.0)
		if good > most:
			most = good
			best = p
	g.player.global_position = best if best != Vector3.INF else Vector3(at.x, 0, at.z) + v.global_basis.z * 0.8
	g.player.cam.position.y = 0.6 if low else 1.6
	g.player.look_at(Vector3(at.x, g.player.global_position.y, at.z))
	g.player.cam.look_at(at)

static func _look(t: Node, v: Valuable, id: String) -> void:
	var g: Game = t.g
	_stand(g, v)
	g.message_left = 0.0
	g.god = true
	g._cheat_key(KEY_F2)
	await t.wait(0.3)
	await t.snap(id + "_lit")
	g.hud.visible = false
	g.set_process(false) # or it sees to the field of view
	g.player.set_process(false)
	g.player.cam.fov = 26.0
	await t.snap(id + "_near")
	g.set_process(true)
	g._cheat_key(KEY_F2)
	g.god = false
	g.hud.visible = true
	g.player.cam.fov = 75.0
	await t.wait(0.3)
	g.player.lidar.spread = 0.45
	t.scan(1400)
	await t.snap(id + "_dots")
	g.set_process(false)
	g.player.cam.fov = 30.0
	await t.snap(id + "_dots_near")
	g.set_process(true)
	g.player.lidar.load_dots(PackedVector3Array())

static func _screen(t: Node) -> void:
	var g: Game = t.g
	for id: String in ["blueprints", "documents", "blood"]:
		_stand(g, g.loot.lying[id])
		await t.wait(0.1)
		g.player.lidar.spread = 0.7
		t.scan(5000)
	var r: Ranging = g.facility.rangings[0]
	g.player.cam.position.y = 1.6
	g.player.lidar.beam.visible = false
	g.player.lidar.mm.visible_instance_count = 0 # out of the way; the screen has its own
	g.player.global_position = r.to_global(Vector3(0, 0, 2.0)) * Vector3(1, 0, 1)
	g.request_dock(true)
	await t.stand(r.to_global(Vector3(-0.1, 0, 1.9)) * Vector3(1, 0, 1), r.to_global(Vector3(0, 0, -4)) * Vector3(1, 0, 1))
	g.player.cam.rotation = Vector3(-0.1, 0, 0)
	await t.wait(6.0)
	print("on the screen: ", r.shown, ", amber: ", g.record.amber.size())
	await t.snap("screen")
	r.view.get_texture().get_image().save_png(t.out.path_join("raw.png"))
