extends Node
## Achievements for a guest, who judges from what the host tells. Start two copies at once:
##   godot --headless --path . res://tests/feats.tscn -- host
##   godot --headless --path . res://tests/feats.tscn -- guest
const PORT := 24597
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

## Exactly these have been earned so far?
func have(ids: Array, what: String) -> void:
	var all := func() -> bool: return ids.all(func(id: String) -> bool: return Feats.has(id))
	check(await until(all, 12.0), what)
	await wait(0.3)
	var more := Feats.done.keys().filter(func(id: String) -> bool: return id not in ids)
	check(more.is_empty(), "and nothing else %s" % [more])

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
		g.choose_level(Levels.HARD)
		g.mode = Game.Mode.CONTRACTED
		g.launch({valuables = {any = 1}, contract = {id = "offices", count = 2}, challenge = {id = "frozen"}})
	else:
		await wait(1.0)
		g.join_game("127.0.0.1:%d" % PORT)
	check(await until(func() -> bool: return g.state == Game.State.PLAY and g.players.size() == 2, 25.0), "the run begins")
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	g.monster.net_pos = g.monster.global_position
	if who == "host":
		await _host()
	else:
		await _guest()
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)

func _stars() -> int:
	return g.job.results().filter(func(r: Dictionary) -> bool: return r.state == Job.State.DONE).size()

func _host() -> void:
	var friend: Player = g.players.values().filter(func(p: Player) -> bool: return not p.local)[0]
	for i in 4:
		g.request_speaker(i, true)
	check(await until(func() -> bool: return g.tracker_holder == friend.peer_id and g.tracker_left > 0.0, 12.0), "the friend calls it")
	# It comes, as close as it gets
	g.monster.global_position = friend.global_position + Vector3(0, 0, -1.2)
	check(await until(func() -> bool: return g.overload_left > 0.0, 12.0), "the friend hits the bypass board")
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	await wait(0.5)
	g.catch_player(friend)
	await wait(1.5)
	g.in_tank = friend.peer_id
	g._clone_steps_out.rpc(friend.peer_id)
	await wait(0.5)
	check(Feats.done.is_empty(), "none of that was ours")
	for s in g.facility.speakers:
		g.entity_broke_speaker(s.index)
	for b in g.facility.batteries.size():
		g._battery_taken.rpc(b, 1)
	await have(["address", "radaro"], "what everybody did")
	# The host scans the whole building
	for c in g.facility.cells:
		for i in Recap.ENOUGH + 2:
			g.log_dot(g.facility.cell_pos(c) + Vector3(i * 0.25 - 0.9, 1.0, 0.1), RunLog.WALL)
	Feats.used("lidar")
	for i in g.facility.panels.size():
		g.report_hack(i, true)
	await wait(1.0)
	if not g.escaping:
		g.end_hush()
	check(await until(func() -> bool: return friend.escaped, 20.0), "the friend is out")
	check(await until(func() -> bool: return g.record._queue.is_empty(), 20.0), "everything scanned is shared")
	await wait(0.5)
	g.catch_player(g.player)
	check(g.state == Game.State.WON, "it is over")
	check(_stars() == 2, "two stars, and none of them for who was caught")
	await have(["address", "radaro", "plan"], "the map, but not the way out")
	await wait(2.0)

func _guest() -> void:
	check(await until(func() -> bool: return g.facility.speakers.filter(func(s: Speaker) -> bool: return s.on).size() == 4, 8.0), "four speakers are on")
	g.player.global_position = g.tracker.global_position * Vector3(1, 0, 1)
	g.player.velocity = Vector3.ZERO
	await wait(0.6)
	g.request_tracker()
	check(await until(func() -> bool: return g.tracker_holder == g.player.peer_id, 3.0), "has the tracker")
	g.press_tracker()
	await have(["cecil"], "called it over the noise")
	check(await until(func() -> bool: return g.monster.global_position.distance_to(g.player.global_position) < 1.6, 8.0), "it is here")
	g.use_flash()
	await have(["cecil", "smell"], "and used the bypass board on it")
	check(await until(func() -> bool: return not g.player.alive, 8.0), "caught")
	g.in_tank = g.player.peer_id
	check(await until(func() -> bool: return g.player.alive, 8.0), "grown again")
	var so_far := ["cecil", "smell", "back", "address", "radaro"]
	await have(so_far, "the tank, and what the host did")
	check(await until(func() -> bool: return g.escaping, 15.0), "the way out is open")
	var thing: String = g.loot.lying.keys()[0]
	g.player.global_position = g.loot.lying[thing].global_position
	await wait(0.6)
	g.loot.request(thing)
	check(await until(func() -> bool: return g.loot.held.get(thing) == g.player.peer_id, 3.0) and Feats.knows(thing), "has something to bring out, and it is found")
	g.player.global_position = g.facility.ranging.to_global(Vector3(0, 0, 2.2)) * Vector3(1, 0, 1)
	await wait(0.6)
	g.request_dock(true)
	check(await until(func() -> bool: return g.dock_holder == g.player.peer_id, 3.0), "the lidar is in the cradle")
	g.player.global_position = g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, 2.5 + Tuning.WAY_OUT)
	check(await until(func() -> bool: return g.player.escaped, 5.0), "out")
	so_far += ["progress", "cooling", "keep", "undetected", "echolocation"]
	await have(so_far, "what getting out is worth: no love for broken speakers, and the host's are an ethical concern")
	check(await until(func() -> bool: return g.state == Game.State.WON, 40.0), "it is over")
	check(_stars() == 2, "what I brought, and no tool froze: two stars")
	await have(so_far + ["plan", "hired", "contractor"], "the map is everybody's, and so are the stars")
