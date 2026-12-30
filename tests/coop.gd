extends Node
## Co-op check. Start three copies at once:
##   godot --headless --path . res://tests/coop.tscn -- host
##   godot --headless --path . res://tests/coop.tscn -- join      (twice)
var g := Game.new()
var failures := 0
var who := OS.get_cmdline_user_args()[0]

func check(ok: bool, what: String) -> void:
	print("PASS  " if ok else "FAIL  ", who, ": ", what)
	if not ok:
		failures += 1

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func until(cond: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + secs * 1000
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()

func _ready() -> void:
	g.name = "Game"
	add_child(g)
	if who == "host":
		g.host_game()
		check(await until(func() -> bool: return g.lobby_size() == 3, 10.0), "two friends joined")
		g.start()
		await wait(1.5)
		check(g.state == Game.State.INTRO, "opening scene plays")
		g._skip_opening.rpc()
		await _host()
	else:
		await wait(1.0)
		g.join_game("127.0.0.1")
		check(await until(func() -> bool: return g.state == Game.State.INTRO, 12.0), "opening scene plays here too")
		check(await until(func() -> bool: return g.state == Game.State.PLAY, 8.0), "and ends when the host skips it") # the host may still be building
		await _guest()
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)

func _host() -> void:
	g.events.timer = 1e9
	var f := g.facility
	print("MAP ", hash([f.cells, f.edges, f.panels.map(func(p: Panel3D) -> Vector3: return p.position), f.blast_doors.map(func(d: BlastDoor) -> Array: return d.cells), f.plates.map(func(p: PressurePlate) -> Vector3: return p.position), f.lair, f.get_child_count()]))
	g.monster.set_physics_process(false)
	g.monster.global_position = f.cell_pos(f.cells[-1])
	var heard := []
	NoiseBus.noise_made.connect(func(_p: Vector3, r: float, _b: bool) -> void: heard.append(r))
	var ids := g.players.keys()
	var second: Player = g.players[ids[1]]
	var z := second.global_position.z
	check(await until(func() -> bool: return second.global_position.z < z - 1.5, 6.0), "sees a teammate walk")
	check(await until(func() -> bool: return heard.count(Tuning.NOISE_PINGER) >= 3, 6.0), "pinging makes all three devices chirp")
	check(await until(func() -> bool: return f.panels[0].cooldown > 0.0, 6.0), "guest's failed hack reaches everyone")
	check(await until(func() -> bool: return f.batteries[0] == null, 6.0) and g.player.radar.battery < 0.7, "guest took a battery, host did not get it")
	check(await until(func() -> bool: return f.blast_doors[1].closed, 6.0), "guest closed a blast door")
	check(await until(func() -> bool: return g.overload_left > 0.0 and f.surging and f.speakers.any(func(s: Speaker) -> bool: return s.player.playing) and g.monster.state == Monster.S.STUN, 6.0), "guest overloaded the emergency lighting")
	if not f.airlocks.is_empty():
		check(await until(func() -> bool: return f.blast_doors[f.airlocks[0][1].index].closed, 6.0) and await until(func() -> bool: return not f.airlocks[0][2].closed, 6.0), "guest cycled an airlock")
	check(await until(func() -> bool: return g.tracker_holder == second.peer_id and g.tracker_uses == 2, 6.0), "guest took the tracker and set the collar off")
	g.break_system("doors")
	g.break_system("sprinklers")
	print("PUDDLES ", hash(f.puddles))
	await wait(1.0)
	g.catch_player(second)
	check(g.state == Game.State.PLAY and not second.alive, "one death does not end the run")
	check(g.tracker != null and g.tracker_holder == 0, "the dead guest dropped the tracker")
	for p in f.panels:
		g.report_hack(p.index, true)
	await wait(3.5)
	g.player.global_position = f.cell_pos(f.exit_cell) + Vector3(0, 0, 2.5 + Tuning.WAY_OUT)
	await wait(1.0)
	check(g.player.escaped and g.state == Game.State.PLAY, "host waits after escaping first")
	g.catch_player(g.players[ids[2]])
	check(g.state == Game.State.WON, "one survivor is enough to win")
	await wait(1.0)
	g.start()
	await wait(1.0)
	check(g.state == Game.State.PLAY and g.living().size() == 3, "next run starts with everyone back")
	await wait(1.0)

func _guest() -> void:
	var f := g.facility
	print("MAP ", hash([f.cells, f.edges, f.panels.map(func(p: Panel3D) -> Vector3: return p.position), f.blast_doors.map(func(d: BlastDoor) -> Array: return d.cells), f.plates.map(func(p: PressurePlate) -> Vector3: return p.position), f.lair, f.get_child_count()]))
	var me := g.player.number
	check(g.players.size() == 3 and g.living().size() == 3, "three players in the run")
	if me == 2:
		Input.action_press("forward")
		await wait(1.5)
		Input.action_release("forward")
		await wait(0.5)
		g.ping_team()
		check(g.player.radar.contacts.filter(func(c: Dictionary) -> bool: return c.label.begins_with("Player")).size() == 2, "ping shows both teammates")
		await wait(0.5)
		g.report_hack(0, false)
		g.request_battery(0)
		g.request_door(1, true)
		await wait(0.5)
		check(g.player.radar.battery > 0.9, "picked up a battery")
		await wait(0.6)
		g.use_flash()
		await wait(1.0)
		if not f.airlocks.is_empty():
			g.request_airlock(0, f.airlocks[0][2].index)
		g.request_tracker()
		check(await until(func() -> bool: return g.player.has_tracker(), 3.0), "picked up the tracker")
		g.press_tracker()
	check(await until(func() -> bool: return not f.puddles.is_empty() and g.events.door_faults > 0, 12.0), "sprinkler and door failures reached guest")
	await wait(0.4)
	print("PUDDLES ", hash(f.puddles))
	# The failed hack may have broken the doors as well, and a faulty door moves.
	check(f.blast_doors[1].closed or g.events.door_faults > 1, "door closed here too")
	check(await until(func() -> bool: return not g.player.alive, 12.0), "caught by the host's entity")
	check(g.tracker_uses == 2 and g.tracker_holder == 0 and g.tracker != null, "the tracker was used once, and dropped")
	check(await until(func() -> bool: return g.state == Game.State.WON, 12.0), "sees the win")
	check(await until(func() -> bool: return g.state == Game.State.PLAY and g.player.alive, 6.0), "in the next run")
	check(await until(func() -> bool: return g.state == Game.State.MENU, 10.0), "host leaving returns guest to the menu")
