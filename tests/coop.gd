extends Node
## Co-op check. Start three copies at once:
##   godot --headless --path . res://tests/coop.tscn -- host
##   godot --headless --path . res://tests/coop.tscn -- join      (twice)
## Leave out --headless and add a folder after "join" for pictures of what the dead see.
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
	Reach.online = false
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
	print("MAP ", hash([f.cells, f.edges, f.panels.map(func(p: Panel3D) -> Vector3: return p.position), f.blast_doors.map(func(d: BlastDoor) -> Array: return d.cells), f.lair, f.get_child_count()]))
	g.monster.set_physics_process(false)
	g.monster.global_position = f.cell_pos(f.cells[-1])
	var heard := []
	NoiseBus.noise_made.connect(func(_p: Vector3, r: float, _b: bool) -> void: heard.append(r))
	var ids := g.players.keys()
	var second: Player = g.players[ids[1]]
	var z := second.global_position.z
	check(await until(func() -> bool: return second.global_position.z < z - 1.5, 6.0), "sees a teammate walk")
	check(second.thief != null and second.thief.moving > 0.2 and second.thief.number == 1, "on their own two feet")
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
	check(await until(func() -> bool: return f.deluge.laid, 10.0), "sprinklers on, puddles laid out")
	print("PUDDLES ", hash(f.deluge.puddles))
	await wait(1.0)
	check(g.record.others.size() == 2 and g.record.others[ids[1]].size() > 100 and g.record.others[ids[2]].size() > 100, "both guests' lidar dots arrived")
	var r := f.ranging
	check(await until(func() -> bool: return g.dock_holder == second.peer_id and r.on, 12.0), "the guest's lidar is in the cradle")
	await wait(0.5)
	g.request_dock(true)
	g.request_dock(false)
	await wait(0.3)
	check(g.dock_holder == second.peer_id and g.player.has_lidar() and r.cradle.prompt() == "", "and nobody else can put theirs in, or take it")
	print("SCREEN ", r.shown)
	g.monster.global_position = Frost.vats(f)[0].position + Vector3(1.6, 0, 0)
	g.burst_coolant()
	print("COLD ", hash(g.cold.zone))
	check(g.frozen and g.monster.docile > 0.0, "a vat bursts and the entity is chilled")
	g.catch_player(second)
	check(g.state == Game.State.PLAY and not second.alive, "one death does not end the run")
	check(second.body_mesh.visible and second.thief.hold != Thief.Hold.FREE, "and their body stays")
	check(g.tracker != null and g.tracker_holder == 0, "the dead guest dropped the tracker")
	check(g.dock_holder == 0 and not r.on, "and the cradle is free again")
	g.entity_broke_panel(0)
	g.report_hack(1, true)
	g.player.lidar.spread = 0.7
	for i in 60 * 6: # something to watch: walk, turn and scan
		await get_tree().physics_frame
		g.player.rotation.y += 0.012
		g.player.global_position = f.cell_pos(f.exit_cell) + Vector3(0, 0, -2.0 * sin(i * 0.02))
		for k in 4:
			g.player.lidar._fire()
	for p in f.panels:
		g.report_hack(p.index, true)
	check(g.hush > 0.0, "everything goes dark")
	await wait(Tuning.HUSH_TIME + 1.0)
	check(g.escaping, "and the alarm follows")
	g.player.global_position = f.cell_pos(f.exit_cell) + Vector3(0, 0, 2.5 + Tuning.WAY_OUT)
	await wait(1.0)
	await wait(2.5) # those watching have to find somebody else
	check(g.player.escaped and g.state == Game.State.PLAY, "host waits after escaping first")
	g.catch_player(g.players[ids[2]])
	check(g.state == Game.State.WON, "one survivor is enough to win")
	await wait(1.0)
	_check_map()
	await wait(1.0)
	g.start()
	await wait(1.0)
	check(g.state == Game.State.PLAY and not g.frozen and g.cold == null and not g.raining and g.facility.deluge == null and g.living().size() == 3, "next run starts with everyone back")
	await wait(1.0)

func _guest() -> void:
	var f := g.facility
	print("MAP ", hash([f.cells, f.edges, f.panels.map(func(p: Panel3D) -> Vector3: return p.position), f.blast_doors.map(func(d: BlastDoor) -> Array: return d.cells), f.lair, f.get_child_count()]))
	var me := g.player.number
	check(g.players.size() == 3 and g.living().size() == 3, "three players in the run")
	for i in 300:
		g.player.lidar._fire()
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
	check(await until(func() -> bool: return f.deluge != null and f.deluge.laid and g.raining and g.events.door_faults > 0, 12.0), "sprinkler and door failures reached guest")
	await wait(0.4)
	print("PUDDLES ", hash(f.deluge.puddles))
	# The failed hack may have broken the doors as well, and a faulty door moves.
	check(f.blast_doors[1].closed or g.events.door_faults > 1, "door closed here too")
	var r := f.ranging
	if me == 2:
		var l := g.player.lidar
		g.player.global_position = r.to_global(Vector3(0, 0, 2.2)) * Vector3(1, 0, 1)
		await wait(0.3) # the host has to see us there
		g.request_dock(true)
		check(await until(func() -> bool: return r.on and not g.player.has_lidar(), 3.0), "docked our lidar")
		l.forget(AABB(l.pos[0] - Vector3.ONE * 2.0, Vector3.ONE * 4.0)) # as if something had moved there
		await wait(0.2)
		check(r.shown == l.kept().size() and r.shown < l.count, "without the dots that are lost (%d of %d)" % [r.shown, l.count])
	else:
		check(await until(func() -> bool: return r.on and r.holder != g.player.peer_id, 12.0), "a teammate's lidar is on the screen")
		await wait(0.7)
	print("SCREEN ", r.shown)
	check(await until(func() -> bool: return g.frozen and g.cold.zone.size() == Frost.reach(f).size(), 6.0), "the vat burst here too")
	print("COLD ", hash(g.cold.zone))
	check(await until(func() -> bool: return not g.player.alive, 20.0), "caught by the host's entity")
	check(await until(func() -> bool: return g.dock_holder == 0 and not r.on, 2.0), "the cradle is free here too")
	if me == 2:
		await _watch()
	check(g.tracker_uses == 2 and g.tracker_holder == 0 and g.tracker != null, "the tracker was used once, and dropped")
	check(await until(func() -> bool: return g.state == Game.State.WON, 20.0), "sees the win")
	check(_ending == ["dark", "lamps", "alarm"], "went through the same ending %s" % [_ending])
	_check_map()
	check(await until(func() -> bool: return g.state == Game.State.PLAY and g.player.alive, 6.0), "in the next run")
	check(g.watched == null and g.kill_clock < 0.0 and g.recap.clock < 0.0 and g.record.others.size() < 3 and g.player.lidar.count < 50, "with your own eyes and an empty map")
	check(await until(func() -> bool: return g.state == Game.State.MENU, 10.0), "host leaving returns guest to the menu")

## Dead: once the kill scene is over you see through the others' eyes.
func _watch() -> void:
	var fear: ShaderMaterial = g.fear.material
	check(await until(func() -> bool: return g.watched != null, 5.0), "watching a teammate")
	await wait(0.2)
	var who := g.watched
	var cam := get_viewport().get_camera_3d()
	check(cam == g.player.cam and cam.global_position.distance_to(who.cam.global_position) < 0.3, "from where they stand")
	check(cam.global_basis.z.angle_to(who.cam.global_basis.z) < 0.15, "looking where they look")
	check(not who.body_mesh.visible, "their own body is not in the way")
	check(not g.fear.visible and fear.get_shader_parameter("blood") == 0.0 and fear.get_shader_parameter("dread") == 0.0, "no blood left on the screen")
	var had := g.player.lidar.count
	check(had > 100, "and their lidar dots are there (%d)" % had)
	await wait(1.0)
	if OS.get_cmdline_user_args().size() > 1:
		await _snap("watching_%d" % who.number)
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	get_viewport().push_input(e)
	await wait(0.4)
	check(g.watched != null and g.watched != who and who.body_mesh.visible and not g.watched.body_mesh.visible, "a click switches to the other one")
	var host: Player = g.players[1]
	if g.watched != host:
		get_viewport().push_input(e)
		await wait(0.1)
	had = g.player.lidar.count
	await wait(0.5)
	check(g.watched == host and g.player.lidar.count > had, "new dots come in as they scan (%d, then %d)" % [had, g.player.lidar.count])
	if OS.get_cmdline_user_args().size() > 1:
		await _snap("watching_%d" % g.watched.number)
	check(g.facility.panels[0].smashed and g.facility.panels[1].dead and not g.facility.panels[1].smashed, "knows which panel was smashed and which hacked")
	check(await until(func() -> bool: return g.watched != g.players.get(1) and g.watched != null, 12.0), "moves on by itself when the one you watch gets out")

func _check_map() -> void:
	var r := g.record
	check(g.recap.clock >= 0.0 and r.tracks.size() == 4 and r.ends.size() == 3 and r.others.size() == 2, "the map at the end has everyone on it (%d dots, %d%% mapped)" % [r.points.size(), roundi(g.recap.share * 100)])
	print("  dots in all: ", r.beams)

func _snap(id: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(OS.get_cmdline_user_args()[1].path_join(id + ".png"))

var _ending: Array[String] = [] ## what the end of the first run was like here

func _process(_dt: float) -> void:
	if g == null or g.state != Game.State.PLAY or g.world == null:
		return
	var now := "alarm" if g.escaping and g.facility.lights_on else ("lamps" if g.hush > 0.0 and g.facility.lights_on else ("dark" if g.hush > 0.0 else ""))
	if now != "" and now not in _ending:
		_ending.append(now)
