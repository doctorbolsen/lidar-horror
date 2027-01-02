extends Node
## Leaving a co-op run while your lidar and your radar are docked. Start four copies at once:
##   godot --headless --path . res://tests/leave.tscn -- host
##   godot --headless --path . res://tests/leave.tscn -- escape    (and quit, and crash)
## It has a port of its own, so it can run next to coop.tscn.
const PORT := 24590
const ORDER := ["escape", "quit", "crash"] ## who docks, and leaves, one after the other
const SLOWEST := 35.0 ## seconds until a computer that went silent is given up on
var g := Game.new()
var failures := 0
var room := 1 ## the second of the two lidar test rooms there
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
	g.skip_intro = true
	if who == "host":
		var peer := ENetMultiplayerPeer.new()
		check(peer.create_server(PORT, Game.MAX_PLAYERS - 1) == OK, "opened a port")
		multiplayer.multiplayer_peer = peer
		g.state = Game.State.LOBBY
		check(await until(func() -> bool: return g.lobby_size() == 4, 15.0), "three friends joined")
		await wait(0.5)
		g.choose_level(Levels.EASY)
		g.choose_level(Levels.COMPLEX)
		g.start()
	else:
		await wait(1.0)
		g.join_game("127.0.0.1:%d" % PORT)
	check(await until(func() -> bool: return g.state == Game.State.PLAY and g.players.size() == 4, 25.0), "the run begins with four")
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	g.monster.global_position = g.facility.rangings[room].global_position + Vector3(20, 0, 0)
	g.monster.net_pos = g.monster.global_position
	check(g.level == Levels.COMPLEX and g.facility.panels.size() == 8 and g.facility.rangings.size() == 2, "in the biggest building, as the host chose")
	if who == "host":
		await _host()
	else:
		await _guest()
	_end()

func _end() -> void:
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)

func _free() -> bool:
	var r := g.facility.rangings[room]
	return g.docked(room) == 0 and g.docked(room, true) == 0 and not r.on and not r._unit.visible and not r._scope.visible

func _go_to_cradle() -> void:
	g.player.global_position = g.facility.rangings[room].to_global(Vector3(0, 0, 2.2)) * Vector3(1, 0, 1)
	await wait(0.4) # the host has to see us there

func _host() -> void:
	var left := 4
	for i in g.facility.panels.size():
		g.report_hack(i, true)
	for id: String in ORDER:
		check(await until(func() -> bool: return g.docked(room) > 1 and g.docked(room, true) == g.docked(room), 20.0), "%s has docked both" % id)
		var by := g.docked(room)
		var p: Player = g.players[by]
		check(await until(func() -> bool: return g.facility.rangings[room].echoes.any(func(e: Dictionary) -> bool: return e.kind == Radar.PULSE), 8.0), "what their radar finds is on the screen")
		check(g.facility.rangings[room].shown > 50, "their dots are on the screen (%d)" % g.facility.rangings[room].shown)
		var t := Time.get_ticks_msec()
		check(await until(_free, SLOWEST), "the cradle is free after: " + id)
		print("  %s: free after %.1f s" % [id, (Time.get_ticks_msec() - t) / 1000.0])
		await wait(0.3)
		if id == "escape":
			check(p.escaped and g.players.has(by), "they are out, and still in the game")
		else:
			left -= 1
			check(g.players.size() == left and not g.players.has(by), "they are gone")
		check(g.state == Game.State.PLAY, "and the run goes on")
		if id == "crash":
			break
		await wait(1.5)
	await _go_to_cradle()
	g.request_dock(true)
	check(await until(func() -> bool: return g.docked(room) == 1 and g.facility.rangings[room].on, 2.0), "the host can use it afterwards")
	await wait(1.0)
	g.request_dock(false)
	await wait(0.5)
	check(_free() and g.player.has_lidar(), "and take it out again")
	g.catch_player(g.player)
	check(g.state == Game.State.WON, "the one who escaped still counts")
	await wait(1.5)

func _guest() -> void:
	for i in 300:
		g.player.lidar._fire()
	# Everybody sees each of those before us come and go.
	for id: String in ORDER.slice(0, ORDER.find(who)):
		check(await until(func() -> bool: return g.docked(room) != 0 and g.facility.rangings[room].on, 20.0), "sees %s dock" % id)
		check(await until(_free, SLOWEST), "sees the cradle free after: " + id)
	await wait(1.0)
	await _go_to_cradle()
	g.request_dock(true)
	g.request_dock(true, true)
	check(await until(func() -> bool: return g.docked(room) == g.player.peer_id and not g.player.has_lidar() and not g.player.has_radar(), 3.0), "docked")
	await wait(6.5) # a whole turn of the radar
	match who:
		"escape":
			check(await until(func() -> bool: return g.escaping, 5.0), "the way out is open") # when the quiet ends, about now
			g.player.global_position = g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, 2.5 + Tuning.WAY_OUT)
			check(await until(func() -> bool: return g.player.escaped, 3.0), "got out")
			check(await until(_free, 3.0), "the cradle let go")
			for id in ["quit", "crash"]:
				check(await until(func() -> bool: return g.docked(room) != 0, 20.0), "from outside, sees %s dock" % id)
				check(await until(_free, SLOWEST), "and the cradle free after: " + id)
			check(await until(func() -> bool: return g.state == Game.State.WON, 15.0), "sees the win")
		"quit":
			g.to_menu()
			await wait(0.5)
			check(g.state == Game.State.MENU, "back in the menu")
			g.start()
			await wait(1.5)
			check(g.state == Game.State.PLAY and g.docked(room) == 0 and g.player.has_lidar(), "and a run alone starts with a lidar")
		"crash":
			print("RESULT %s: %d failure(s)" % [who, failures])
			await wait(0.1)
			OS.kill(OS.get_process_id())
