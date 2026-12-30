extends Node
## Rules check. Run everything:
##   godot --headless --fixed-fps 60 --path . res://tests/smoke.tscn
## Or one part, by adding e.g.  -- entity   (parts: maps, player, entity, hunt, systems, doors, finish)
var g: Game
var failures := 0

func check(ok: bool, what: String) -> void:
	print("PASS  " if ok else "FAIL  ", what)
	if not ok:
		failures += 1

func fresh() -> void:
	if g == null:
		g = Game.new()
		add_child(g)
	g.start()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.events.timer = 1e9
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
		parts = PackedStringArray(["maps", "player", "entity", "hunt", "systems", "doors", "finish"])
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
	check(f.boards.filter(func(b: SecurityBoard) -> bool: return not b.doors.is_empty()).size() == 2 and f.blast_doors.size() == 8, "8 blast doors, on 2 of the 3 boards")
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

func _maps() -> void:
	var ok := true
	var sizes := {}
	for i in 40:
		await fresh()
		var f := g.facility
		sizes[f.bounds().size] = true
		var start := f.cell_pos(f.exit_cell)
		var connected := f.cells.all(func(c: Vector2i) -> bool: return not f.path_cells(start, f.cell_pos(c)).is_empty())
		var offices := f.boards.size() == 3 and f.boards.all(func(b: SecurityBoard) -> bool: return f.in_office(b.global_position))
		var wired := f.boards.reduce(func(n: int, b: SecurityBoard) -> int: return n + b.speakers.size(), 0) as int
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
	check(sizes.size() > 10, "outlines vary (%d different sizes)" % sizes.size())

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
		for trip in 6:
			g.monster.state = Monster.S.INVESTIGATE
			g.monster.aggression = 1.0
			g.monster.target = f.cell_pos(f.random_cell())
			var secs := f.path_distance(g.monster.global_position, g.monster.target) / 3.0 + 5.0
			var last := g.monster.global_position
			var arrived := false
			for i in int(secs * 60):
				await get_tree().physics_frame
				var now := g.monster.global_position
				if now.distance_to(last) > 0.001:
					var q := PhysicsRayQueryParameters3D.create(last + Vector3.UP * 2.55, now + Vector3.UP * 2.55, 1)
					if not f.room_of.has(f.cell_of(now)) or g.get_world_3d().direct_space_state.intersect_ray(q):
						clean = false
						print("  through a wall at ", now)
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
	m.body.fit_hulls()
	await frames(2)
	g.player.lidar.spread = 0.1
	for i in 200:
		g.player.lidar._fire()
	var on := g.player.lidar._on_entity
	var tall := Array(g.player.lidar.pos.slice(0, 200)).filter(func(p: Vector3) -> bool: return absf(p.z - m.global_position.z) < 1.0)
	check(on > 20 and on < 190 and not tall.is_empty(), "lidar traces its body (%d of 200 beams hit)" % on)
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
					if not f.room_of.has(c + d * (i + 1)) or not f.is_open(c + d * i, c + d * (i + 1)):
						free = false
						break
				if free:
					from = c
					dir = d
	var way := Vector3(dir.x, 0, dir.y)
	g.monster.global_position = f.cell_pos(from)
	g.player.global_position = f.cell_pos(from) + way * 4.4
	g.player.look_at(g.player.global_position + way)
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
	var before := f.get_children().filter(func(n: Node) -> bool: return n is StaticBody3D and n.collision_layer == 8).size()
	g.break_system("ventilation")
	var clouds := f.get_children().filter(func(n: Node) -> bool: return n is StaticBody3D and n.collision_layer == 8)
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
	check(await until(func() -> bool: return g.state == Game.State.WON, 4.0), "walking out the door wins")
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
