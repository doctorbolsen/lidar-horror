extends RefCounted
## The lidar test room: it is on every map, the lidar goes in and comes out again,
## and the screen shows what it has kept.

static func run(t: Node) -> void:
	await _rooms(t)
	await _docking(t)
	await _changes(t)
	await _radar(t)
	await _ends(t)
	_shared(t)
	await _without(t)

static func _rooms(t: Node) -> void:
	var ok := true
	var nearest := INF
	var blank := 0
	var rooms := 0
	var turns := {}
	for go in 42:
		if t.g:
			t.g.level = go % Levels.ALL.size()
		await t.fresh()
		var g: Game = t.g
		var f := g.facility
		g.monster.set_physics_process(false)
		g.player.set_physics_process(false)
		var cells := f.cells.filter(func(c: Vector2i) -> bool: return f.kind_at(c) == Facility.Kind.RANGING)
		if cells.size() != 6 * g.rules.tests or f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.RANGING).size() != g.rules.tests or f.rangings.size() != g.rules.tests:
			ok = false
			print("  %d cells" % cells.size())
			continue
		for r in f.rangings:
			rooms += 1
			turns[roundi(rad_to_deg(r.rotation.y))] = true
			var start := f.cell_pos(f.exit_cell)
			nearest = minf(nearest, f.path_distance(start, r.to_global(Vector3(-2, 0, -2))))
			# Nothing opens in the wall behind the screen
			var d := Vector2i(roundi(-r.global_basis.z.x), roundi(-r.global_basis.z.z))
			var front := [f.cell_of(r.to_global(Vector3(-2, 0, -2))), f.cell_of(r.to_global(Vector3(2, 0, -2)))]
			if front.all(func(c: Vector2i) -> bool: return cells.has(c) and f.wall_dirs(c).has(d)):
				blank += 1
			var space := g.get_world_3d().direct_space_state
			var me := CapsuleShape3D.new()
			me.radius = 0.35
			me.height = 1.7
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = me
			q.collision_mask = 1
			for c: Vector2i in cells:
				if f.path_cells(start, f.cell_pos(c)).is_empty():
					ok = false
					print("  cut off")
				for n in f.ways(c):
					for step in 21:
						q.transform = Transform3D(Basis(), f.cell_pos(c).lerp(f.cell_pos(n), step / 20.0) + Vector3.UP * 0.87)
						var hits := space.intersect_shape(q, 2).filter(func(h: Dictionary) -> bool: return not h.collider is BlastDoor)
						if not hits.is_empty():
							ok = false
							print("  blocked at ", r.to_local(q.transform.origin), " by ", hits[0].collider)
							break
		if f.panels.any(func(p: Panel3D) -> bool: return cells.has(f.cell_of(p.global_position))):
			ok = false
			print("  a panel in there")
	t.g.level = Levels.MEDIUM
	t.check(ok, "42 maps, easy to hard: the lidar test rooms they should have, reachable, with nothing in the way")
	t.check(blank == rooms, "always a blank wall for the screen (%d)" % blank)
	t.check(nearest >= 24.0, "never close to the exit (%d m at the nearest)" % nearest)
	t.check(turns.size() == 4, "and it faces every way")
	seed(77) # the same map twice
	var a := []
	for i in 2:
		t.g._begin(4242, PackedInt32Array([1]), false)
		a.append([t.g.facility.ranging.global_transform, t.g.facility.get_child_count(), t.g.facility.cells, t.g.facility.batteries.map(func(b: Battery) -> Vector3: return b.position)])
	t.check(a[0] == a[1], "the same seed gives the same room")

## Stand at the cradle, facing it, in a fresh run.
static func _enter(t: Node) -> void:
	await t.fresh()
	t.g.monster.set_physics_process(false)
	t.g.monster.global_position = t.g.facility.cell_pos(t.g.facility.exit_cell)
	await _stand(t)

static func _stand(t: Node) -> void:
	var r: Ranging = t.g.facility.ranging
	await t.face(r.cradle, r.to_global(Vector3(0, 0, 2.2)) * Vector3(1, 0, 1))

static func _scan(t: Node, n: int) -> void:
	t.g.player.lidar.spread = 0.75
	for i in n:
		t.g.player.lidar._fire()

static func _docking(t: Node) -> void:
	await _enter(t)
	var g: Game = t.g
	var r := g.facility.ranging
	var p := g.player
	_scan(t, 900)
	var had := p.lidar.count
	t.check(p.find_interactable() == r.cradle and r.cradle.prompt() == "[E] DOCK LIDAR", "the cradle offers to take it")
	p.lidar.charge = 0.2
	p.lidar.heat = 0.9
	var heard := []
	var on_noise := func(at: Vector3, radius: float, _b: bool) -> void: heard.append([at, radius])
	NoiseBus.noise_made.connect(on_noise)
	t.press(KEY_E)
	await t.frames(3)
	t.check(g.dock_holder == p.peer_id and r.on and r._unit.visible, "E puts it in")
	t.check(p.tool == Player.Tool.RADAR and not p.has_lidar(), "and out of your hands")
	t.check(r.shown == had and had > 800 and r._dots.mesh.surface_get_array_len(0) == had, "the screen has all %d dots" % had)
	t.check(r.cradle.prompt() == "[E] TAKE LIDAR", "it offers to give it back")
	t.press(KEY_1)
	t.check(p.tool == Player.Tool.RADAR, "1 does nothing without it")
	var seen := {}
	for i in 4:
		t.press(KEY_Q)
		seen[p.tool] = true
	t.check(seen.keys().size() == 2 and not seen.has(Player.Tool.LIDAR), "Q skips it")
	Input.action_press("use_tool")
	await t.frames(60)
	Input.action_release("use_tool")
	t.check(p.lidar.count == had, "nothing is scanned with it in there")
	await t.frames(60 * 7)
	t.check(r.fan == 1.0 and r.drop == 1.0 and r.lamp == 1.0 and r.progress() == 1.0, "fan, screen, lamp and dots, within 9 seconds")
	t.check(p.lidar.charge > 0.40 and p.lidar.charge < 0.55 and p.lidar.heat == 0.0, "it charges slowly (%.2f) and cools" % p.lidar.charge)
	var rung := heard.filter(func(h: Array) -> bool: return h[1] == Tuning.NOISE_PROJECTOR and h[0] == r.global_position).size()
	t.check(rung in [2, 3], "the entity can hear it (%d times)" % rung)
	t.check(r._whir.playing and r.is_in_group("radar_contact") and r._light.visible, "it whirs, shines and shows on the radar")
	heard.clear()
	g.unseen = true
	await t.frames(60 * 4)
	g.unseen = false
	t.check(not heard.any(func(h: Array) -> bool: return h[1] == Tuning.NOISE_PROJECTOR), "but not while you are unseen")
	# Everything it has is in the picture, at any moment of the show
	var inside := true
	var points := p.lidar.kept()
	for s: float in [0.0, 4.0, 8.9, 22.0, 24.0, 27.0, 31.0, 35.0, 39.0]: # but for the closer look in between
		r.aim(s)
		var half := tan(deg_to_rad(r.cam.fov / 2))
		for q in points:
			if q.z > Facility.GH * Facility.CELL + 1.0:
				continue # out through the hatch
			var v := q * Vector3(1, 0.7, 1) * r.cam.transform
			inside = inside and absf(v.y) < -v.z * half and absf(v.x) < -v.z * half * Ranging.PIXELS.x / Ranging.PIXELS.y
	t.check(inside, "and the picture is always framed to hold them")
	# Walk away
	p.global_position = g.facility.cell_pos(g.facility.exit_cell)
	await t.frames(30)
	t.check(not p.has_lidar() and r.on and g.hud.gauges.shown != Player.Tool.LIDAR, "you can walk off without it")
	await _stand(t)
	t.press(KEY_E)
	await t.frames(3)
	t.check(g.dock_holder == 0 and not r.on and p.has_lidar() and p.tool == Player.Tool.LIDAR and not r._unit.visible, "E takes it back, into your hands")
	t.check(not r.is_in_group("radar_contact"), "and the radar forgets it")
	heard.clear()
	await t.frames(60 * 6)
	t.check(r.fan == 0.0 and r.drop == 0.0 and r.lamp == 0.0 and not r._whir.playing and not r._light.visible and not r._beam.visible, "everything runs down")
	t.check(not heard.any(func(h: Array) -> bool: return h[1] == Tuning.NOISE_PROJECTOR), "and is quiet")
	_scan(t, 50)
	t.check(p.lidar.count == had + 50, "and it scans again")
	# In and out at once, in the middle of everything
	for i in 5:
		g.request_dock(true)
		await t.frames(17 + i * 40)
		g.request_dock(false)
		await t.frames(9)
	await t.frames(60 * 7)
	t.check(g.dock_holder == 0 and r.fan == 0.0 and r.lamp == 0.0 and r.drop == 0.0, "in and out in a hurry leaves nothing running")
	NoiseBus.noise_made.disconnect(on_noise)

## Dots lost while it is docked, and a full memory that has gone round.
static func _changes(t: Node) -> void:
	await _enter(t)
	var g: Game = t.g
	var r := g.facility.ranging
	var p := g.player
	g.request_dock(true)
	await t.frames(2)
	t.check(r.on and r.shown == 0, "with nothing scanned the map is empty")
	await t.frames(300)
	g.request_dock(false)
	await t.frames(2)
	_scan(t, 600)
	g.request_dock(true)
	await t.frames(2)
	p.lidar.forget(AABB(p.global_position - Vector3(3, 1, 3), Vector3(6, 5, 6)))
	await t.frames(3)
	var good := Array(p.lidar.pos.slice(0, p.lidar.count)).filter(func(q: Vector3) -> bool: return q.y > -45.0).size()
	t.check(good < 600 and r.shown == good, "dots that are forgotten go from the screen as well (%d left)" % good)
	g._gear_fault("noise")
	await t.frames(90)
	good = p.lidar.kept().size()
	t.check(r.shown == good, "so do the ones a fault loses (%d left)" % good)
	g.request_dock(false)
	await t.frames(2)
	for i in Tuning.LIDAR_MAX_DOTS + 500:
		p.lidar.add_dot(Vector3(i % 97, 1.0, i % 89))
	p.lidar.add_dot(Vector3(5, 2, 5))
	g.request_dock(true)
	await t.frames(2)
	t.check(r.shown == Tuning.LIDAR_MAX_DOTS and p.lidar.kept()[-1] == Vector3(5, 2, 5), "a full lidar shows its newest %d" % r.shown)
	# Frost, and a panel opened meanwhile
	p._ice[Player.Tool.LIDAR] = 1.0
	await t.frames(20)
	t.check(p.frost(p.tool) == 0.0 and p.smacking == 0.0, "ice on it stays with it")
	g.request_dock(false)
	await t.frames(3)
	t.check(p.frost(Player.Tool.LIDAR) == 1.0, "and is still there when you take it")

## The stand beside the cradle: the radar sweeps by itself, into the same picture.
static func _radar(t: Node) -> void:
	await _enter(t)
	var g: Game = t.g
	var r := g.facility.ranging
	var p := g.player
	var m := g.monster
	var at := r.to_global(Vector3(0, 0, 2.2)) * Vector3(1, 0, 1)
	var spots := g.facility.cells.filter(func(c: Vector2i) -> bool: # within reach, and not where the hand starts
		var to := g.facility.cell_pos(c) - r.global_position
		return to.length() > 12.0 and to.length() < 28.0 and absf(to.x) > 8.0)
	m.global_position = g.facility.cell_pos(spots.pick_random())
	_scan(t, 400)
	var had := p.lidar.kept().size()
	await t.face(r.stand, at)
	t.check(p.find_interactable() == r.stand and r.stand.prompt() == "[E] DOCK RADAR", "look at the stand, and it offers to take the radar")
	await t.face(r.cradle, at)
	t.check(p.find_interactable() == r.cradle and r.cradle.prompt() == "[E] DOCK LIDAR", "look at the cradle, and it is the lidar")
	# The radar alone
	await t.face(r.stand, at)
	p.select(Player.Tool.RADAR)
	p.radar.battery = 0.5
	t.press(KEY_E)
	await t.frames(3)
	t.check(g.radar_holder == p.peer_id and g.dock_holder == 0 and r.radar_in and r.on and r._scope.visible and not r._unit.visible, "E puts it in, and the projector starts for it alone")
	t.check(p.tool == Player.Tool.FLASH and not p.has_radar() and p.has_lidar(), "it is out of your hands, the lidar is not")
	t.press(KEY_2)
	t.check(p.tool == Player.Tool.FLASH, "2 does nothing without it")
	var marks := p.radar.contacts.size()
	await t.frames(60 * 10)
	var it := r.echoes.filter(func(e: Dictionary) -> bool: return e.kind == Radar.PULSE and e.at.distance_to(m.global_position) < 2.5)
	t.check(it.size() >= 1 and p.radar.contacts.size() == marks, "it finds the entity by itself, on the screen and not in your eyes (%d echoes)" % r.echoes.size())
	var used := 0.5 - p.radar.battery
	t.check(absf(used - 10.0 / Tuning.DOCK_RADAR_TIME) < 0.01 and Tuning.DOCK_RADAR_TIME > Tuning.RADAR_BATTERY_TIME * 2, "and uses its battery slowly (%.3f in 10 seconds)" % used)
	t.check(r.shown == 0, "with no dots there")
	# Both together
	await t.face(r.cradle, at)
	t.press(KEY_E)
	await t.frames(3)
	t.check(g.dock_holder == p.peer_id and g.radar_holder == p.peer_id and r.shown == had and not r.echoes.is_empty(), "with the lidar too, the echoes lie over its %d dots" % r.shown)
	var tools := {}
	for i in 4:
		t.press(KEY_Q)
		tools[p.tool] = true
	t.check(tools.keys() == [Player.Tool.FLASH], "and Q finds nothing but the bypass board")
	var inside := true
	for s: float in [0.0, 4.0, 8.9, 24.0, 31.0]:
		r.aim(s)
		var half := tan(deg_to_rad(r.cam.fov / 2))
		for e in r.echoes:
			var v: Vector3 = e.at * Vector3(1, 0.7, 1) * r.cam.transform
			inside = inside and absf(v.y) < -v.z * half and absf(v.x) < -v.z * half * Ranging.PIXELS.x / Ranging.PIXELS.y
	t.check(inside, "all of them within the picture")
	# Its battery runs down
	p.radar.battery = 0.002
	await t.frames(60 * 2)
	t.check(p.radar.battery == 0.0 and r.radar_dead and r.on, "flat, it stops sweeping and stays where it is")
	await t.frames(int(60 * Tuning.RADAR_INSTALLATION_LIFE) + 60)
	t.check(r.echoes.is_empty(), "its echoes fade")
	p.radar.battery = 0.4
	await t.frames(60 * 6)
	t.check(not r.radar_dead and not r.echoes.is_empty(), "a fresh battery starts it again")
	# The lidar out, the radar still in
	await t.face(r.cradle, at)
	t.press(KEY_E)
	await t.frames(3)
	t.check(p.has_lidar() and p.tool == Player.Tool.LIDAR and r.on and r.shown == 0 and r.radar_in, "take the lidar, and the radar goes on")
	await t.face(r.stand, at)
	t.check(r.stand.prompt() == "[E] TAKE RADAR", "it offers to give it back")
	t.press(KEY_E)
	await t.frames(3)
	t.check(p.has_radar() and p.tool == Player.Tool.RADAR and not r.on and r.echoes.is_empty() and not r._scope.visible, "and the last one out stops the projector")
	p.look_at(Vector3(m.global_position.x, 0, m.global_position.z))
	Input.action_press("use_tool")
	await t.frames(60 * 2)
	Input.action_release("use_tool")
	t.check(p.radar.shows(m.global_position, 2.5) and p.radar.contacts.size() == marks, "in your hands it works as ever, on the scope")
	# Caught with both in
	g.request_dock(true)
	g.request_dock(true, true)
	await t.frames(3)
	t.check(g.dock_holder == 1 and g.radar_holder == 1, "both in again")
	g.catch_player(p)
	await t.frames(5)
	t.check(g.dock_holder == 0 and g.radar_holder == 0 and not r.on and not r.is_in_group("radar_contact"), "being caught frees both")
	await t.fresh()
	t.check(g.radar_holder == 0 and g.player.has_radar(), "and a new run has them in your bag")

## Everything that can end it.
static func _ends(t: Node) -> void:
	await _enter(t)
	var g: Game = t.g
	var r := g.facility.ranging
	g.player.global_position = g.facility.cell_pos(g.facility.exit_cell)
	g.request_dock(true)
	await t.frames(2)
	t.check(g.dock_holder == 0, "not from across the building")
	# Caught in god mode: you live, and so does the show
	await _stand(t)
	g.request_dock(true)
	await t.frames(2)
	g.god = true
	g.catch_player(g.player)
	await t.frames(int(60 * (Tuning.KILL_TIME + 0.5)))
	t.check(g.player.alive and g.dock_holder == 1 and r.on, "in god mode it stays in through a kill")
	g.god = false
	g.kill_clock = -1.0
	# Caught
	g.catch_player(g.player)
	await t.frames(5)
	t.check(g.dock_holder == 0 and not r.on and g.state == Game.State.DEAD, "being caught frees the cradle")
	t.check(g.recap.clock >= 0.0, "the map at the end still comes")
	g.request_dock(true)
	await t.frames(2)
	t.check(g.dock_holder == 0, "not after the run")
	# Out without it
	await _enter(t)
	_scan(t, 300)
	g.request_dock(true)
	await t.frames(2)
	t.check(g.facility.ranging.on, "in the next run it works again")
	for panel in g.facility.panels:
		g.report_hack(panel.index, true)
	g.end_hush()
	g.player.global_position = g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, 2.5 + Tuning.WAY_OUT)
	await t.frames(5)
	t.check(g.state == Game.State.WON and g.dock_holder == 0 and not g.facility.ranging.on and g.recap.log.points.size() > 100, "you can get out and leave it behind")
	await t.frames(60)
	# A run cut short with it running
	await _enter(t)
	g.request_dock(true)
	await t.frames(40)
	await t.fresh()
	t.check(g.dock_holder == 0 and g.player.has_lidar() and not g.facility.ranging.on and g.player.tool == Player.Tool.LIDAR, "a new run starts with it in your hands")

## What a teammate's computer makes of it.
static func _shared(t: Node) -> void:
	var g: Game = t.g
	var l := g.player.lidar
	l.load_dots(PackedVector3Array())
	for i in 1000:
		l.add_dot(Vector3(i * 0.05, 1, 0))
	l.forget(AABB(Vector3(10, 0, -1), Vector3(5, 2, 2)))
	var sent := PackedVector3Array()
	for i in 1000:
		sent.append(Vector3(i * 0.05, 1, 0))
	t.check(Ranging.survivors(sent, l.count, l.lost()) == l.kept() and l.kept().size() < 910, "a teammate works out the same %d dots" % l.kept().size())
	t.check(Ranging.survivors(sent.slice(300), l.count, l.lost()) == l.kept().slice(-(l.kept().size() - Ranging.survivors(sent.slice(0, 300), 300, l.lost().slice(0, 38)).size())), "even with the oldest ones missing")
	for i in Tuning.LIDAR_MAX_DOTS + 77:
		var p := Vector3(i % 101 * 0.2, 1, i % 53 * 0.2)
		l.add_dot(p)
		sent.append(p)
	l.forget(AABB(Vector3(3, 0, 3), Vector3(2, 2, 2)))
	var bits := l.lost()
	var packed := bits.compress(FileAccess.COMPRESSION_DEFLATE)
	t.check(Ranging.survivors(sent, l.count, packed.decompress(bits.size(), FileAccess.COMPRESSION_DEFLATE)) == l.kept(), "and when the memory has gone round")

## The tutorial has no such room.
static func _without(t: Node) -> void:
	var g: Game = t.g
	g.start_tutorial()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await t.frames(5)
	g.request_dock(true)
	await t.frames(2)
	t.check(g.facility.ranging == null and g.dock_holder == 0 and g.player.has_lidar(), "none in the tutorial, and nobody misses it")
	g.to_menu()
