extends Node
## Rules check. Run everything:
##   godot --headless --fixed-fps 60 --path . res://tests/smoke.tscn
## Or one part, by adding e.g.  -- entity   (parts: maps, player, entity, hunt, systems, doors, finish, rooms, kill, crawl, puzzles, story, tracker, building, depths)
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
	g.monster.threat_set = 1.0 # these checks are about what it can do at its worst; part_threat.gd has the rest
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
	Reach.online = false # talk to nobody outside
	var parts := OS.get_cmdline_user_args()
	if parts.is_empty():
		parts = PackedStringArray(["maps", "player", "entity", "hunt", "systems", "doors", "finish", "rooms", "kill", "crawl", "puzzles", "story", "tracker", "building", "depths"])
	for part in parts:
		if has_method("_" + part):
			await call("_" + part)
		else: # tests/part_<name>.gd, with a static func run(t) that uses t.g, t.check, t.fresh...
			await load("res://tests/part_%s.gd" % part).run(self)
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
	check(f.boards.all(func(b: SecurityBoard) -> bool: return not b.doors.is_empty()) and f.blast_doors.size() == g.rules.doors + f.airlocks.size() * 2, "%d blast doors, on every board" % g.rules.doors)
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

## Airlocks, catwalks and the emergency lighting.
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
	# Emergency lighting
	g.player.select(Player.Tool.FLASH)
	await frames(60)
	g.player.global_position = f.cell_pos(f.exit_cell)
	m.set_physics_process(true)
	m.global_position = f.cell_pos(f.lair)
	m.state = Monster.S.CHASE
	m.prey = g.player
	m.rage = 0.0
	f.speakers[0].destroy()
	Input.action_press("use_tool")
	await frames(2)
	Input.action_release("use_tool")
	check(g.player.flash_charge == 0.0 and g.overload_left > 4.8 and m.state == Monster.S.STUN, "one press overloads the circuit and stuns the entity")
	check(f.speakers.slice(1).all(func(s: Speaker) -> bool: return s.player.playing and not s.on) and not f.speakers[0].player.playing, "every working speaker blares, without being switched on")
	var at := m.global_position
	var flashes: Array[int] = []
	var was := false
	var dark := 0
	for i in 60 * 5 - 20:
		await frames(1)
		if f.lights_on and not was:
			flashes.append(i)
		was = f.lights_on
		dark += 0 if was else 1
	var fastest := 0
	for i in flashes:
		fastest = maxi(fastest, flashes.filter(func(o: int) -> bool: return o >= i and o < i + 60).size())
	check(flashes.size() >= 7 and dark > 60 and f.beacons.visible == f.lights_on, "all the lights stutter for five seconds (%d times)" % flashes.size())
	check(fastest <= 3, "but never faster than is safe to look at (%d in a second at most)" % fastest)
	check(m.state == Monster.S.STUN and m.global_position.distance_to(at) < 0.01 and m.body.daze > 0.9 and m.rage == 0.0, "it cannot move while it lasts")
	g.use_flash()
	check(g.overload_left < 1.0, "no second one on top")
	check(await until(func() -> bool: return m.state != Monster.S.STUN, 1.5) and m.rage > Tuning.RAGE_TIME.y - 1.0 and m.aggression == 1.0, "and then it is enraged")
	await frames(20)
	check(not f.lights_on and g.overload_left == 0.0 and f.speakers.all(func(s: Speaker) -> bool: return not s.player.playing), "dark and quiet again")
	m.set_physics_process(false)
	Input.action_press("crank")
	await frames(60 * 5)
	check(g.player.flash_charge > 0.1 and g.player.flash_charge < 0.3, "cranking it back up is slow")
	Input.action_release("crank")
	# Lifting the lockdown half-way through one
	g.player.flash_charge = 1.0
	m.set_physics_process(true)
	g.use_flash()
	await frames(30)
	for p in f.panels:
		g.report_hack(p.index, true)
	check(g.hush > 0.0 and g.overload_left == 0.0 and not f.surging and not f.lights_on and m.state == Monster.S.STUN, "the last panel cuts that short")
	g.end_hush()
	check(g.escaping and m.state == Monster.S.STUN, "still stunned if the exit opens meanwhile")
	check(await until(func() -> bool: return m.state == Monster.S.HAVOC, 7.0) and f.lights_on and f.speakers.slice(1).all(func(s: Speaker) -> bool: return s.player.playing), "then it runs wild, and the alarm goes on")
	await frames(10)
	Input.action_press("use_tool")
	await frames(5)
	Input.action_release("use_tool")
	check(g.player.flash_charge == 1.0 and g.overload_left == 0.0, "the alarm has the circuit: no more overloads")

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
	check(g.dread > 0.8 and g.fear.visible and g.player.cam.fov < 70.0 and g.player.cam.fov >= 75.0 - Tuning.DREAD_ZOOM and g.breathing.playing, "tunnel vision, shaking and breathing when it closes in")
	var order := g.fear.get_parent().get_children()
	check(g.grain.visible and order.find(g.fear) < order.find(g.grain) and order.find(g.grain) < order.find(g.hud) and order.find(g.grain) < order.find(g.title), "film grain lies over the fear and under the HUD")
	m.state = Monster.S.WANDER
	m.global_position = g.player.global_position + Vector3(0, 0, -Tuning.HEART_RANGE - 1.0)
	await get_tree().create_timer(3.4).timeout
	g.heartbeat = 0.0
	await frames(5)
	check(not g.breathing.playing and g.heartbeat <= 0.0, "neither heart nor breath gives it away from further off")
	m.global_position = g.player.global_position + Vector3(0, 0, -Tuning.HEART_RANGE + 2.0)
	await frames(5)
	check(g.heartbeat > 0.0, "the heart starts once it is close")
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
	# Practice: part_practice.gd has the rest
	m.set_physics_process(true)
	press(KEY_F1)
	press(KEY_F2)
	check(not g.god and not g.bright, "the function keys do nothing in an ordinary run")
	g.mode = Game.Mode.PRACTICE
	press(KEY_F1)
	press(KEY_F2)
	check(g.god and g.bright and g.sun.visible and not f.lights_on, "F1 invincible, F2 lights")
	m.global_position = g.player.global_position + Vector3(0, 0, -2.0)
	m._told[g.player] = [9.0, 0.0] # no warning needed here
	check(await until(func() -> bool: return g.kill_clock >= 0.0, 3.0), "it still catches you when invincible")
	check(await until(func() -> bool: return g.kill_clock < 0.0 and not g.player.busy, 5.0) and g.state == Game.State.PLAY and g.player.alive and m.global_position.distance_to(g.player.global_position) > 20.0, "but you walk away")
	press(KEY_F3)
	m.global_position = g.player.global_position + Vector3(0, 0, -2.0)
	m.state = Monster.S.WANDER
	m.target = m.global_position
	await frames(30)
	check(g.unseen and m.state != Monster.S.CHASE and g.kill_clock < 0.0, "F3 unseen")
	press(KEY_F1)
	check(not g.god and g.bright and g.unseen, "F1 again turns only itself off")
	press(KEY_F2)
	press(KEY_F3)
	check(not g.bright and not g.unseen and not g.sun.visible, "and so do the others")
	g.mode = Game.Mode.ESCAPE
	# For real
	for n in Sfx.get_children(): # the last kill may still be ringing: sound runs in real time, the test does not
		n.free()
	m.global_position = g.player.global_position + Vector3(0, 0, -2.0) # it may have wandered off meanwhile
	m.state = Monster.S.WANDER
	m.leap = -1.0
	m.stalk_rest = 1e9 # or it may choose to stand there and wait
	m._told[g.player] = [9.0, 0.0] # or walk off while it gives its warning
	check(await until(func() -> bool: return g.state == Game.State.DEAD, 5.0), "then it is real")
	check(g.kill_clock < 0.5 and m.state == Monster.S.KILL, "the kill plays out after the run ends")
	check(_playing("kill_seize") and not _playing("kill_slam") and g.held_breath == 1.0, "every other sound stops as it seizes you")
	check(await until(func() -> bool: return g.kill_clock >= Tuning.KILL_SLAM + 0.04, 1.0) and _playing("kill_slam") and not _playing("kill_strike") and g.player.cam.global_position.y < 0.45, "it throws you on the floor")
	check(await until(func() -> bool: return g.kill_clock >= KillScene.strike(g.kill_slow) - 0.05, 3.0) and not _playing("kill_strike"), "looks at you")
	var mouth_at := m.body.mouth()
	check(g.player.cam.global_position.distance_to(mouth_at) < 0.8 and (-g.player.cam.global_basis.z).dot(g.player.cam.global_position.direction_to(mouth_at)) > 0.85, "right in your face")
	check(await until(func() -> bool: return KillScene.black(g.kill_clock, g.kill_slow), 2.0) and _playing("kill_strike") and _playing("kill_screech"), "and strikes, screeching")
	check(await until(func() -> bool: return g.kill_clock > Tuning.KILL_TIME, 4.0), "to the end")
	g.start()
	await frames(5)
	check(g.kill_clock < 0.0 and g.state == Game.State.PLAY and g.dread < 0.1, "and a new run starts clean")

func _playing(id: String) -> bool:
	return Sfx.get_children().any(func(n: Node) -> bool: return n is AudioStreamPlayer and n.playing and n.stream == Sfx.stream(id))

func _maps() -> void:
	var ok := true
	var sizes := {}
	var shafts := 0
	var locks := 0
	var cell_count := 0
	var tunnel_count := 0
	for i in 42:
		if g:
			g.level = i % Levels.ALL.size()
		await fresh()
		var f := g.facility
		sizes[f.bounds().size] = true
		var start := f.cell_pos(f.exit_cell)
		var connected := f.cells.all(func(c: Vector2i) -> bool: return not f.path_cells(start, f.cell_pos(c)).is_empty())
		var offices: bool = f.boards.size() == g.rules.offices and f.boards.all(func(b: SecurityBoard) -> bool: return f.in_office(b.global_position))
		var wired := f.boards.reduce(func(n: int, b: SecurityBoard) -> int: return n + b.speakers.size(), 0) as int
		shafts += f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.SHAFT).size()
		locks += f.airlocks.size()
		cell_count += f.cells.size()
		for kind: int in [Facility.Kind.GENERATOR, Facility.Kind.COOLANT, Facility.Kind.LOBBY]:
			if f.rooms.any(func(r: Facility.Room) -> bool: return r.kind == kind) != (kind != Facility.Kind.GENERATOR or g.rules.generator):
				ok = false
				print("  none, or one too many: ", Facility.KIND_NAMES[kind])
		for room in f.rooms: # catwalks and lobbies have to lead somewhere
			var doors := 0
			for c in f.cells:
				if f.room_of[c] >= 0 and f.rooms[f.room_of[c]] == room:
					doors += f.ways(c).filter(func(n: Vector2i) -> bool: return f.room_of[n] != f.room_of[c]).size()
			if doors < {Facility.Kind.GENERATOR: 3, Facility.Kind.SHAFT: 2, Facility.Kind.LOBBY: 2}.get(room.kind, 1):
				ok = false
				print("  dead end: ", Facility.KIND_NAMES[room.kind], " with ", doors)
		tunnel_count += f.tunnels.size()
		if f.path_distance(start, f.cell_pos(f.lair)) < 40.0:
			ok = false
			print("  lair too close")
		if not connected or not offices or f.panels.size() != g.rules.panels or wired != f.speakers.size():
			ok = false
			print("  bad map: connected %s, offices %s" % [connected, offices])
		if i < 12:
			for n: Node3D in get_tree().get_nodes_in_group("interactable"):
				if n is BlastDoor or n is CloneLab.Intake or n is CrawlHatch: # no use alone (see part_cloning.gd), or underfoot (part_crawlways.gd)
					continue
				g.player.global_position = f.cell_pos(f.cell_of(n.global_position))
				g.player.look_at(Vector3(n.global_position.x, 0, n.global_position.z))
				await frames(1)
				if n is CrawlHatch and n.below: # its own floor
					g.player.global_position = n.global_position
					g.player.cam.position.y = g.player.eyes()
				else:
					g.player.cam.position.y = 1.6
				if n is CrawlHatch: # anything else in view comes first, but you can turn away from it
					for turn in 8:
						if g.player.find_interactable() != n:
							g.player.rotation.y += TAU / 8
				if g.player.find_interactable() != n:
					ok = false
					print("  cannot reach ", n)
	check(ok, "42 maps, easy to hard: connected, with the offices and panels they should have, everything reachable")
	check(shafts >= 42 and locks >= 42, "every map has a shaft; %d airlocks in 42 maps" % locks)
	check(tunnel_count >= 120, "%d tunnel cells in 42 maps" % tunnel_count)
	check(sizes.size() > 10, "outlines vary (%d different sizes, %d cells on average)" % [sizes.size(), cell_count / 42])

## The entity's chamber and its deck, and whether the lidar reads what you see.
func _building() -> void:
	var ok := true
	var outlets := 0
	var on_skin := 0
	var behind := 0
	var glowing := 0
	var spill := 0
	for i in 20:
		await fresh()
		var f := g.facility
		g.monster.set_physics_process(false)
		g.player.set_physics_process(false)
		var decks := f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.OBSERVATION)
		if decks.size() != 1 or f.windows.size() != 2:
			ok = false
			print("  no deck")
			continue
		var start := f.cell_pos(f.exit_cell)
		var deck: Rect2i = decks[0].rect
		for x in deck.size.x:
			for y in deck.size.y:
				var c := deck.position + Vector2i(x, y)
				if f.route(start, f.cell_pos(c)).is_empty():
					ok = false
					print("  deck cut off")
				outlets += f.ways(c).filter(func(n: Vector2i) -> bool: return f.room_of[n] < 0).size()
		if f.cell_of(g.monster.global_position) != f.lair:
			ok = false
			print("  the entity does not start in its chamber")
		# Every way through the chamber and the deck can really be walked.
		var space := g.get_world_3d().direct_space_state
		var me := CapsuleShape3D.new()
		me.radius = 0.35
		me.height = 1.7
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = me
		q.collision_mask = 1
		for c in f.cells:
			if f.kind_at(c) not in [Facility.Kind.CONTAINMENT, Facility.Kind.OBSERVATION]:
				continue
			for n in f.ways(c):
				for step in 9:
					q.transform = Transform3D(Basis(), f.cell_pos(c).lerp(f.cell_pos(n), step / 8.0) + Vector3.UP * 0.87)
					var hits := space.intersect_shape(q, 4).filter(func(h: Dictionary) -> bool: return not h.collider is BlastDoor)
					if not hits.is_empty():
						ok = false
						print("  blocked at ", q.transform.origin, " in ", Facility.KIND_NAMES[f.kind_at(c)], " by ", hits[0].collider.position)
		# The tracker: within arm's reach of the middle of the cage, and in plain sight
		var eye := f.cell_pos(f.lair) + Vector3.UP * 1.6
		var gap := f.tracker_spot - f.cell_pos(f.lair)
		if Vector2(gap.x, gap.z).length() > 2.2 or space.intersect_ray(PhysicsRayQueryParameters3D.create(eye, f.tracker_spot, 1)):
			ok = false
			print("  tracker out of reach")
		if f.tunnels.is_empty():
			continue # a rare map has no room for one
		# Dots in a tunnel and in the chamber land on the lining, not on what is behind it
		var t: Vector2i = f.tunnels.keys()[0]
		var way := Vector3(f.tunnels[t].x, 0, f.tunnels[t].y)
		var lidar := g.player.lidar
		for spot: Array in [[f.cell_pos(t), way.cross(Vector3.UP), Facility.TUNNEL_W / 2 + 0.1], [f.cell_pos(f.lair - f.deck_way), -Vector3(f.deck_way.x, 0, f.deck_way.y), Facility.CELL / 2 - Facility.WALL_T / 2]]:
			var toward := Vector2i(roundi(spot[1].x), roundi(spot[1].z))
			if not f.wall_dirs(f.cell_of(spot[0])).has(toward):
				continue # a doorway there
			g.player.global_position = spot[0]
			g.player.look_at(spot[0] + spot[1])
			await frames(1)
			lidar.count = 0
			lidar.next = 0
			lidar.spread = 0.5
			for b in 200:
				lidar._fire()
			for p in lidar.pos.slice(0, lidar.count):
				if (p - spot[0]).dot(spot[1]) > spot[2] - 0.001: # on the plain wall at the back
					behind += 1
				else:
					on_skin += 1
		# Scenery gives no light; no strip can shine as far as another room
		for m: MeshInstance3D in f.find_children("*", "MeshInstance3D", true, false):
			var owner_node := m.get_parent()
			if owner_node is SecurityBoard or owner_node is Panel3D or owner_node is Battery or f.outside.is_ancestor_of(m) or f.beacons.is_ancestor_of(m) or f.ranging.is_ancestor_of(m) or f.clone_lab.is_ancestor_of(m) or owner_node == f or owner_node == f.strips:
				continue
			for s in m.mesh.get_surface_count():
				var mat := m.material_override if m.material_override else m.mesh.surface_get_material(s)
				if mat is ShaderMaterial and mat.shader.resource_path.ends_with("crt.gdshader") or mat is StandardMaterial3D and mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
					glowing += 1
					print("  switched on: ", owner_node, " ", owner_node.get_script(), " at ", m.global_position)
		for l in f.get_children():
			if l is AreaLight3D:
				var room: Rect2i = f.rooms[f.room_of[f.cell_of(l.position - l.basis.z * 0.3)]].rect
				var end: Vector3 = l.basis.x.abs() * (l.area_size.x / 2 + l.area_range - 0.01)
				for p: Vector3 in [l.position + end, l.position - end]:
					if not room.has_point(Vector2i(floori(p.x / Facility.CELL), floori(p.z / Facility.CELL))):
						spill += 1
	check(ok, "20 maps: the chamber and its deck can be reached and walked, the tracker taken")
	check(outlets >= 3, "the deck sometimes has its own way out (%d doors in 20 maps)" % outlets)
	check(behind < on_skin / 100 and on_skin > 6000, "dots land on tunnel linings and clad walls (%d, and %d on bare wall)" % [on_skin, behind])
	check(glowing == 0, "no scenery is switched on")
	check(spill == 0, "light strips end before the next room")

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
	check(heard.size() == 1 and heard[0] > 8.0 and heard[0] < 10.0, "crouching into a wall is a thud, half as loud as walking into it")
	heard.clear()
	g.player.global_position = start + Vector3(0, 0, -2)
	g.player.rotation.y = PI / 2 - 1.2
	await frames(150)
	check(heard.is_empty(), "but crouched you can brush along one")
	g.player.rotation.y = PI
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
	g.message = ""
	Input.action_press("crouch")
	Input.action_press("forward")
	var waded := await until(func() -> bool: return range(1, 5).any(func(i: int) -> bool: return _playing("wade%d" % i)), 2.0)
	await frames(60)
	check(heard.has(Tuning.NOISE_PUDDLE), "puddles are noisy even when crouching")
	check(waded and g.message == "", "you hear yourself wade, and nobody explains it")
	g.message = ""
	Input.action_release("crouch")
	g.player.global_position = Vector3(start.x, 0, start.z - 3)
	check(await until(func() -> bool: return ["splash", "splash2", "splash3", "splash4"].any(func(id: String) -> bool: return _playing(id)), 2.0) and g.message == "", "walking splashes")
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
	g.player.look_at(Vector3(g.monster.global_position.x, 0, g.monster.global_position.z))
	await frames(60 * 4)
	check(g.player.radar.shows(g.monster.global_position, 2.0) and g.player.radar.battery < Tuning.RADAR_START_BATTERY, "radar finds heartbeats and drains")
	Input.action_release("use_tool")

func _entity() -> void:
	await fresh()
	g.player.set_physics_process(false)
	var f := g.facility
	var m := g.monster.global_position
	g.monster.state = Monster.S.WANDER
	g.monster.aggression = 0.0
	NoiseBus.emit_noise(m + Vector3(20, 0, 0), 12.0)
	check(g.monster.state == Monster.S.WANDER, "quiet noise far away is ignored")
	var close_by := m + Vector3(8, 0, 0)
	for way: Vector3 in [Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]: # not in the echo test chamber
		if f.dead_air(close_by):
			close_by = m + way * 8.0
	NoiseBus.emit_noise(close_by, 12.0)
	check(g.monster.state == Monster.S.INVESTIGATE and g.monster.aggression < 0.2, "first noise: slow approach")
	for i in 8:
		NoiseBus.emit_noise(close_by, 12.0)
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
	g.unseen = true # it may be put down right beside the player
	g.monster.global_position = _cell_at(near.global_position, 24.0)
	g.request_speaker(near.index, true)
	await frames(2)
	check(g.monster.state == Monster.S.LURED, "nearby speaker lures it")
	check(await until(func() -> bool: return panel.dead and near.dead, 15.0), "lured entity destroys speaker and panel")
	var far: Speaker = f.speakers.filter(func(s: Speaker) -> bool: return not s.dead)[0]
	var best := f.cells[0]
	for c in f.cells:
		if not f.dead_air(f.cell_pos(c)) and f.path_distance(f.cell_pos(c), far.global_position) > f.path_distance(f.cell_pos(best), far.global_position):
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
	check(m.state == Monster.S.STALK, "it starts to stalk")
	check(_radar_looks(8) == 8, "and the radar still gets it every time the beam crosses it")
	g.player.alive = false # let it settle without noticing anybody
	var goal := m.target
	check(await until(func() -> bool: return m.global_position.distance_to(goal) < 0.5, 28.0), "it comes to wait beside you")
	NoiseBus.emit_noise(m.global_position + Vector3(4, 0, 0), 15.0)
	check(m.state == Monster.S.STALK, "a noise does not make it give itself away")
	m.timer = 0.0
	await frames(3)
	check(m.state == Monster.S.WANDER and m.stalk_rest > 20.0, "then it gives up")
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
	m.threat_set = -1.0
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
	check(visits > 100 * Tuning.WANDER_OFFICE, "it checks the offices (%d of 200 trips)" % visits)
	g.player.alive = true
	# Sprinting away down a straight hall
	for delay: float in [0.3, 1.6]:
		var caught := 0
		for go in 12: # partly luck: the late one catches about 72% (52 of 72 tries)
			if await _sprint_away(delay):
				caught += 1
		check(caught <= 3 if delay < 1.0 else caught >= 5, "sprint after %.1f s: caught %d of 12 times" % [delay, caught])

## How many of this many crossings of the beam find the entity, while it scurries about in front.
func _radar_looks(looks: int) -> int:
	var r := g.player.radar
	var m := g.monster
	var home := m.global_position
	var found := 0
	r.rake = 0.0
	r._done.clear()
	for n in looks:
		r.echoes.clear()
		r.battery = 1.0
		var side := int(r.rake)
		var i := 0
		while int(r.rake) == side:
			i += 1
			var a := sin(i * 0.3 + n) * deg_to_rad(Tuning.RADAR_CONE) * 0.45 # with the beam, and against it
			m.global_position = g.player.global_transform * (Vector3(sin(a), 0, -cos(a)) * 12.0)
			r.tick(1.0 / 60.0, true)
		if r.echoes.any(func(e: Dictionary) -> bool: return e.kind == Radar.PULSE and absf(r.distance(e) - 12.0) < 1.0):
			found += 1
	m.global_position = home
	r.echoes.clear()
	return found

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
	check(g.raining and await until(func() -> bool: return f.deluge.laid, 5.0) and f.deluge.puddles.size() >= 100, "sprinklers leave puddles (%d)" % f.deluge.puddles.size())
	var before := f.get_children().filter(func(n: Node) -> bool: return n is StaticBody3D and n.collision_layer == 8 and not n.is_in_group("mist")).size()
	g.break_system("ventilation")
	var clouds := f.get_children().filter(func(n: Node) -> bool: return n is StaticBody3D and n.collision_layer == 8 and not n.is_in_group("mist"))
	check(before == 0 and clouds.size() >= 3, "ventilation makes smoke (%d clouds)" % clouds.size())
	# Scan through a cloud: nothing behind it may show up.
	g.raining = false # or a few beams would meet a drop first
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
		if g.broken.keys() != ["sprinklers"] or g.events.lights_broken or g.events.door_faults > 0: # those come on by themselves, with one panel left
			broke += 100
		for k in 5:
			f.panels[0].cooldown = 0.0
			g.open_hack(f.panels[0])
			g.hack.phase = g.hack.zone + (0.4 if g.hack.zone < 0.5 else -0.4)
			g.hack.press()
			if k == 0 and (f.panels[0].cooldown < 19.0 or g.player.busy):
				check(false, "failed hack locks the panel")
		if g.broken.size() > 1:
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
	g.end_hush() # part_hush.gd has what comes before
	check(g.escaping and f.lights_on and f.speakers.all(func(s: Speaker) -> bool: return s.on), "last panel: door, lights, speakers")
	check(g.monster.state == Monster.S.STUN, "and the entity is stunned")
	g.monster.set_physics_process(true)
	g.monster.timer = 0.0
	g.monster.global_position = _cell_at(f.cell_pos(f.exit_cell), 20.0)
	g.unseen = true
	var been := {}
	var stood := 0
	var longest := 0
	var last := g.monster.global_position
	var spree := 0
	for i in 60 * 45:
		await frames(1)
		var in_room: int = f.room_of.get(f.cell_of(g.monster.global_position), -1)
		if in_room >= 0:
			been[in_room] = true
		if g.monster.state == Monster.S.FRENZY:
			spree += 1
		stood = stood + 1 if g.monster.global_position.distance_to(last) < 0.005 else 0
		longest = maxi(longest, stood)
		last = g.monster.global_position
	print("  %d rooms in 45 s, %.0f s of it throwing itself about, still for %.1f s at most" % [been.size(), spree / 60.0, longest / 60.0])
	check(been.size() >= 3 and spree > 60 and longest < 60 * 3, "the entity wrecks one room after another, and does not sit by the exit") # which rooms: part_haunt.gd
	g.unseen = false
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
	g.monster._told[g.player] = [9.0, 0.0] # they have heard it coming
	check(await until(func() -> bool: return g.state == Game.State.DEAD, 6.0), "being caught ends the run")
	g.to_menu()
	await frames(3)
	check(g.state == Game.State.MENU and g.world == null, "back to the menu")

func _cell_at(from: Vector3, d: float) -> Vector3:
	for c in g.facility.cells:
		if g.facility.dead_air(g.facility.cell_pos(c)):
			continue # it hears no speakers from in there
		if is_equal_approx(g.facility.path_distance(g.facility.cell_pos(c), from), d):
			return g.facility.cell_pos(c)
	return from

## On all fours, over every surface, and blind.
func _crawl() -> void:
	var used := {}
	var worst := 0.0
	var tallest := 0.0
	var clicks := [0, 0] # loud enough to hear, and while stalking
	var moves := {"changes": 0, "leaps": 0, "secs": 0.0}
	for map in 6:
		await fresh()
		var f := g.facility
		var m := g.monster
		g.player.set_physics_process(false)
		g.player.alive = false
		g.world.child_entered_tree.connect(func(n: Node) -> void:
			await get_tree().process_frame
			if is_instance_valid(n) and n is AudioStreamPlayer3D and n.stream in [Sfx.stream("click"), Sfx.stream("clicks")]:
				clicks[1 if m.state == Monster.S.STALK else 0] += 1)
		for trip in 5:
			m.state = Monster.S.INVESTIGATE
			m.aggression = 0.7
			m.target = f.cell_pos(f.random_cell())
			var on := m.surface
			var leaping := false
			for i in 60 * 12:
				await get_tree().physics_frame
				moves.secs += 1.0 / 60.0
				if m.surface != on:
					moves.changes += 1
					on = m.surface
				if (m.leap >= 0.0) != leaping:
					leaping = not leaping
					moves.leaps += 1 if leaping else 0
				var still := absf(angle_difference(m.body.climb, [0.0, PI, PI / 2, -PI / 2][m.surface])) < 0.05
				if still:
					used[m.surface] = used.get(m.surface, 0) + 1
				if i % 20 == 0 and still:
					for h: Array in m.body.hulls: # no part of it far through floor or ceiling
						var part: Vector3 = h[1].global_transform * _middle(h[1].shape)
						var y := part.y
						if maxf(-y, y - 3.0) > maxf(worst, 0.15):
							print("  %.2f m out: bone %s, surface %d, leap %.2f, up %.2f" % [maxf(-y, y - 3.0), m.body.skel.get_bone_name(h[0]), m.surface, m.leap, m.body.up])
						worst = maxf(worst, maxf(-y, y - 3.0))
						if m.surface == 0 and m.leap < 0.0:
							tallest = maxf(tallest, y)
				if m.state != Monster.S.INVESTIGATE:
					break
	print("  frames on floor, ceiling, right wall, left wall: ", used)
	var on_walls: int = used.get(2, 0) + used.get(3, 0)
	print("  %d changes of surface and %d leaps in %d s" % [moves.changes, moves.leaps, moves.secs])
	check(used.get(0, 0) > (used.get(1, 0) + on_walls), "but mostly on the floor")
	check(moves.changes < moves.secs / 5.0, "and does not keep changing")
	check(moves.leaps > 2, "leaps now and then as it goes")
	check(used.get(1, 0) > 60, "takes to the ceiling now and then")
	await _walls()
	check(worst < 0.2 and tallest < 1.75, "stays inside the hallway (%.2f m out at worst) and low (%.2f m)" % [worst, tallest]) # its head is highest when it stops to listen
	check(clicks[0] <= moves.secs / 15.0 and clicks[1] == 0, "hardly ever clicks aloud (%d times)" % clicks[0])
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
	m._told[g.player] = [9.0, 0.0] # they have heard it coming
	await frames(15)
	check(m.state == Monster.S.WANDER, "between clicks it does not know")
	check(await until(func() -> bool: return m.state == Monster.S.CHASE, 1.0), "then it clicks, and does")
	await _pounce()

## Beside a wall it can use, it climbs on, and comes down where the wall ends.
func _walls() -> void:
	var f := g.facility
	var m := g.monster
	for side: int in [2, 3]:
		var done := false
		for c in f.cells:
			for d: Vector2i in Facility.DIRS:
				if done or not f.is_open(c, c + d) or f.is_door(c, c + d):
					continue
				m.leap = -1.0
				m.surface = 0
				m.body.climb = 0.0
				m.global_position = f.cell_pos(c)
				m.rotation.y = atan2(-d.x, -d.y)
				if m._wall_run(side) < 2 or m._wall_run(5 - side) >= 2:
					continue
				done = true
				m.state = Monster.S.INVESTIGATE
				m.target = f.cell_pos(c + d)
				m.surface_time = 0.0
				m.leap_wait = 9.0
				await frames(3)
				check(m.surface == side, "climbs the %s wall" % ("right" if side == 2 else "left"))
				await until(func() -> bool: return m.surface == 0, 20.0)
				check(m.surface == 0 and m.surface_time > Tuning.SURFACE_FLOOR.x - 1.0, "then stays down for a while")
		if not done:
			print("  no wall on this map to climb on side %d" % side)

## Hunch, fly, land: past anybody who steps aside, and never through a door.
func _pounce() -> void:
	for dodge: bool in [false, true]:
		await fresh()
		var m := g.monster
		var start := g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, -4)
		g.player.set_physics_process(false)
		g.player.global_position = start
		m.global_position = start + Vector3(0, 0, -4.8)
		m.rotation.y = PI
		m.state = Monster.S.CHASE
		m.prey = g.player
		m.last_seen = start
		m.unseen = 0.0
		m.chasing = 1.0
		m.leap_wait = 0.0
		m.surface = 0
		check(await until(func() -> bool: return m.leap >= Tuning.LEAP_WIND, 1.5), "it hunches and springs")
		if dodge: # it has already chosen where to land
			g.player.global_position += Vector3(1.4, 0, 0)
		var high := [0.0]
		await until(func() -> bool:
			high[0] = maxf(high[0], m.body.position.y)
			return m.leap < 0.0 or g.kill_clock >= 0.0, 2.5)
		if dodge:
			check(high[0] > 0.6 and g.player.alive, "a step aside and it sails past (%.2f m up)" % high[0])
		else:
			check(not g.player.alive, "stand still and it lands on you")
	await fresh()
	var f := g.facility
	var bad := 0
	for d in f.blast_doors:
		if d.closed and g.monster._leapable(d.cells[0], d.cells[1]):
			bad += 1
	for c: Vector2i in f.tunnels:
		for n in f.ways(c):
			if g.monster._leapable(n, c):
				bad += 1
	check(bad == 0, "never leaps at a closed door or into a tunnel")
	# The collar
	var m := g.monster
	g.player.set_physics_process(false)
	g.player.alive = false
	m.aggression = 0.0
	m.sound_tracker(false)
	await frames(int(Tuning.TRACKER_TIME * 60) + 10)
	check(m.aggression == 1.0 and m.rage > 0.0 and m.blaring <= 0.0 and m.body.collar.visible, "its collar blares, and it is furious")
	m.sound_tracker(true)
	await frames(int(Tuning.TRACKER_TIME * 60) + 10)
	check(not m.body.collar.visible, "the last time it rips the collar off")
	m.sound_tracker(false)
	check(m.blaring <= 0.0, "and there is nothing left to set off")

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
	p.puzzle = HackUI.Kind.TUMBLER
	g.open_hack(p)
	var before := h.left
	press(KEY_SPACE) # it never starts on the gate
	check(h.visible and h.lock == 0 and h.left < before - 3.0, "a wrong mark on the tumbler costs time")
	press(KEY_ESCAPE)
	check(not h.visible and p.cooldown == 0.0, "and backing away is free")
	_tumbler(p)

## The tumbler lock, stepped by hand so that hundreds fit in a moment.
func _tumbler(p: Panel3D) -> void:
	var h := g.hack
	h.set_process(false)
	var step := 1.0 / 60.0
	var opened := 0
	var slowest := 99.0
	for go in 200: # somebody who sees the needle leap a quarter of a second late
		g.open_hack(p)
		var way := "right" if randf() < 0.5 else "left"
		var seen := 0
		var solved := false
		while h.left > 0.1 and not solved:
			var leaps := h.trace.slice(-6).count(1.0) > 0 or Array(h.trace.slice(-6)).any(func(v: float) -> bool: return absf(v) > HackUI.BREAKS)
			seen = seen + 1 if leaps else 0
			Input.action_release("left")
			Input.action_release("right")
			if seen < 15:
				Input.action_press(way)
			elif absf(h.trace[-1]) > HackUI.BREAKS and absf(h.spin) < 1.0:
				solved = h.lock == h.locks() - 1
				if not solved:
					h.press()
				seen = 0
			elif absf(h.trace[-1]) <= HackUI.BREAKS and absf(h.spin) < 1.0: # went past: back the other way
				way = "left" if way == "right" else "right"
				seen = 0
			h._process(step)
		opened += int(solved)
		slowest = minf(slowest, h.left)
		h.close()
	Input.action_release("left")
	Input.action_release("right")
	check(opened == 200 and slowest < 18.0 and HackUI.Kind.TUMBLER == 3, "the tumbler always opens for slow reactions (%d of 200, %.1f s to spare at worst)" % [opened, slowest])
	var lucky := 0
	for go in 300: # turning steadily and hammering Space
		g.open_hack(p)
		Input.action_press("right")
		var n := 0
		while h.left > 0.1:
			h._process(step)
			n += 1
			if n % 8 == 0:
				if h.lock == h.locks() - 1 and h._marks_from(h.gate) < HackUI.GATE_HALF:
					lucky += 1
					break
				h.press()
		h.close()
	Input.action_release("right")
	check(lucky <= 6, "hammering it does not work (%d of 300)" % lucky)
	# Too fast is loud, and shows nothing even on the gate
	g.open_hack(p)
	var heard := []
	var ear := func(_pos: Vector3, radius: float, _by: bool) -> void: heard.append(radius)
	NoiseBus.noise_made.connect(ear)
	Input.action_press("right")
	for i in 60:
		h._process(step)
	var quiet := heard.is_empty()
	Input.action_press("sprint")
	for i in 60:
		h._process(step)
	Input.action_release("sprint")
	Input.action_release("right")
	h.dial = h.gate
	check(quiet and heard.has(Tuning.NOISE_TUMBLER) and h.too_fast() and h.reading() < HackUI.BREAKS, "spinning it is loud and blind, turning it is neither")
	NoiseBus.noise_made.disconnect(ear)
	h.spin = 0.0
	h.dial = h.gate - 20.0
	var from := h.dial
	var nudge := InputEventMouseMotion.new()
	nudge.relative = Vector2(50, 0)
	h._unhandled_input(nudge)
	h._process(step)
	check(absf(wrapf(h.dial - from, -50, 50) - 50 * Tuning.TUMBLER_MOUSE) < 0.01, "the mouse turns it too")
	h.close()
	h.set_process(true)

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
		HackUI.Kind.TUMBLER:
			Input.action_press("right")
			if h.trace.size() and absf(h.trace[-1]) > HackUI.BREAKS:
				press(KEY_SPACE)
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
	for i in Title.ITEMS.find("CONTROLS"):
		press(KEY_S)
	press(KEY_ENTER)
	check(g.options.page == OptionsUI.Page.CONTROLS and g.state == Game.State.MENU, "S and Enter reach the controls page")
	press(KEY_ESCAPE)
	for i in Title.ITEMS.find("CONTROLS"):
		press(KEY_W)
	check(g.options.page == OptionsUI.Page.NONE and g.title.choice == 0, "and back up to PLAY")
	press(KEY_ENTER) # PLAY, then how, and then how hard
	press(KEY_ENTER)
	press(KEY_ENTER)
	check(g.state == Game.State.INTRO and g.title.backdrop == null, "Enter starts the opening scene")
	var f := g.facility
	var start := f.cell_pos(f.exit_cell)
	var lair := g.monster.global_position
	await frames(10)
	check(f.outside.visible and f.kind_at(f.cell_of(g.player.global_position)) == Facility.Kind.DEVICES, "in the device room, with the hatch still open")
	check(await until(func() -> bool: return g.intro.clock > Intro.SHUT + 0.6, 20.0) and f.outside.visible and f.door.rotation.y > Facility.HATCH_OPEN and g.intro.rush > 0.95 and g.player.global_position.z < start.z, "still running flat out as it closes")
	check(await until(func() -> bool: return g.intro.clock > Intro.HIT, 3.0) and g.player.global_position.z > start.z + 0.8 and g.intro.shock > 0.8, "it shuts in your face")
	check(await until(func() -> bool: return g.intro.clock > Intro.SLAM + 0.1, 8.0) and not f.outside.visible and f.door.rotation.y == 0.0, "it slams shut")
	# Nobody ends up inside anything, wherever they stood in co-op
	var clear := true
	var jumped := 0.0
	for i in int(Intro.END * 60):
		var d := Intro.distance(i / 60.0)
		clear = clear and d < Intro.START + 1.1 # the hatch wheel is 1.6 m past the middle of the cell
		jumped = maxf(jumped, absf(Intro.distance((i + 1) / 60.0) - d))
	check(clear and jumped < 0.12 and is_equal_approx(Intro.distance(Intro.TURN), Intro.START), "never through the hatch, no jumps, and back in place before turning")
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

func click() -> void:
	Input.action_press("use_tool")
	await frames(2)
	Input.action_release("use_tool")
	await frames(2)

func _tracker() -> void:
	await fresh()
	g.monster.set_physics_process(false)
	var f := g.facility
	var p := g.player
	# In reach of somebody standing in the chamber, and not in the way
	var t := g.tracker
	check(t != null and g.tracker_holder == 0 and f.kind_at(f.cell_of(t.global_position)) == Facility.Kind.CONTAINMENT, "the tracker lies in the entity's chamber")
	g.monster.global_position = f.cell_pos(f.exit_cell)
	press(KEY_4)
	check(p.tool == Player.Tool.LIDAR, "4 does nothing before you have it")
	var seen := {}
	for i in 6:
		press(KEY_Q)
		seen[p.tool] = true
	check(not seen.has(Player.Tool.TRACKER) and seen.size() == 3, "Q skips it too")
	await click()
	g._tracker_pressed()
	check(g.tracker_uses == Tuning.TRACKER_USES and g.tracker_left == 0.0, "nobody can set the collar off without it")
	var from := Vector3.INF
	for i in 24: # some side of it has room to stand
		var at := t.global_position * Vector3(1, 0, 1) + Vector3.FORWARD.rotated(Vector3.UP, i * TAU / 24) * 1.1
		await face(t, at)
		if p.global_position.distance_to(at) < 0.05 and p.find_interactable() == t:
			from = at
			break
	check(from != Vector3.INF, "you can stand beside it and reach it")
	press(KEY_E)
	check(g.tracker == null and p.has_tracker(), "E picks it up")
	g.request_tracker()
	check(g.tracker_holder == 1 and g.tracker == null, "asking again for a tracker that is gone does nothing")
	press(KEY_4)
	check(p.tool == Player.Tool.TRACKER, "5 holds it")
	press(KEY_Q)
	check(p.tool == Player.Tool.LIDAR, "Q goes on from it")
	for i in 3:
		press(KEY_Q)
	check(p.tool == Player.Tool.TRACKER, "and comes round to it")
	await frames(60)
	# Holding the button is one use; pressing again while it sounds is none
	Input.action_press("use_tool")
	await frames(30)
	check(g.tracker_uses == 2 and g.tracker_left > 4.0, "a click sets the collar off")
	Input.action_release("use_tool")
	await frames(2)
	await click()
	g._tracker_pressed.rpc_id(1)
	check(g.tracker_uses == 2, "no second use while it sounds")
	await until(func() -> bool: return g.tracker_left <= 0.0, 6.0)
	Input.action_press("use_tool")
	await frames(2)
	Input.action_release("use_tool")
	check(g.tracker_uses == 1, "ready again afterwards")
	await until(func() -> bool: return g.tracker_left <= 0.0, 6.0)
	g.message = "" # the label from picking it up
	await click()
	check(g.tracker_uses == 0 and g.tracker_left > 0.0, "the third use still sounds")
	await until(func() -> bool: return g.tracker_left <= 0.0, 6.0)
	check(_playing("collar_lost") and g.message == "", "then the collar is heard to go")
	await click()
	g._tracker_pressed.rpc_id(1)
	check(g.tracker_uses == 0 and g.tracker_left == 0.0, "a fourth use does nothing")
	p.select(Player.Tool.LIDAR)
	for i in 3:
		press(KEY_Q)
	check(p.tool == Player.Tool.LIDAR, "Q skips a dead tracker")
	# A dead teammate drops it, uses and all
	await fresh()
	g.monster.set_physics_process(false)
	f = g.facility
	p = g.player
	check(g.tracker != null and g.tracker_uses == Tuning.TRACKER_USES and not p.has_tracker(), "a new run starts with a new tracker")
	var mate := Player.new()
	mate.game = g
	mate.peer_id = 2
	mate.number = 2
	mate.local = false
	g.players[2] = mate
	g.world.add_child(mate)
	mate.set_physics_process(false)
	mate.global_position = f.cell_pos(f.exit_cell + Vector2i.UP)
	g._tracker_taken(2)
	g._tracker_pressed.rpc_id(1)
	check(g.tracker_uses == 3, "only whoever holds it can use it")
	g._tracker_sounds(2)
	g.catch_player(mate)
	check(g.state == Game.State.PLAY and g.tracker != null and g.tracker.global_position.distance_to(mate.global_position) < 0.1 and g.tracker_holder == 0, "a dead player drops it where they died")
	p.global_position = mate.global_position + Vector3(0, 0, 1.2)
	p.rotation = Vector3.ZERO
	await frames(2)
	press(KEY_E)
	check(p.has_tracker() and g.tracker_uses == 2, "a teammate takes it, with the uses it had left")
	# Not during the escape
	g.tracker_left = 0.0
	g.escaping = true
	g._tracker_pressed.rpc_id(1)
	check(g.tracker_uses == 2 and g.tracker_left == 0.0 and _playing("tracker_dead"), "it is jammed during the escape")
	g.escaping = false
	g.god = true
	g._tracker_pressed.rpc_id(1)
	check(g.tracker_uses == 1 and g.tracker_left > 0.0, "being invincible saves none of its uses")
	g.god = false
	# Late requests, once the run is over
	g.tracker_left = 0.0
	g.catch_player(p)
	g.request_tracker()
	g._tracker_pressed.rpc_id(1)
	check(g.state == Game.State.DEAD and g.tracker_holder == 0 and g.tracker_left == 0.0, "requests after the run do nothing")

## The echo test chamber.
func _depths() -> void:
	var ok := true
	for go in 12:
		await fresh()
		var f := g.facility
		g.monster.set_physics_process(false)
		g.player.set_physics_process(false)
		var still := f.cells.filter(func(c: Vector2i) -> bool: return f.kind_at(c) == Facility.Kind.ANECHOIC)
		if still.size() < 6 or f.batteries.size() != g.rules.batteries:
			ok = false
			print("  missing: %d cells" % still.size())
		# Every way through it can be walked
		var space := g.get_world_3d().direct_space_state
		var me := CapsuleShape3D.new()
		me.radius = 0.35
		me.height = 1.7
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = me
		q.collision_mask = 1
		for c: Vector2i in still:
			for n in f.ways(c):
				for step in 41:
					var p := f.cell_pos(c).lerp(f.cell_pos(n), step / 40.0)
					q.transform = Transform3D(Basis(), p + Vector3.UP * 0.87)
					if not space.intersect_shape(q, 2).filter(func(h: Dictionary) -> bool: return not h.collider is BlastDoor).is_empty():
						ok = false
						print("  blocked in ", Facility.KIND_NAMES[f.kind_at(c)], " at ", p)
						break
	check(ok, "12 maps: the room is there, with nothing in the way")
	var f := g.facility
	var m := g.monster
	var p := g.player
	p.set_physics_process(true)
	# Nothing echoes
	var quiet: Array = f.cells.filter(func(c: Vector2i) -> bool: return f.kind_at(c) == Facility.Kind.ANECHOIC)
	var c: Vector2i = quiet[0]
	var n: Vector2i = f.ways(c).filter(func(o: Vector2i) -> bool: return quiet.has(o))[0]
	p.global_position = f.cell_pos(c)
	m.global_position = f.cell_pos(n)
	m.state = Monster.S.WANDER
	m.aggression = 1.0
	await frames(3)
	check(not m.can_see(p), "four metres away in the echo test chamber, it cannot find you")
	m.global_position = f.cell_pos(c) + Vector3(1.0, 0, 0)
	check(m.can_see(p), "but it can still bump into you")
	m.global_position = f.cell_pos(n)
	m.hear(p.global_position, 60.0, true)
	check(m.state == Monster.S.WANDER, "nor hear you")
	m.global_position = f.cell_pos(f.exit_cell)
	m.hear(p.global_position, 500.0, true)
	check(m.state == Monster.S.WANDER, "from outside either")
	m.hear(f.cell_pos(f.exit_cell + Vector2i.UP), 60.0, true)
	check(m.state == Monster.S.INVESTIGATE, "though it hears everywhere else")
	await get_tree().create_timer(0.8).timeout
	var bus := AudioServer.get_bus_index("World")
	check(AudioServer.get_bus_volume_db(bus) < -60.0 and g.deaf, "and you hear nothing of the world")
	p.global_position = f.cell_pos(f.exit_cell)
	await get_tree().create_timer(0.8).timeout
	check(AudioServer.get_bus_volume_db(bus) > -1.0, "until you step out")
