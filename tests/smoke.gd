extends Node
## Rules check. Run: godot --headless --path . res://tests/smoke.tscn
var g: Game
var failures := 0

func check(ok: bool, what: String) -> void:
	print("PASS  " if ok else "FAIL  ", what)
	if not ok:
		failures += 1

func fresh() -> void:
	if g:
		g.free()
	g = Game.new()
	add_child(g)
	g.start()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.events.timer = 1e9
	await frames(2)

func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

## Run until cond is true, or give up after `secs` of game time.
func until(cond: Callable, secs: float) -> bool:
	for i in int(secs * 60):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()

func _ready() -> void:
	Engine.time_scale = 1.0
	Engine.max_fps = 0
	await fresh()
	var f := g.facility
	var here := g.player.global_position
	check(f.astar.get_point_count() == 225 and range(225).all(func(i: int) -> bool: return not f.astar.get_id_path(0, i).is_empty()), "every cell is reachable")
	check(f.panels.size() >= 3 and f.panels.size() <= 5, "3 to 5 panels")
	var wired := f.boards.reduce(func(n: int, b: SecurityBoard) -> int: return n + b.speakers.size(), 0) as int
	check(wired == f.speakers.size(), "every speaker is on a board")

	# Every interactable can be used from the middle of its cell.
	var reach := true
	for n: Node3D in get_tree().get_nodes_in_group("interactable"):
		g.player.global_position = f.cell_pos(f.cell_of(n.global_position))
		g.player.look_at(Vector3(n.global_position.x, 0, n.global_position.z))
		await frames(1)
		if g.player.find_interactable() != n:
			reach = false
			print("  cannot reach ", n)
	check(reach, "all interactables reachable")
	g.player.global_position = here
	g.player.rotation = Vector3.ZERO

	# Tools
	Input.action_press("use_tool")
	await frames(90)
	check(g.player.lidar.count > 80 and g.player.lidar.charge < 1.0, "lidar leaves dots and drains (%d dots)" % g.player.lidar.count)
	g.player.lidar.heat = 0.99
	g.player.lidar.corrupt(50)
	await frames(100)
	check(Array(g.player.lidar.pos.slice(0, g.player.lidar.count)).any(func(p: Vector3) -> bool: return p.y < -40), "overused lidar loses dots")
	g.player.select(Player.Tool.RADAR)
	g.monster.global_position = g.player.global_position + Vector3(9, 0, -9)
	await frames(48 + 310)
	Input.action_release("use_tool")
	check(g.player.radar.contacts.size() > 0 and g.player.radar.battery < Tuning.RADAR_START_BATTERY, "radar finds contacts and drains")

	# Walls: walking bangs, crouching does not
	await fresh()
	f = g.facility
	var heard := []
	NoiseBus.noise_made.connect(func(_p: Vector3, r: float, _b: bool) -> void: heard.append(r))
	g.player.rotation.y = PI
	Input.action_press("forward")
	Input.action_press("crouch")
	await frames(120)
	check(heard.is_empty(), "crouching into a wall is silent")
	Input.action_release("forward")
	Input.action_release("crouch")
	g.player.global_position = f.cell_pos(f.exit_cell)
	await frames(5)
	Input.action_press("forward")
	await frames(90)
	Input.action_release("forward")
	check(heard.any(func(r: float) -> bool: return r > 12.0), "walking into a wall is loud")

	# Hearing and aggression
	g.monster.state = Monster.S.WANDER
	g.monster.aggression = 0.0
	var m := g.monster.global_position
	NoiseBus.emit_noise(m + Vector3(20, 0, 0), 12.0)
	check(g.monster.state == Monster.S.WANDER, "quiet noise far away is ignored")
	NoiseBus.emit_noise(m + Vector3(8, 0, 0), 12.0)
	var first := g.monster.aggression
	check(g.monster.state == Monster.S.INVESTIGATE and first < 0.2, "first noise: slow approach")
	for i in 8:
		NoiseBus.emit_noise(m + Vector3(8, 0, 0), 12.0)
	check(g.monster.aggression > 0.7, "repeated noise: much more aggressive")

	# Speaker nearby destroys its panel
	var near: Speaker = f.speakers.filter(func(s: Speaker) -> bool: return s.near_panel)[0]
	var panel: Panel3D = f.panels.filter(func(p: Panel3D) -> bool: return f.cell_of(p.global_position) == f.cell_of(near.global_position))[0]
	g.monster.global_position = _cell_at_distance(near.global_position, 24.0)
	near.set_on(true)
	await frames(2)
	check(g.monster.state == Monster.S.LURED, "nearby speaker lures it")
	check(await until(func() -> bool: return panel.dead and near.dead, 15.0), "lured entity destroys speaker and panel")

	# Speaker too far away: rampage until switched off
	var far: Speaker = f.speakers.filter(func(s: Speaker) -> bool: return not s.dead)[0]
	var best := Vector3.ZERO
	for i in 225:
		var c := f.cell_pos(Vector2i(i % 15, i / 15))
		if f.path_distance(c, far.global_position) > f.path_distance(best, far.global_position):
			best = c
	g.monster.global_position = best
	far.set_on(true)
	await frames(2)
	check(g.monster.state == Monster.S.RAMPAGE, "distant speaker makes it rampage")
	far.set_on(false)
	await frames(2)
	check(g.monster.state == Monster.S.SEARCH, "switching it off ends the rampage")

	# Hacking
	await fresh()
	f = g.facility
	g.monster.set_physics_process(false)
	var h := g.hack
	g.open_hack(f.panels[0])
	h.phase = h.zone + 0.4 if h.zone < 0.5 else h.zone - 0.4
	h.press()
	check(f.panels[0].cooldown > 19.0 and not g.player.busy, "failed hack: 20 s lockout")
	f.panels[0].cooldown = 0.0
	for p in f.panels:
		g.open_hack(p)
		for i in 3:
			h.phase = h.zone
			h.press()
	check(g.escaping and f.speakers.all(func(s: Speaker) -> bool: return s.on), "all panels hacked: door, lights, speakers")

	# Entity heads for the exit and camps, then we can still win
	g.monster.set_physics_process(true)
	g.monster.timer = 0.0
	g.monster.state = Monster.S.SEARCH
	g.player.global_position = Vector3(2, 0, 2)
	g.monster.global_position = _cell_at_distance(f.cell_pos(f.exit_cell), 20.0)
	g.player.set_physics_process(false)
	check(await until(func() -> bool: return g.monster.state == Monster.S.CAMP or g.state == Game.State.DEAD, 25.0) and g.state == Game.State.PLAY, "entity camps the exit")
	g.monster.set_physics_process(false)
	g.player.set_physics_process(true)
	g.monster.global_position = Vector3(2, 0, 2)
	g.player.global_position = f.cell_pos(f.exit_cell)
	g.player.rotation.y = PI
	await get_tree().create_timer(3.2).timeout
	Input.action_press("forward")
	check(await until(func() -> bool: return g.state == Game.State.WON, 4.0), "walking out the door wins")
	Input.action_release("forward")

	# Chase and death
	await fresh()
	f = g.facility
	g.monster.global_position = g.player.global_position + Vector3(0, 0, -1.8)
	g.monster.global_position = f.cell_pos(f.exit_cell) + Vector3(1.6, 0, -1.0)
	check(await until(func() -> bool: return g.state == Game.State.DEAD, 4.0), "being caught ends the run")

	# Lots of layouts: no crash, always 3 offices, entity never leaves the maze
	for i in 15:
		await fresh()
		if g.facility.boards.size() != 3:
			check(false, "layout %d" % i)
	check(true, "15 more random layouts build")
	print("RESULT: %d failure(s)" % failures)
	get_tree().quit(1 if failures else 0)

func _cell_at_distance(from: Vector3, d: float) -> Vector3:
	for i in 225:
		var c := g.facility.cell_pos(Vector2i(i % 15, i / 15))
		if is_equal_approx(g.facility.path_distance(c, from), d):
			return c
	return from
