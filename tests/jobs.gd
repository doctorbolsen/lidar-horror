extends Node
## Objectives in co-op: what a guest does reaches the host, and both see the same. Start two
## copies at once:
##   godot --headless --path . res://tests/jobs.tscn -- host
##   godot --headless --path . res://tests/jobs.tscn -- guest
const PORT := 24613
const DONE := Job.State.DONE
const FAILED := Job.State.FAILED
const OPEN := Job.State.OPEN
## [contract, challenge], how both stand at the end, and what the guest does for it
const RUNS := [
	[{id = "scan", room = Facility.Kind.CLONING, share = 20}, {id = "radar"}, [DONE, FAILED]],
	[{id = "crawl"}, {id = "boards"}, [DONE, FAILED]],
	[{id = "entity"}, {id = "alive", alone = false}, [DONE, FAILED]],
	[{id = "hack", count = 3}, {id = "frozen"}, [DONE, FAILED]],
	[{id = "flash"}, {id = "hacks"}, [FAILED, DONE]],
]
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
	if who == "host":
		var peer := ENetMultiplayerPeer.new()
		check(peer.create_server(PORT, Game.MAX_PLAYERS - 1) == OK, "opened a port")
		multiplayer.multiplayer_peer = peer
		g.state = Game.State.LOBBY
		check(await until(func() -> bool: return g.lobby_size() == 2, 15.0), "a friend joined")
		await wait(0.5)
		g.level = Levels.EASY
		g.mode = Game.Mode.CONTRACTED
	else:
		await wait(1.0)
		g.join_game("127.0.0.1:%d" % PORT)
	for i in RUNS.size():
		await _play(i)
	await wait(1.0)
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)

func _play(n: int) -> void:
	var run: Array = RUNS[n]
	if who == "host":
		g.launch({valuables = {}, contract = run[0], challenge = run[1]})
	var goal: Dictionary = run[0]
	check(await until(func() -> bool: return g.state == Game.State.PLAY and g.players.size() == 2 and g.job.goals.get("contract", {}).get("id") == goal.id, 25.0), "run %d begins, with its goals" % (n + 1))
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	g.monster.net_pos = g.monster.global_position
	g.player.set_physics_process(false)
	check(g.job.contract == OPEN and g.job.challenge == OPEN, "nothing is decided yet")
	await wait(0.5)
	if who == "guest":
		await _do(n)
	if n < 4:
		check(await until(func() -> bool: return [g.job.contract, g.job.challenge] == run[2], 20.0), "both are decided, and both of us know")
	else:
		g.report_hack(0, true)
	if who == "host":
		for p in living_others():
			g._player_out.rpc()
			await wait(0.3)
			g.catch_player(p)
		if g.state == Game.State.PLAY:
			g._player_out.rpc()
	check(await until(func() -> bool: return g.state == Game.State.WON, 15.0), "the run is over")
	var all := g.job.results()
	check(all.map(func(r: Dictionary) -> int: return r.state) == run[2], "the stars are as they should be")
	print("STARS %d %s" % [n + 1, all.map(func(r: Dictionary) -> String: return "%s %s %s" % [r.text, r.progress, Job.State.keys()[r.state]])])
	await wait(1.0)

func living_others() -> Array:
	return g.living().filter(func(p: Player) -> bool: return not p.local)

## The guest's part.
func _do(n: int) -> void:
	var p := g.player
	var f := g.facility
	match n:
		0:
			p.radar.tick(0.1, true)
			var rect: Rect2i = f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.CLONING)[0].rect
			p.global_position = f.cell_pos(rect.position)
			p.lidar.spread = 0.7
			for turn in 24:
				p.rotation.y = turn * TAU / 12.0
				p.cam.rotation.x = -0.4 if turn % 2 else 0.4
				await get_tree().physics_frame
				for b in 90:
					p.lidar._fire()
		1:
			g.open_board(f.boards[0])
			g.board.close()
			for step: Array in [[0, true], [1, true], [1, false]]:
				var at: Vector3 = (f.crawl.ladders if step[1] else f.crawl.hatches)[step[0]].global_position
				p.global_position = Vector3(at.x, Crawlways.FLOOR if step[1] else 0.0, at.z)
				await wait(0.9)
		2:
			for i in 8:
				g.report_scan(p.global_position, 22)
			g._drowned_wanted.rpc_id(1) # refused, up here
			await wait(0.4)
			check(p.alive, "still alive")
			_ask_to_die.rpc_id(1)
		3:
			g.job.tell("ice")
			g.job.tell("ice")
			g.job.tell("board") # not what this run is about
			for i in f.panels.size():
				g.report_hack(i, true)
		4:
			g.use_flash() # far away from it

@rpc("any_peer", "call_remote", "reliable")
func _ask_to_die() -> void:
	g.catch_player(g.players[multiplayer.get_remote_sender_id()])
