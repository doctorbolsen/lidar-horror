extends Node
## Rules check. Run everything:
##   godot --headless --fixed-fps 60 --path . res://tests/smoke.tscn
## Or one part, by adding e.g.  -- entity   (parts: maps, player, entity, hunt, systems, doors, finish, rooms, kill, crawl, puzzles, story)
var g: Game
var failures := 0

func check(ok: bool, what: String) -> void:
	print("PASS  " if ok else "FAIL  ", what)
	if not ok:
		failures += 1

func fresh() -> void:
	if g == null:
		g = Game.new()
		g.skip_intro = true
		add_child(g)
	g.start()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.events.timer = 1e9
	for a in g.facility.airlocks: # out of the way unless a test wants them
		g.facility.set_blast_door(a[2].index, false)
	await frames(2)

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func until(cond: Callable, secs: float) -> bool:
	for i in int(secs * 60):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()

func _ready() -> void:
	var parts := OS.get_cmdline_user_args()
	if parts.is_empty():
		parts = PackedStringArray(["maps", "player", "entity", "hunt", "systems", "doors", "finish", "rooms", "kill", "crawl", "puzzles", "story"])
	for part in parts:
		await call("_" + part)
	print("RESULT %s: %d failure(s)" % [" ".join(parts), failures])
	get_tree().quit(1 if failures else 0)

## A real key press, delivered the way the player's keyboard does it.
func press(k: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		get_viewport().push_input(e)

func face(n: Node3D, from: Vector3) -> void:
	g.player.velocity = Vector3.ZERO
	g.player.global_position = from
	g.player.look_at(Vector3(n.global_position.x, 0, n.global_position.z))
	await frames(2)

func _doors() -> void:
	await fresh()
	g.monster.set_physics_process(false)
	var f := g.facility
	# Boards, by keyboard
	var ok := true
	for b in f.boards:
		await face(b, f.cell_pos(f.cell_of(b.global_position)))
		press(KEY_E)
		if not g.board.visible:
			ok = false
		press(KEY_1)
		if not b.speakers[0].on:
			ok = false
		press(KEY_1)
		press(KEY_E)
		if g.board.visible or b.speakers[0].on or g.player.busy:
			ok = false
	check(ok, "E opens each board, 1 works a speaker, E closes it")
	await face(f.panels[0], f.cell_pos(f.cell_of(f.panels[0].global_position)))
	press(KEY_E)
	check(g.hack.visible, "E starts a panel hack")
	press(KEY_ESCAPE)
	check(not g.hack.visible and not g.paused, "Esc backs away without pausing")
	check(f.boards.filter(func(b: SecurityBoard) -> bool: return not b.doors.is_empty()).size() == 2 and f.blast_doors.size() == Tuning.BLAST_DOORS + f.airlocks.size() * 2, "8 blast doors, on 2 of the 3 boards")
	# Close a door from a board
	var board: SecurityBoard = f.boards[0]
	var d := board.doors[0]
	var heard := []
	NoiseBus.noise_made.connect(func(_p: Vector3, r: float, _b: bool) -> void: heard.append(r))
	await face(board, f.cell_pos(f.cell_of(board.global_position)))
	press(KEY_E)
	press((KEY_1 + board.speakers.size()) as Key)
	check(d.closed and heard.has(Tuning.NOISE_DOOR), "board closes a blast door, loudly")
	press(KEY_E)
	await frames(100)
	var a := f.cell_pos(d.cells[0])
	var b := f.cell_pos(d.cells[1])
	var q := PhysicsRayQueryParameters3D.create(a + Vector3.UP, b + Vector3.UP, 1)
	check(g.get_world_3d().direct_space_state.intersect_ray(q).get("collider") == d, "closed door blocks the way")
	# Crank it open by hand
	await face(d, a.lerp(b, 0.2))
	heard.clear()
	Input.action_press("interact")
	check(await until(func() -> bool: return not d.closed, 7.0) and heard.has(Tuning.NOISE_DOOR_CRANK), "holding E cranks it open, noisily")
	Input.action_release("interact")
	await frames(120)
	check(g.get_world_3d().direct_space_state.intersect_ray(q).is_empty(), "open door is clear")
	# Never closes on somebody
	g.player.global_position = d.global_position * Vector3(1, 0, 1)
	g.request_door(d.index, true)
	check(not d.closed and g.board.note != "", "will not close on a player")
	# The entity breaks through when it has a reason to
	g.player.global_position = f.cell_pos(f.exit_cell)
	g.player.set_physics_process(false)
	for other in f.blast_doors:
		if not other.closed:
			g.move_door(other.index, true)
	check(f.blast_doors.all(func(o: BlastDoor) -> bool: return o.closed), "all doors closed")
	g.player.alive = false # nothing to chase
	g.monster.global_position = a
	g.monster.state = Monster.S.INVESTIGATE
	g.monster.aggression = 1.0
	g.monster.target = b
	g.monster.set_physics_process(true)
	check(await until(func() -> bool: return f.cell_of(g.monster.global_position) == d.cells[1], 40.0), "entity gets past a closed door (%s)" % ("wrecked it" if d.broken else "went around"))
	g.player.alive = true
	# Force a break-in where there is no way around
	await fresh()
	f = g.facility
	g.player.set_physics_process(false)
	g.player.alive = false
	d = f.blast_doors[0]
	f.set_blast_door(0, true)
	for c in f.cells:
		for dir in Facility.DIRS:
			if [c, c + dir] != d.cells and [c + dir, c] != d.cells and f.room_of.has(c + dir) and c in d.cells and f.is_open(c, c + dir):
				f.astar_open.disconnect_points(f.cid(c), f.cid(c + dir))
	g.monster.global_position = f.cell_pos(d.cells[0])
	g.monster.state = Monster.S.INVESTIGATE
	g.monster.target = f.cell_pos(d.cells[1])
	check(await until(func() -> bool: return d.broken, 15.0) and not d.closed, "entity batters down a door in its way")
	g.player.alive = true
	# Faults add up
	await fresh()
	g.monster.set_physics_process(false)
	g.player.set_physics_process(false)
	var moves := []
	for level in 3:
		g.break_system("doors")
		var count := 0
		var states := g.facility.blast_doors.map(func(o: BlastDoor) -> bool: return o.closed)
		for i in 60 * 90:
			await get_tree().physics_frame
			var now := g.facility.blast_doors.map(func(o: BlastDoor) -> bool: return o.closed)
			if now != states:
				count += 1
			states = now
		moves.append(count)
	check(moves[0] >= 2 and moves[2] > moves[0] and g.events.door_faults == 3, "each fault makes doors less stable (moves per 90 s: %s)" % [moves])

## Airlocks, catwalks, pressure plates and the emergency flash.
func _rooms() -> void:
	await fresh()
	while g.facility.airlocks.is_empty():
		await fresh()
	var f := g.facility
	var m := g.monster
	m.set_physics_process(false)
	var heard := []
	NoiseBus.noise_made.connect(func(_p: Vector3, r: float, _b: bool) -> void: heard.append(r))
	# Through an airlock, by keyboard
	var a: Array = f.airlocks[0]
	var near: BlastDoor = a[1]
	var far: BlastDoor = a[2]
	f.set_blast_door(far.index, true)
	await frames(100)
	var both_open := [false]
	var chamber := f.cell_pos(a[0])
	await face(far, chamber)
	press(KEY_E)
	await frames(30)
	check(near.closed and far.closed, "airlock: the door behind you shuts first")
	var opened := await until(func() -> bool:
		both_open[0] = both_open[0] or (not near.closed and not far.closed)
		return not far.closed, 6.0)
	check(opened and near.closed and not both_open[0] and heard.has(Tuning.NOISE_DOOR), "then the one ahead opens")
	await frames(100)
	await face(near, chamber)
	Input.action_press("interact")
	await frames(60)
	check(near.lift == 0.0, "airlock doors are not cranked")
	Input.action_release("interact")
	# Catwalks: nobody falls off, and they ring underfoot
	var shaft: Array[Vector2i] = f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.SHAFT)[0].walk
	heard.clear()
	var worst := 0.0
	for c: Vector2i in shaft + f.generator_room().walk:
		for turn in 8:
			g.player.global_position = f.cell_pos(c)
			g.player.velocity = Vector3.ZERO
			g.player.rotation.y = turn * TAU / 8 + 0.35
			Input.action_press("forward")
			for i in 40:
				await get_tree().physics_frame
				var p := g.player.global_position
				if f.on_catwalk(p) and f.on_catwalk(f.cell_pos(f.cell_of(p))):
					worst = maxf(worst, _off_walkway(p))
			Input.action_release("forward")
	check(worst < 0.8, "railings hold on every catwalk (%.2f m from the middle at most)" % worst)
	check(heard.has(Tuning.NOISE_GRATE), "catwalks ring when you walk")
	g.player.lidar.spread = 0.6
	g.player.global_position = f.cell_pos(shaft[0])
	g.player.look_at(f.cell_pos(shaft[1]))
	g.player.cam.rotation.x = -0.7
	await frames(2)
	for i in 600:
		g.player.lidar._fire()
	check(Array(g.player.lidar.pos.slice(0, g.player.lidar.count)).any(func(p: Vector3) -> bool: return p.y < -5.0 and p.y > -7.0), "the lidar reaches the bottom of the pit")
	g.player.cam.rotation.x = 0.0
	# Pressure plates
	var plate := f.plates[0]
	check(f.boards.filter(func(b: SecurityBoard) -> bool: return b.has_sensors).size() == 1, "one office watches the sensors")
	m.global_position = plate.global_position
	m.state = Monster.S.STALK
	await frames(3)
	check(plate.pressed, "a stalking entity still sets off a plate")
	m.global_position = f.cell_pos(f.lair)
	await frames(60)
	check(not plate.pressed and plate.quiet_for > 0.5, "and the board remembers when")
	# Emergency flash
	var start := f.cell_pos(f.cell_of(f.panels[0].global_position))
	g.player.global_position = start
	g.player.select(Player.Tool.FLASH)
	await frames(60)
	var here := f.zone_of(f.cell_of(start))
	var beside := f.zones_beside(here)
	heard.clear()
	Input.action_press("use_tool")
	await frames(2)
	Input.action_release("use_tool")
	check(g.player.flash_charge == 0.0 and heard.has(Tuning.NOISE_FLASH), "the flash is spent in one go, and heard")
	await frames(60)
	check(f.lit_zones.is_empty() and not f.beacons.visible, "it lasts a split second")
	var lit_here := 0
	var lit_beside := 0
	var stray := false
	for i in 25:
		g.use_flash()
		await frames(3)
		if f.lit_zones.has(here):
			lit_here += 1
		for z: int in f.lit_zones:
			if z in beside:
				lit_beside += 1
			elif z != here:
				stray = true
		if f.is_lit(start) != f.lit_zones.has(here) or f.lights_on:
			stray = true
		await frames(45)
	var share := float(lit_beside) / (25 * beside.size())
	check(lit_here > 15 and share > 0.25 and share < 0.75 and not stray, "each area rolls for itself (here %d of 25, next door %d%%)" % [lit_here, int(share * 100)])
	Input.action_press("crank")
	await frames(60 * 5)
	check(g.player.flash_charge > 0.2 and g.player.flash_charge < 0.5, "cranking it back up is slow")
	Input.action_release("crank")

## Distance from the middle line of the nearest stretch of catwalk.
func _off_walkway(p: Vector3) -> float:
	var f := g.facility
	var best := INF
	for c in f.cells:
		if Facility.Kind.SHAFT == f.kind_at(c) or Facility.Kind.GENERATOR == f.kind_at(c):
			for n in f.ways(c):
				best = minf(best, p.distance_to(Geometry3D.get_closest_point_to_segment(p, f.cell_pos(c), f.cell_pos(n))))
	return best

## Fear, being killed, the background noises, and the cheats.
func _kill() -> void:
	await fresh()
	var f := g.facility
	var m := g.monster
	m.set_physics_process(false)
	g.player.set_physics_process(false)
	m.global_position = f.cell_pos(f.lair)
	await frames(30)
	check(g.dread == 0.0 and not g.fear.visible, "calm when it is far away")
	m.global_position = g.player.global_position + Vector3(0, 0, -3)
	m.state = Monster.S.CHASE
	await get_tree().create_timer(1.6).timeout
	check(g.dread > 0.8 and g.fear.visible and g.player.cam.fov < 66.0 and g.breathing.playing, "tunnel vision, shaking and breathing when it closes in")
	m.state = Monster.S.WANDER
	m.global_position = f.cell_pos(f.lair)
	await get_tree().create_timer(3.4).timeout
	check(g.dread == 0.0 and g.player.cam.fov == 75.0, "and it passes")
	var amb: Ambience = g.world.get_children().filter(func(n: Node) -> bool: return n is Ambience)[0]
	var before := g.world.get_child_count()
	var heard := []
	NoiseBus.noise_made.connect(func(_p: Vector3, r: float, _b: bool) -> void: heard.append(r))
	for s: Array in Ambience.SOUNDS:
		amb.sound(s)
	check(g.world.get_child_count() == before + Ambience.SOUNDS.size() and heard.is_empty(), "background noises play, and the entity ignores them")
	# God mode
	m.set_physics_process(true)
	press(KEY_F2)
	check(not g.bright, "F2 does nothing without god mode")
	press(KEY_F1)
	press(KEY_F2)
	check(g.god and g.bright and g.sun.visible and not f.lights_on, "F1 god mode, F2 lights")
	m.global_position = g.player.global_position + Vector3(0, 0, -2.0)
	check(await until(func() -> bool: return g.kill_clock >= 0.0, 3.0), "it still catches you in god mode")
	check(await until(func() -> bool: return g.kill_clock < 0.0 and not g.player.busy, 5.0) and g.state == Game.State.PLAY and g.player.alive and m.global_position.distance_to(g.player.global_position) > 20.0, "but you walk away")
	press(KEY_F3)
	m.global_position = g.player.global_position + Vector3(0, 0, -2.0)
	m.state = Monster.S.WANDER
	m.target = m.global_position
	await frames(30)
	check(g.unseen and m.state != Monster.S.CHASE and g.kill_clock < 0.0, "F3 unseen")
	press(KEY_F1)
	check(not g.god and not g.bright and not g.unseen and not g.sun.visible, "F1 again turns it all off")
	# For real
	check(await until(func() -> bool: return g.state == Game.State.DEAD, 5.0), "then it is real")
	check(g.kill_clock < 0.5 and m.state == Monster.S.KILL, "the kill plays out after the run ends")
	check(await until(func() -> bool: return g.kill_clock > Tuning.KILL_TIME, 4.0), "to the end")
	g.start()
	await frames(5)
	check(g.kill_clock < 0.0 and g.state == Game.State.PLAY and g.dread < 0.1, "and a new run starts clean")

func _maps() -> void:
	var ok := true
	var sizes := {}
	var shafts := 0
	var locks := 0
	var cell_count := 0
	var tunnel_count := 0
	for i in 40:
		await fresh()
		var f := g.facility
		sizes[f.bounds().size] = true
		var start := f.cell_pos(f.exit_cell)
		var connected := f.cells.all(func(c: Vector2i) -> bool: return not f.path_cells(start, f.cell_pos(c)).is_empty())
		var offices := f.boards.size() == 3 and f.boards.all(func(b: SecurityBoard) -> bool: return f.in_office(b.global_position))
		var wired := f.boards.reduce(func(n: int, b: SecurityBoard) -> int: return n + b.speakers.size(), 0) as int
		shafts += f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.SHAFT).size()
		locks += f.airlocks.size()
		cell_count += f.cells.size()
		for kind: int in [Facility.Kind.GENERATOR, Facility.Kind.COOLANT, Facility.Kind.LOBBY]:
			if not f.rooms.any(func(r: Facility.Room) -> bool: return r.kind == kind):
				ok = false
				print("  no ", Facility.KIND_NAMES[kind])
		for room in f.rooms: # catwalks and lobbies have to lead somewhere
			var doors := 0
			for c in f.cells:
				if f.room_of[c] >= 0 and f.rooms[f.room_of[c]] == room:
					doors += f.ways(c).filter(func(n: Vector2i) -> bool: return f.room_of[n] != f.room_of[c]).size()
			if doors < {Facility.Kind.GENERATOR: 3, Facility.Kind.SHAFT: 2, Facility.Kind.LOBBY: 2}.get(room.kind, 1):
				ok = false
				print("  dead end: ", Facility.KIND_NAMES[room.kind], " with ", doors)
		tunnel_count += f.tunnels.size()
		if f.path_distance(start, f.cell_pos(f.lair)) < 40.0 or f.plates.is_empty():
			ok = false
			print("  lair too close, or no sensors")
		if not connected or not offices or f.panels.size() < 3 or f.panels.size() > 5 or wired != f.speakers.size():
			ok = false
			print("  bad map: connected %s, offices %s" % [connected, offices])
		if i < 12:
			for n: Node3D in get_tree().get_nodes_in_group("interactable"):
				if n is BlastDoor:
					continue
				g.player.global_position = f.cell_pos(f.cell_of(n.global_position))
				g.player.look_at(Vector3(n.global_position.x, 0, n.global_position.z))
				await frames(1)
				if g.player.find_interactable() != n:
					ok = false
					print("  cannot reach ", n)
	check(ok, "40 maps: connected, 3 office rooms, 3-5 panels, everything reachable")
	check(shafts >= 40 and locks >= 40, "every map has a shaft; %d airlocks in 40 maps" % locks)
	check(tunnel_count >= 120, "%d tunnel cells in 40 maps" % tunnel_count)
	check(sizes.size() > 10, "outlines vary (%d different sizes, %d cells on average)" % [sizes.size(), cell_count / 40])

func _player() -> void:
	await fresh()
	g.monster.set_physics_process(false)
	var f := g.facility
	var heard := []
	NoiseBus.noise_made.connect(func(_p: Vector3, r: float, _b: bool) -> void: heard.append(r))
	var start := f.cell_pos(f.exit_cell)
	Input.action_press("forward")
	await frames(150) # up the entrance hall
	check(heard.is_empty() and g.player.global_position.z < start.z - 5, "walking is silent")
	Input.action_release("forward")
	g.player.global_position = start
	g.player.rotation.y = PI
	await frames(20)
	Input.action_press("crouch")
	Input.action_press("forward")
	await frames(150)
	check(heard.is_empty(), "crouching into a wall is silent")
	Input.action_release("crouch")
	g.player.global_position = start
	await frames(90)
	check(heard.any(func(r: float) -> bool: return r > 12.0), "walking into a wall is loud")
	heard.clear()
	g.player.global_position = start + Vector3(0, 0, -2)
	g.player.rotation.y = PI / 2 - 1.2 # brush the side wall at a shallow angle
	await frames(150)
	check(not heard.is_empty() and heard[0] < 12.0, "brushing a wall makes a smaller noise")
	Input.action_release("forward")
	# Puddles
	f.puddles.append(Vector3(start.x, start.z - 4, 1.5))
	g.player.global_position = start + Vector3(0, 0, -1)
	g.player.rotation.y = 0
	await frames(30)
	heard.clear()
	Input.action_press("crouch")
	Input.action_press("forward")
	await frames(120)
	check(heard.has(Tuning.NOISE_PUDDLE), "puddles are noisy even when crouching")
	Input.action_release("crouch")
	Input.action_release("forward")
	# Tools
	g.player.global_position = start
	Input.action_press("use_tool")
	await frames(90)
	check(g.player.lidar.count > 60 and g.player.lidar.charge < 1.0, "lidar leaves dots and drains")
	g.player.lidar.corrupt(50)
	await frames(100)
	check(Array(g.player.lidar.pos.slice(0, g.player.lidar.count)).any(func(p: Vector3) -> bool: return p.y < -40), "corruption loses dots")
	g.player.select(Player.Tool.RADAR)
	g.monster.global_position = start + Vector3(9, 0, -9)
	f.panels[0].global_position = start + Vector3(-9, 1, -9)
	var labels := {}
	for i in 60 * 14:
		await get_tree().physics_frame
		for c in g.player.radar.contacts:
			labels[c.label] = true
	Input.action_release("use_tool")
	check(labels.has("") and g.player.radar.battery < Tuning.RADAR_START_BATTERY, "radar finds heartbeats and drains")
	var hits := 0
	var to := f.panels[0].global_position - g.player.global_position
	for i in 400:
		g.player.radar.contacts.clear()
		g.player.radar.angle = fposmod(atan2(to.x, -to.z), TAU) - 0.001
		g.player.radar.battery = 1.0
		g.player.radar.tick(0.016, true)
		if g.player.radar.contacts.any(func(c: Dictionary) -> bool: return c.label == "PANEL"):
			hits += 1
	check(hits > 120 and hits < 240, "radar sometimes finds panels (%d of 400)" % hits)

func _entity() -> void:
	await fresh()
	g.player.set_physics_process(false)
	var f := g.facility
	var m := g.monster.global_position
	g.monster.state = Monster.S.WANDER
	g.monster.aggression = 0.0
	NoiseBus.emit_noise(m + Vector3(20, 0, 0), 12.0)
	check(g.monster.state == Monster.S.WANDER, "quiet noise far away is ignored")
	NoiseBus.emit_noise(m + Vector3(8, 0, 0), 12.0)
	check(g.monster.state == Monster.S.INVESTIGATE and g.monster.aggression < 0.2, "first noise: slow approach")
	for i in 8:
		NoiseBus.emit_noise(m + Vector3(8, 0, 0), 12.0)
	check(g.monster.aggression > 0.7, "repeated noise: much more aggressive")
	# It must never pass through walls or get stuck, on several maps.
	var clean := true
	for n in 6:
		await fresh()
		f = g.facility
		g.player.set_physics_process(false)
		g.player.alive = false
		for a in f.airlocks:
			f.set_blast_door(a[2].index, true)
		for trip in 6:
			g.monster.state = Monster.S.INVESTIGATE
			g.monster.aggression = 1.0
			g.monster.target = f.cell_pos(f.random_cell())
			var secs := f.path_distance(g.monster.global_position, g.monster.target) / 3.0 + 20.0
			var last := g.monster.global_position
			var arrived := false
			for i in int(secs * 60):
				await get_tree().physics_frame
				var now := g.monster.global_position
				if now.distance_to(last) > 0.001:
					var q := PhysicsRayQueryParameters3D.create(last + Vector3.UP * 1.5, now + Vector3.UP * 1.5, 1)
					if not f.room_of.has(f.cell_of(now)) or g.get_world_3d().direct_space_state.intersect_ray(q):
						clean = false
						var what := g.get_world_3d().direct_space_state.intersect_ray(q)
						print("  through a wall at ", now, " hit ", what.get("collider"), " at ", what.get("position"), " part ", what.collider.shape_owner_get_owner(what.collider.shape_find_owner(what.shape)).position if what else "", " closed ", what.collider.get("closed") if what else "")
				last = now
				if g.monster.state != Monster.S.INVESTIGATE:
					arrived = true
					break
			if not arrived:
				clean = false
				print("  never arrived")
		g.player.alive = true
	check(clean, "36 journeys through doors and halls, no walls crossed")
	# Speakers
	await fresh()
	f = g.facility
	g.player.set_physics_process(false)
	var near: Speaker = f.speakers.filter(func(s: Speaker) -> bool: return s.near_panel)[0]
	var panel: Panel3D = f.panels.filter(func(p: Panel3D) -> bool: return f.cell_of(p.global_position) == f.cell_of(near.global_position))[0]
	g.monster.global_position = _cell_at(near.global_position, 24.0)
	g.request_speaker(near.index, true)
	await frames(2)
	check(g.monster.state == Monster.S.LURED, "nearby speaker lures it")
	check(await until(func() -> bool: return panel.dead and near.dead, 15.0), "lured entity destroys speaker and panel")
	var far: Speaker = f.speakers.filter(func(s: Speaker) -> bool: return not s.dead)[0]
	var best := f.cells[0]
	for c in f.cells:
		if f.path_distance(f.cell_pos(c), far.global_position) > f.path_distance(f.cell_pos(best), far.global_position):
			best = c
	g.monster.global_position = f.cell_pos(best)
	g.monster.lost_speakers.clear()
	g.request_speaker(far.index, true)
	await frames(2)
	if f.path_distance(f.cell_pos(best), far.global_position) > Tuning.LURE_PATH:
		check(g.monster.state == Monster.S.RAMPAGE, "distant speaker makes it rampage")
	g.request_speaker(far.index, false)
	await frames(2)
	check(g.monster.state == Monster.S.SEARCH, "switching it off calms it")

## Its advantages: stalking, feeling the lidar, longer chases, growing menace.
func _hunt() -> void:
	await fresh()
	var f := g.facility
	var m := g.monster
	g.player.set_physics_process(false)
	# Out of sight round a corner, but within stalking range
	var start := f.cell_pos(f.exit_cell)
	g.player.global_position = start
	m.global_position = _cell_at(start, 28.0)
	m.state = Monster.S.WANDER
	m.stalk_rest = 0.0
	await frames(3)
	check(m.state == Monster.S.STALK and not m.is_in_group("radar_contact") and m.growl.stream_paused, "stalking: silent and off the radar")
	g.player.alive = false # let it settle without noticing anybody
	var goal := m.target
	check(await until(func() -> bool: return m.global_position.distance_to(goal) < 0.5, 28.0), "it comes to wait beside you")
	NoiseBus.emit_noise(m.global_position + Vector3(4, 0, 0), 15.0)
	check(m.state == Monster.S.STALK, "a noise does not make it give itself away")
	m.timer = 0.0
	await frames(3)
	check(m.state == Monster.S.WANDER and m.is_in_group("radar_contact") and m.stalk_rest > 40.0, "then it gives up and can be heard again")
	# Lidar on its body
	m.set_physics_process(false)
	m.global_position = start + Vector3(0, 0, -5)
	m.body.climb = 0.0 # it may have been stalking along the ceiling
	m.body.up = 0.0
	m.body.walk(0.0, 0.016, false, false)
	m.body.fit_hulls()
	await frames(2)
	g.player.lidar.spread = 0.1
	g.player.cam.look_at(m.global_position + Vector3.UP * 0.45) # it keeps low
	for i in 200:
		g.player.lidar._fire()
	var on := g.player.lidar._on_entity
	var tall := Array(g.player.lidar.pos.slice(0, 200)).filter(func(p: Vector3) -> bool: return absf(p.z - m.global_position.z) < 1.0)
	check(on > 20 and on < 190 and not tall.is_empty(), "lidar traces its body (%d of 200 beams hit)" % on)
	g.player.cam.rotation = Vector3.ZERO
	m.state = Monster.S.WANDER
	m.feel_scan(start, 8)
	check(m.state == Monster.S.WANDER, "a glimpse is safe")
	m.feel_scan(start, 20)
	check(m.state == Monster.S.INVESTIGATE and m.target == start and m.aggression == 1.0, "holding the lidar on it brings it to you")
	# Menace
	g.player.alive = true
	m.state = Monster.S.INVESTIGATE
	for p in f.panels.slice(1):
		g.report_hack(p.index, true)
	m.aggression = 0.0
	m.target = m.global_position + Vector3(0, 0, -30)
	g.player.alive = false
	m.set_physics_process(true)
	await frames(2)
	check(m.aggression > 0.25, "fewer panels: it never fully calms (%.2f)" % m.aggression)
	# Offices are on its rounds
	var visits := 0
	for i in 200:
		m._new_wander()
		if f.in_office(m.target):
			visits += 1
	check(visits > 40, "it checks the offices (%d of 200 trips)" % visits)
	g.player.alive = true
	# Sprinting away down a straight hall
	for delay: float in [0.3, 1.6]:
		var caught := 0
		for go in 4:
			if await _sprint_away(delay):
				caught += 1
		check(caught <= 1 if delay < 1.0 else caught >= 3, "sprint after %.1f s: caught %d of 4 times" % [delay, caught])

## A dead straight sprint from 4.4 m away. True if it catches the player.
func _sprint_away(delay: float) -> bool:
	var f: Facility
	var from := Vector2i.ZERO
	var dir := Vector2i.ZERO
	while dir == Vector2i.ZERO:
		await fresh()
		f = g.facility
		for c in f.cells:
			for d: Vector2i in Facility.DIRS:
				var free := true
				for i in 10:
					if f.is_catwalk(f.kind_at(c + d * (i + 1))) or f.tunnels.has(c + d * (i + 1)) or not f.room_of.has(c + d * (i + 1)) or not f.is_open(c + d * i, c + d * (i + 1)):
						free = false
						break
				if free:
					from = c
					dir = d
	var way := Vector3(dir.x, 0, dir.y)
	g.monster.global_position = f.cell_pos(from)
	g.player.global_position = f.cell_pos(from) + way * 4.4
	g.player.look_at(g.player.global_position + way)
	await until(func() -> bool: return g.monster.state == Monster.S.CHASE, 3.0)
	g.monster.global_position = f.cell_pos(from)
	await get_tree().create_timer(delay).timeout
	Input.action_press("sprint")
	Input.action_press("forward")
	await until(func() -> bool: return g.state == Game.State.DEAD or g.monster.state != Monster.S.CHASE, 6.5)
	Input.action_release("sprint")
	Input.action_release("forward")
	return g.state == Game.State.DEAD

func _systems() -> void:
	await fresh()
	g.monster.set_physics_process(false)
	var f := g.facility
	var start := f.cell_pos(f.exit_cell)
	g.break_system("sprinklers")
	check(f.puddles.size() >= 3, "sprinklers leave puddles (%d)" % f.puddles.size())
	var before := f.get_children().filter(func(n: Node) -> bool: return n is StaticBody3D and n.collision_layer == 8 and not n.is_in_group("mist")).size()
	g.break_system("ventilation")
	var clouds := f.get_children().filter(func(n: Node) -> bool: return n is StaticBody3D and n.collision_layer == 8 and not n.is_in_group("mist"))
	check(before == 0 and clouds.size() >= 3, "ventilation makes smoke (%d clouds)" % clouds.size())
	# Scan through a cloud: nothing behind it may show up.
	var cloud: Node3D = clouds[0]
	cloud.global_position = start + Vector3(0, 1.4, -6)
	g.player.rotation = Vector3.ZERO
	await frames(3)
	g.player.lidar.spread = 0.1
	for i in 300:
		g.player.lidar._fire()
	var deepest := 0.0
	for i in g.player.lidar.count:
		deepest = maxf(deepest, start.z - g.player.lidar.pos[i].z)
	check(g.player.lidar.count == 300 and deepest < 8.0, "smoke hides what is behind it (deepest dot %.1f m)" % deepest)
	g.break_system("lights")
	check(g.events.flicker_timer >= 60.0 and g.events.flicker_timer <= 90.0, "lights flicker every 60-90 s")
	g.events.flicker_timer = 0.0
	await frames(3)
	var lit := f.lights_on
	await get_tree().create_timer(1.0).timeout
	check(lit and not f.lights_on, "flicker is a split second")
	# Hacking never breaks anything; failing sometimes does.
	g.hack.set_process(false)
	var broke := 0
	for i in 12:
		await fresh()
		g.monster.set_physics_process(false)
		f = g.facility
		for p in f.panels:
			p.puzzle = HackUI.Kind.NEEDLE
		for p in f.panels.slice(1):
			g.open_hack(p)
			for k in 3:
				g.hack.phase = g.hack.zone
				g.hack.press()
		if f.puddles.size() > 0 or g.events.lights_broken or g.events.door_faults > 0:
			broke += 100
		for k in 5:
			f.panels[0].cooldown = 0.0
			g.open_hack(f.panels[0])
			g.hack.phase = g.hack.zone + (0.4 if g.hack.zone < 0.5 else -0.4)
			g.hack.press()
			if k == 0 and (f.panels[0].cooldown < 19.0 or g.player.busy):
				check(false, "failed hack locks the panel")
		if f.puddles.size() > 0 or g.events.lights_broken or g.events.door_faults > 0:
			broke += 1
	check(broke > 0 and broke < 100, "only failed hacks can break systems (%d of 12 runs)" % broke)
	g.hack.set_process(true)

func _finish() -> void:
	await fresh()
	var f := g.facility
	g.player.set_physics_process(false)
	g.player.global_position = Vector3(2, 0, -50) # out of the way
	g.monster.set_physics_process(false)
	for p in f.panels:
		g.report_hack(p.index, true)
	check(g.escaping and f.lights_on and f.speakers.all(func(s: Speaker) -> bool: return s.on), "last panel: door, lights, speakers")
	g.monster.set_physics_process(true)
	g.monster.timer = 0.0
	g.monster.global_position = _cell_at(f.cell_pos(f.exit_cell), 20.0)
	check(await until(func() -> bool: return g.monster.state == Monster.S.CAMP, 25.0), "entity camps the exit")
	g.monster.set_physics_process(false)
	g.monster.global_position = f.cell_pos(f.cells[-1])
	g.player.set_physics_process(true)
	g.player.global_position = f.cell_pos(f.exit_cell)
	g.player.rotation.y = PI
	await get_tree().create_timer(3.2).timeout
	Input.action_press("forward")
	check(await until(func() -> bool: return g.state == Game.State.WON, 6.0), "walking out into the snow wins")
	await frames(30)
	check(f.outside.visible and g.look_env.background_mode == Environment.BG_SKY, "under the open sky")
	Input.action_release("forward")
	await fresh()
	g.monster.global_position = g.player.global_position + Vector3(1.6, 0, -1.0)
	check(await until(func() -> bool: return g.state == Game.State.DEAD, 4.0), "being caught ends the run")
	g.to_menu()
	await frames(3)
	check(g.state == Game.State.MENU and g.world == null, "back to the menu")

func _cell_at(from: Vector3, d: float) -> Vector3:
	for c in g.facility.cells:
		if is_equal_approx(g.facility.path_distance(g.facility.cell_pos(c), from), d):
			return g.facility.cell_pos(c)
	return from

## On all fours, over every surface, and blind.
func _crawl() -> void:
	var used := {}
	var worst := 0.0
	var tallest := 0.0
	var clicks := [0, 0] # out loud, and while stalking
	for map in 3:
		await fresh()
		var f := g.facility
		var m := g.monster
		g.player.set_physics_process(false)
		g.player.alive = false
		g.world.child_entered_tree.connect(func(n: Node) -> void:
			await get_tree().process_frame
			if n is AudioStreamPlayer3D and is_instance_valid(n) and n.stream in [Sfx.stream("click"), Sfx.stream("clicks")]:
				clicks[1 if m.state == Monster.S.STALK else 0] += 1)
		for trip in 5:
			m.state = Monster.S.INVESTIGATE
			m.aggression = 0.7
			m.target = f.cell_pos(f.random_cell())
			for i in 60 * 12:
				await get_tree().physics_frame
				var still := absf(angle_difference(m.body.climb, [0.0, PI, PI / 2, -PI / 2][m.surface])) < 0.05
				if still:
					used[m.surface] = used.get(m.surface, 0) + 1
				if i % 20 == 0 and still:
					for h: Array in m.body.hulls: # no part of it far through floor or ceiling
						var y: float = h[1].global_position.y + (h[1].global_transform.basis * _middle(h[1].shape)).y
						worst = maxf(worst, maxf(-y, y - 3.0))
						if m.surface == 0:
							tallest = maxf(tallest, y)
				if m.state != Monster.S.INVESTIGATE:
					break
	print("  frames on floor, ceiling, right wall, left wall: ", used)
	var on_walls: int = used.get(2, 0) + used.get(3, 0)
	check(used.size() == 4 and on_walls > 60, "crawls on the floor, the ceiling and both walls")
	check(worst < 0.2 and tallest < 1.5, "stays inside the hallway (%.2f m out at worst) and low (%.2f m)" % [worst, tallest])
	check(clicks[0] > 20 and clicks[1] == 0, "clicks as it goes (%d times)" % clicks[0])
	await fresh()
	var f := g.facility
	var m := g.monster
	m.set_physics_process(false)
	g.player.set_physics_process(false)
	var start := f.cell_pos(f.exit_cell)
	g.player.global_position = start
	m.global_position = start + Vector3(0, 0, -7.5)
	m.aggression = 0.0
	f.set_red_lights(true)
	await frames(3)
	check(f.is_lit(start) and not m.can_see(g.player), "light does not help it")
	f.set_red_lights(false)
	m.global_position = start + Vector3(0, 0, -4)
	m._stood.clear()
	check(m.can_see(g.player), "the echo finds you up close")
	m._stood[g.player] = start
	check(not m.can_see(g.player), "less so if you keep still")
	m._stood.clear()
	g.player.crouching = true
	check(not m.can_see(g.player), "or crouch")
	g.player.crouching = false
	m.state = Monster.S.WANDER
	m.click_wait = 0.5
	m.stalk_rest = 99.0
	m.target = m.global_position
	m.set_physics_process(true)
	await frames(15)
	check(m.state == Monster.S.WANDER, "between clicks it does not know")
	check(await until(func() -> bool: return m.state == Monster.S.CHASE, 1.0), "then it clicks, and does")

func _middle(shape: ConvexPolygonShape3D) -> Vector3:
	var sum := Vector3.ZERO
	for p in shape.points:
		sum += p
	return sum / shape.points.size()

## Every kind of panel lock, worked by keyboard.
func _puzzles() -> void:
	await fresh()
	g.monster.set_physics_process(false)
	g.player.set_physics_process(false)
	var f := g.facility
	var h := g.hack
	var kinds := {}
	for p in f.panels:
		kinds[p.puzzle] = true
	check(kinds.size() == f.panels.size(), "no two panels have the same lock")
	for kind: int in HackUI.Kind.values():
		var id: String = HackUI.Kind.keys()[kind]
		var won := 0
		for go in 4:
			g.start()
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			await frames(2)
			g.monster.set_physics_process(false)
			g.player.set_physics_process(false)
			var p := g.facility.panels[0]
			p.puzzle = kind as HackUI.Kind
			g.open_hack(p)
			var hurry := 0
			while h.visible and hurry < 60 * 30:
				_play_lock(h)
				hurry += 1
				await get_tree().process_frame
			Input.action_release("use_tool")
			for a: String in ["forward", "back", "left", "right"]:
				Input.action_release(a)
			await frames(2)
			if p.dead:
				won += 1
		check(won >= 3, "%s: can be beaten in time (%d of 4)" % [id, won])
	# Doing nothing fails every one of them
	var failed := 0
	for kind: int in HackUI.Kind.values():
		var p := g.facility.panels[1]
		p.cooldown = 0.0
		p.puzzle = kind as HackUI.Kind
		g.open_hack(p)
		h.left = 0.05
		await until(func() -> bool: return not h.visible, 1.0)
		await frames(2)
		if p.cooldown > 0.0 and not p.dead:
			failed += 1
	check(failed == 6, "running out of time fails all of them")
	var p := g.facility.panels[1]
	p.cooldown = 0.0
	p.puzzle = HackUI.Kind.CODE
	g.open_hack(p)
	var before := h.left
	press((KEY_0 + (int(h.code[0]) + 1) % 10) as Key)
	check(h.visible and h.entered == 0 and h.left < before - 3.0, "a wrong digit costs time")
	press(KEY_ESCAPE)
	check(not h.visible and p.cooldown == 0.0, "and backing away is free")

## One frame of somebody competent, using only what is on the screen.
func _play_lock(h: HackUI) -> void:
	match h.kind:
		HackUI.Kind.NEEDLE:
			if absf(h.needle() - h.zone) < h.zone_half() * 0.6:
				press(KEY_SPACE)
		HackUI.Kind.MEMORY:
			if h.showing < 0.0:
				press([KEY_W, KEY_D, KEY_S, KEY_A][h.sequence[h.entered]])
		HackUI.Kind.SIGNAL:
			var off := h.wanted - h.mine
			for a: Array in [["right", off.x > 0.015], ["left", off.x < -0.015], ["forward", off.y > 0.03], ["back", off.y < -0.03]]:
				if a[1]:
					Input.action_press(a[0])
				else:
					Input.action_release(a[0])
		HackUI.Kind.CODE:
			if h.clock > 0.62 * 5: # has seen every digit once
				press((KEY_0 + int(h.code[h.entered])) as Key)
		HackUI.Kind.CIRCUIT:
			var want := h.at
			for i in h.tiles.size():
				if h.tiles[i] != h.solution[i]:
					want = Vector2i(i % HackUI.GRID.x, i / HackUI.GRID.x)
					break
			if want == h.at:
				press(KEY_SPACE)
			elif want.x != h.at.x:
				press(KEY_D if want.x > h.at.x else KEY_A)
			else:
				press(KEY_S if want.y > h.at.y else KEY_W)
		HackUI.Kind.PRESSURE:
			if h.level + h.rise * 0.35 < h.band():
				Input.action_press("use_tool")
			else:
				Input.action_release("use_tool")

## The title screen, the opening scene, the world outside, and patience.
func _story() -> void:
	g = Game.new()
	add_child(g)
	await frames(3)
	check(g.title.visible and g.title.outside != null and g.look_env.background_mode == Environment.BG_SKY, "title screen, with the night outside")
	press(KEY_S)
	press(KEY_S)
	press(KEY_S)
	press(KEY_ENTER)
	check(g.title.controls and g.state == Game.State.MENU, "S and Enter reach the controls page")
	press(KEY_ESCAPE)
	press(KEY_W)
	press(KEY_W)
	press(KEY_W)
	check(not g.title.controls and g.title.choice == 0, "and back up to PLAY")
	press(KEY_ENTER)
	check(g.state == Game.State.INTRO and g.title.backdrop == null, "Enter starts the opening scene")
	var f := g.facility
	var start := f.cell_pos(f.exit_cell)
	var lair := g.monster.global_position
	await frames(10)
	check(f.outside.visible and g.player.global_position.z < start.z - 10.0, "walking towards an open hatch")
	check(await until(func() -> bool: return g.intro.clock > Intro.SLAM + 0.1, 8.0) and not f.outside.visible and f.door.rotation.y == 0.0, "it slams shut")
	check(await until(func() -> bool: return g.intro.clock > Intro.RAISE - 0.5, 8.0) and g.quiet == 1.0 and not g.intro.hum.playing and g.look_env.ambient_light_source == Environment.AMBIENT_SOURCE_DISABLED and not f.lights_on, "lights out, dead silent")
	check(g.player.lidar.count == 0, "nothing scanned yet")
	check(await until(func() -> bool: return g.state == Game.State.PLAY, 6.0) and g.player.lidar.count > 1000 and g.player.lidar.charge == 1.0, "one flash of the lidar, and the game begins")
	check(g.player.global_position.distance_to(start) < 0.1 and absf(g.player.rotation.y) < 0.01 and g.monster.global_position.distance_to(lair) < 0.5, "everybody where they should be")
	check(g.look_env.background_mode == Environment.BG_COLOR, "no sky indoors")
	g.to_menu()
	await frames(3)
	g.start()
	await frames(20)
	press(KEY_ESCAPE)
	await frames(2)
	check(g.state == Game.State.PLAY and not g.paused and g.look_env.ambient_light_source == Environment.AMBIENT_SOURCE_DISABLED and not g.facility.outside.visible, "the opening can be skipped")
	check(g.player.global_position.distance_to(start) < 0.1, "with the same result")
	g.start()
	check(g.state == Game.State.PLAY, "trying again goes straight in")
	# A speaker left on too long
	g.events.timer = 1e9
	f = g.facility
	g.player.set_physics_process(false)
	g.player.alive = false
	var m := g.monster
	for s in f.speakers: # start from the far side of the building
		var far := f.cells[0]
		for c in f.cells:
			if f.path_distance(f.cell_pos(c), s.global_position) > f.path_distance(f.cell_pos(far), s.global_position):
				far = c
		if f.path_distance(f.cell_pos(far), s.global_position) > Tuning.LURE_PATH + 8.0:
			m.global_position = f.cell_pos(far)
			g.request_speaker(s.index, true)
			await frames(3)
			check(m.state == Monster.S.RAMPAGE and m.lost_speakers.has(s), "too far away to place it at first")
			s.blaring = Tuning.SPEAKER_PATIENCE - 1.0
			m.target = m.global_position
			m.set_physics_process(false) # hold it out there for the last second
			await frames(65)
			check(s.unbearable(), "two minutes pass")
			m.set_physics_process(true)
			await frames(3)
			check(m.state == Monster.S.LURED and m.speaker == s, "then it knows exactly where to go")
			check(await until(func() -> bool: return s.dead, 60.0), "and destroys it")
			break
	g.request_speaker(0, true)
	await frames(30)
	g.request_speaker(0, false)
	g.request_speaker(0, true)
	await frames(2)
	check(f.speakers[0].dead or f.speakers[0].blaring < 0.1, "switching one off starts the count again")
