extends Node
## Bringing a teammate back over a real network. Start four copies at once:
##   godot --headless --path . res://tests/regrow.tscn -- host
##   godot --headless --path . res://tests/regrow.tscn -- fallen    (and carrier, and quitter)
## The fallen one is caught, dropped by the quitter, carried by the carrier, grown again,
## caught and grown once more, and gets out. It has a port of its own.
const Help := preload("res://tests/clone_help.gd")
const PORT := 24591
const SHORT := 4.0 ## seconds the host cuts the tank down to, once it has begun
var g := Game.new()
var failures := 0
var who := OS.get_cmdline_user_args()[0]
var roles := {} ## what they play -> peer id

@rpc("any_peer", "call_local", "reliable")
func i_am(role: String) -> void:
	roles[role] = multiplayer.get_remote_sender_id()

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
		g.start()
	else:
		await wait(1.0)
		g.join_game("127.0.0.1:%d" % PORT)
	check(await until(func() -> bool: return g.state == Game.State.PLAY and g.players.size() == 4, 25.0), "the run begins with four")
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	Help.machine(g)
	i_am.rpc(who)
	check(await until(func() -> bool: return roles.size() == 4, 10.0), "everybody knows who is who")
	match who:
		"host": await _host()
		"fallen": await _fallen()
		"carrier": await _carrier()
		"quitter": await _quitter()
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)

func them(role: String) -> Player:
	return g.players.get(roles[role])

func spot(ahead: float) -> Vector3:
	return g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, -ahead)

## The host has to see us there before it lets us do anything.
func go(to: Vector3) -> void:
	g.player.global_position = to
	g.player.velocity = Vector3.ZERO
	await wait(0.6)

func _host() -> void:
	var fallen := them("fallen")
	var id := fallen.peer_id
	check(await until(func() -> bool: return fallen.global_position.distance_to(spot(6.0)) < 0.5, 8.0), "the fallen one is in place")
	g.monster.global_position = fallen.global_position + Vector3(0, 0, -1.2)
	await wait(1.0)
	g.catch_player(fallen)
	await until(func() -> bool: return fallen.thief.hold == Thief.Hold.LYING, 6.0)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	check(await until(func() -> bool: return g.carried.get(roles.quitter) == id, 8.0), "the quitter has them")
	check(not fallen.thief.visible, "and nothing lies there")
	var at := [Vector3.ZERO]
	check(await until(func() -> bool:
		if them("quitter"):
			at[0] = them("quitter").global_position
		return g.players.size() == 3, 12.0), "the quitter quits")
	check(g.remains.has(id) and g.remains[id].bagged and g.remains[id].global_position.distance_to(at[0]) < 1.2, "and leaves them where they were")
	check(await until(func() -> bool: return g.in_tank == id, 12.0), "the carrier has put them in")
	check(is_equal_approx(g.tank_whole, Tuning.CLONE_TIME) and g.carried.is_empty(), "for the usual time, however often they ask")
	await wait(1.0)
	g.tank_left = SHORT
	check(await until(func() -> bool: return fallen.alive, SHORT + 2.0), "and they step out")
	var from := fallen.global_position
	check(from.distance_to(g.facility.to_global(g.facility.clone_lab.out_spot)) < 0.6 and fallen.safe > 0.0, "at the tank, and unnoticed at first")
	check(await until(func() -> bool: return fallen.global_position.distance_to(from) > 2.0, 8.0), "they walk about again")
	check(fallen.thief.hold == Thief.Hold.FREE and fallen.thief.visible and fallen.is_in_group("radar_contact"), "in a new body")
	# Once more, and this time the host sees to it
	await wait(0.5)
	g.catch_player(fallen)
	check(not fallen.alive and g.state == Game.State.PLAY, "caught again")
	await until(func() -> bool: return fallen.thief.hold == Thief.Hold.LYING, 6.0)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	await go(fallen.global_position)
	g.request_remains(id)
	await go(Help.at_control(g))
	g.request_clone()
	check(g.in_tank == id and is_equal_approx(g.tank_whole, Tuning.CLONE_TIME + Tuning.CLONE_TIME_MORE), "the second time takes longer")
	await wait(1.0)
	g.tank_left = SHORT
	for i in g.facility.panels.size():
		g.report_hack(i, true)
	check(await until(func() -> bool: return fallen.escaped, SHORT + 20.0), "they get out in the end")
	g.catch_player(them("carrier"))
	check(g.state == Game.State.PLAY, "one still inside")
	g.catch_player(g.player)
	check(g.state == Game.State.WON, "and then it is over")
	await wait(0.5)
	_check_map(id)
	await wait(1.0)
	g.start()
	await wait(1.0)
	check(g.state == Game.State.PLAY and g.remains.is_empty() and g.carried.is_empty() and g.in_tank == 0 and g.living().size() == 3, "the next run starts clean")
	await wait(1.0)

func _check_map(id: int) -> void:
	var e := g.record.ends.filter(func(d: Dictionary) -> bool: return d.id == id)
	check(e.size() == 3 and e[0].back < INF and e[1].back < INF and e[2].out and g.record.breaks[id].size() == 2, "caught, caught, out: all of it is on the map")

func _fallen() -> void:
	var p := g.player
	for i in 300:
		p.lidar._fire()
	var mine := p.lidar.kept().size()
	await go(spot(6.0))
	for time in 2:
		check(await until(func() -> bool: return not p.alive, 12.0), "caught")
		check(await until(func() -> bool: return g.watched != null, 6.0), "watching somebody")
		check(await until(func() -> bool: return g.in_tank == p.peer_id, 25.0), "growing again, %d s to go" % g.tank_left)
		check(is_equal_approx(g.tank_whole, Tuning.CLONE_TIME + Tuning.CLONE_TIME_MORE * time), "for %d s" % g.tank_whole)
		var last := g.watched
		check(await until(func() -> bool: return p.alive, SHORT + 6.0), "alive")
		await wait(0.2)
		check(g.watched == null and g.kill_clock < 0.0 and g.dread < 0.1 and not p.busy and g.living().has(p) and (last == null or last.body_mesh.visible), "with our own eyes")
		check(get_viewport().get_camera_3d() == p.cam and p.cam.global_position.distance_to(p.global_position) < 1.7 and p.thief == null, "in our own head")
		check(p.lidar.kept().size() == mine and p.lidar.charge < 0.2, "our own %d dots are back (%d)" % [mine, p.lidar.kept().size()])
		if time == 0:
			await wait(0.5)
			await go(spot(9.0))
			await go(spot(6.0))
	check(await until(func() -> bool: return g.escaping, 14.0), "the way out is open")
	await wait(0.5)
	p.global_position = g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, 2.5 + Tuning.WAY_OUT)
	check(await until(func() -> bool: return p.escaped, 3.0), "out")
	check(await until(func() -> bool: return g.state == Game.State.WON, 8.0), "sees the win")
	await wait(0.3)
	_check_map(p.peer_id)
	check(await until(func() -> bool: return g.state == Game.State.PLAY, 6.0) and g.player.alive and g.in_tank == 0 and g.watched == null, "in the next run")
	await until(func() -> bool: return g.state == Game.State.MENU, 6.0)

func _quitter() -> void:
	var id: int = roles.fallen
	await go(spot(6.0) + Vector3(0.8, 0, 0))
	check(await until(func() -> bool: return g.remains.has(id) and g.remains[id].can_go(), 15.0), "sees the body")
	await wait(0.4) # the host's may still be falling
	g.request_remains(id)
	g.request_remains(id)
	check(await until(func() -> bool: return g.carried.get(g.player.peer_id) == id, 2.0) and g.remains.is_empty(), "picked them up")
	await go(spot(8.0))
	await wait(0.5)
	g.to_menu()
	await wait(0.5)
	check(g.state == Game.State.MENU and g.carried.is_empty() and g.remains.is_empty(), "and gone, with nothing left over")

func _carrier() -> void:
	var id: int = roles.fallen
	var fallen := them("fallen")
	await go(spot(3.0))
	check(await until(func() -> bool: return g.carried.get(roles.quitter) == id, 20.0), "sees the quitter take them")
	check(await until(func() -> bool: return them("quitter").thief._load != null, 1.0), "over their shoulder")
	check(await until(func() -> bool: return g.remains.has(id) and g.remains[id].bagged and g.players.size() == 3, 15.0), "and leave them behind")
	g.request_remains(id) # too far away
	await wait(0.4)
	check(g.carried.is_empty(), "cannot reach that far")
	await go(g.remains[id].global_position * Vector3(1, 0, 1))
	g.request_remains(id)
	check(await until(func() -> bool: return g.carried.get(g.player.peer_id) == id, 2.0), "has them now")
	g.request_clone()
	await wait(0.4)
	check(g.in_tank == 0, "not without a tank")
	await go(Help.at_control(g))
	for i in 3:
		g.request_clone()
	check(await until(func() -> bool: return g.in_tank == id, 2.0) and g.carried.is_empty() and g.clone_prompt() == "", "put them in")
	await go(spot(3.0))
	check(await until(func() -> bool: return fallen.alive, SHORT + 8.0), "sees them step out")
	check(await until(func() -> bool: return fallen.thief.hold == Thief.Hold.FREE and fallen.thief.visible and fallen.global_position.distance_to(spot(9.0)) < 3.5, 6.0), "and walk back to us")
	check(await until(func() -> bool: return not fallen.alive, 10.0) and g.remains.has(id), "sees them caught again")
	check(await until(func() -> bool: return fallen.alive, 25.0), "and back again")
	check(await until(func() -> bool: return fallen.escaped, 20.0), "and out")
	check(await until(func() -> bool: return g.state == Game.State.WON, 8.0), "sees the win")
	await wait(0.3)
	_check_map(id)
	check(await until(func() -> bool: return g.state == Game.State.PLAY, 6.0) and g.remains.is_empty() and g.in_tank == 0, "in the next run")
	await until(func() -> bool: return g.state == Game.State.MENU, 6.0)
