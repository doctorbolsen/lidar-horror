extends Node
## A full game over a real network. Start nine copies at once:
##   godot --headless --path . res://tests/crowd.tscn -- host
##   godot --headless --path . res://tests/crowd.tscn -- join      (seven times)
##   godot --headless --path . res://tests/crowd.tscn -- late      (the ninth: there is no room)
const PORT := 24593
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
	g.skip_intro = true
	match who:
		"host": await _host()
		"late": await _late()
		_: await _guest()
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)

func _host() -> void:
	var peer := ENetMultiplayerPeer.new()
	check(peer.create_server(PORT, Game.MAX_PLAYERS - 1) == OK, "opened a port")
	multiplayer.multiplayer_peer = peer
	g.state = Game.State.LOBBY
	check(await until(func() -> bool: return g.lobby_size() == 8, 25.0), "seven friends joined")
	await wait(6.0) # and the ninth keeps trying
	check(g.lobby_size() == 8, "and no more than that")
	g.choose_level(Levels.EASY)
	g.start()
	await _together()
	await wait(3.0)
	for p: Player in g.players.values():
		if p != g.player:
			g.catch_player(p)
			await wait(0.1)
	check(g.state == Game.State.PLAY and g.living().size() == 1 and g.remains.size() == (7 if g.facility.clone_lab else 0), "seven caught, one still going")
	g.catch_player(g.player)
	check(g.state == Game.State.DEAD, "and then none")
	await wait(2.0)

func _guest() -> void:
	await wait(1.5)
	g.join_game("127.0.0.1:%d" % PORT)
	check(await until(func() -> bool: return g.state == Game.State.PLAY, 50.0), "in the run")
	await _together()
	check(await until(func() -> bool: return not g.player.alive, 20.0), "caught")
	check(await until(func() -> bool: return g.state == Game.State.DEAD, 15.0), "and it is over")

## Everybody takes a step, and everybody sees it.
func _together() -> void:
	check(await until(func() -> bool: return g.players.size() == 8, 25.0), "eight in the run")
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	g.tips.close()
	var was := {}
	for p: Player in g.players.values():
		was[p.peer_id] = p.global_position
	await wait(2.0)
	g.player.global_position.x = was[g.player.peer_id].x * 1.0 + 0.3
	check(await until(func() -> bool: return g.players.values().all(func(p: Player) -> bool: return p == g.player or absf(p.global_position.x - was[p.peer_id].x) > 0.15), 10.0), "sees all the others move")

func _late() -> void:
	await wait(11.0) # until the rest are in
	g.join_game("127.0.0.1:%d" % PORT)
	await wait(7.0)
	check(g.state != Game.State.PLAY and multiplayer.get_peers().is_empty(), "the ninth finds no room")
