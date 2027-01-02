extends Node
## Valuables over a real network. Start two copies at once:
##   godot --headless --path . res://tests/loot.tscn -- host
##   godot --headless --path . res://tests/loot.tscn -- guest
## Both reach for the same one; the guest gets one, scans another, is caught with what it has,
## and the host brings that out.
const PORT := 24598
var g := Game.new()
var failures := 0
var who := OS.get_cmdline_user_args()[0]
var ready_ones := {}

@rpc("any_peer", "call_local", "reliable")
func here(step: String) -> void:
	ready_ones.get_or_add(step, {})[multiplayer.get_remote_sender_id()] = true

## Wait until both have got this far.
func meet(step: String) -> void:
	here.rpc(step)
	check(await until(func() -> bool: return ready_ones.get(step, {}).size() == 2, 40.0), step)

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
		check(await until(func() -> bool: return g.lobby_size() == 2, 15.0), "a friend joined")
		await wait(0.5)
		g.choose_level(Levels.MEDIUM)
		g.mode = Game.Mode.CONTRACTED
		g.launch({valuables = {any = 2}, contract = {}, challenge = {}})
	else:
		await wait(1.0)
		g.join_game("127.0.0.1:%d" % PORT)
	check(await until(func() -> bool: return g.state == Game.State.PLAY and g.players.size() == 2, 25.0), "the run begins")
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	g.monster.net_pos = g.monster.global_position
	g.player.set_physics_process(true)
	print("LOOT ", hash(g.loot.spots))
	check(g.loot.lying.size() == 3 and g.loot.progress() == "0 / 2", "three lie about")
	# By the exit, where there is room, in the same places for both
	var home := g.facility.cell_pos(g.facility.exit_cell)
	var ids := g.loot.lying.keys()
	for i in 3:
		g.loot.lying[ids[i]].global_position = home + Vector3(0, Valuable.UP, -4.0 - 2.5 * i)
	await meet("laid out")
	await go(home + Vector3(0.7 if who == "host" else -0.7, 0, -4))
	await meet("by the first")
	g.loot.request(ids[0])
	check(await until(func() -> bool: return g.loot.held.size() == 1, 3.0), "one of us gets it")
	await wait(0.4)
	print("HOLDER ", hash(g.loot.held.values() == [1]))
	check(not g.loot.lying.has(ids[0]) and g.loot.carried_by(1).size() + g.loot.carried_by(other_id()).size() == 1, "and only one")
	if who == "host":
		await _host(ids, home)
	else:
		await _guest(ids, home)
	var found := Feats.found.keys()
	found.sort()
	check(Feats.knows(ids[0]) and Feats.knows(ids[1]) and g.loot.brought().all(Feats.knows) and g.loot.brought().all(func(id: String) -> bool: return g.loot.fresh.has(id)), "whoever took them, both are found here as well")
	print("AFTER ", hash([g.loot.state(), g.loot.progress(), g.loot.brought(), found]))
	await wait(1.5)
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)

func other_id() -> int:
	return g.players.keys().filter(func(id: int) -> bool: return id != 1)[0]

func go(to: Vector3) -> void:
	g.player.global_position = to
	g.player.velocity = Vector3.ZERO
	await wait(0.6)

func _host(ids: Array, home: Vector3) -> void:
	var friend: Player = g.players[other_id()]
	check(await until(func() -> bool: return g.record.amber.values().has(true), 8.0), "the guest's amber dots arrive")
	check(await until(func() -> bool: return g.loot.held.get(ids[1]) == friend.peer_id, 8.0), "the guest has the second")
	check(not g.record.amber.is_empty() and not g.record.amber.values().has(true), "and the dots on it are off")
	await meet("carrying")
	g.catch_player(friend)
	check(g.loot.carried_by(friend.peer_id).is_empty() and g.loot.lying.has(ids[1]), "caught, and dropped it")
	await wait(0.5)
	for id: String in g.loot.lying.keys():
		print("LIES ", id, " ", (g.loot.lying[id].global_position * 100).round())
	await meet("seen where")
	for id: String in g.loot.lying.keys():
		if g.loot.goal.any > g.loot.held.size():
			await go(g.loot.lying[id].global_position * Vector3(1, 0, 1) + Vector3(0.3, 0, 0))
			g.loot.request(id)
	check(g.loot.progress() == "2 / 2" and g.loot.state() == Job.State.OPEN, "two in hand")
	g.escaping = true
	g.player.global_position = home + Vector3(0, 0, 2.5 + Tuning.WAY_OUT)
	check(await until(func() -> bool: return g.state == Game.State.WON, 5.0) and g.loot.state() == Job.State.DONE, "out with them")

func _guest(ids: Array, home: Vector3) -> void:
	await go(home + Vector3(0, 0, -5.4))
	g.player.look_at(home + Vector3(0, 0, -6.5))
	g.player.cam.look_at(g.loot.lying[ids[1]].global_position)
	g.player.cam.force_update_transform()
	g.player.lidar.spread = 0.25
	for i in 300:
		g.player.lidar._fire()
	check(g.record.amber.size() > 10, "scanned it: %d amber dots" % g.record.amber.size())
	await wait(1.5)
	g.loot.request(ids[1])
	check(await until(func() -> bool: return g.loot.held.get(ids[1]) == g.player.peer_id, 3.0), "took it")
	check(g.player.lidar.mm._amber.is_empty() and g.hud.gauges != null, "its dots are gone")
	await meet("carrying")
	check(await until(func() -> bool: return not g.player.alive and g.loot.carried_by(g.player.peer_id).is_empty(), 5.0), "caught, and it is gone")
	await wait(0.5)
	for id: String in g.loot.lying.keys():
		print("LIES ", id, " ", (g.loot.lying[id].global_position * 100).round())
	await meet("seen where")
	check(await until(func() -> bool: return g.state == Game.State.WON, 25.0) and g.loot.state() == Job.State.DONE and g.loot.brought().size() == 2, "sees them brought out")
