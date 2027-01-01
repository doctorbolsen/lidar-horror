extends Node
## The maintenance tunnels over a real network. Start two copies at once:
##   godot --headless --path . res://tests/tunnel.tscn -- host
##   godot --headless --path . res://tests/tunnel.tscn -- guest
## The guest climbs down, crawls, drowns in there, is fetched from the hatch they come up
## by and grown again; then the host drowns alone. It has a port of its own.
const Help := preload("res://tests/clone_help.gd")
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
	if who == "host":
		var peer := ENetMultiplayerPeer.new()
		check(peer.create_server(PORT, Game.MAX_PLAYERS - 1) == OK, "opened a port")
		multiplayer.multiplayer_peer = peer
		g.state = Game.State.LOBBY
		check(await until(func() -> bool: return g.lobby_size() == 2, 15.0), "a friend joined")
		await wait(0.5)
		g.choose_level(Levels.MEDIUM)
		g.start()
	else:
		await wait(1.0)
		g.join_game("127.0.0.1:%d" % PORT)
	check(await until(func() -> bool: return g.state == Game.State.PLAY and g.players.size() == 2, 25.0), "the run begins with two")
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	Help.machine(g)
	print("TUNNELS ", hash([g.facility.crawl.bore, g.facility.crawl.hatches.map(func(h: CrawlHatch) -> Vector3: return h.position), g.facility.crawl.niches]))
	await _passes()
	if who == "host":
		await _host()
	else:
		await _guest()
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)

## The entity goes from one hatch to another, which the host decides and both see.
func _passes() -> void:
	var w := g.facility.crawl
	var m := g.monster
	for p: Player in g.players.values():
		p.safe = 99.0 # nobody it would rather see to
	if who == "host":
		await wait(1.0)
		m.woken = true
		m.threat_set = 1.0
		m.stalk_rest = 1e9
		m.burrow.rest = 0.0
		m.burrow.since = 99.0
		var ends := [0, 1]
		var most := -INF
		for a in w.hatches:
			for b in w.hatches:
				var won := g.facility.path_distance(a.position, b.position) - w.distance(w.ladders[a.index].position, w.ladders[b.index].position)
				if a != b and won > most:
					most = won
					ends = [a.index, b.index]
		m.global_position = w.hatches[ends[0]].global_position
		m.state = Monster.S.WANDER
		m.plan = Monster.S.WANDER
		m.target = w.hatches[ends[1]].global_position
	m.set_physics_process(true)
	var shut := func() -> bool: return w.hatches.any(func(h: CrawlHatch) -> bool: return h.taken() and h.prompt() == "")
	check(await until(func() -> bool: return m.burrow.stage == Burrow.DOWN, 12.0) and shut.call(), "the entity at a hatch, which is no way in for others now")
	check(await until(func() -> bool: return w.hatches.any(func(h: CrawlHatch) -> bool: return h.lid.rotation.z > 1.0), 1.5), "the lid flies open")
	var between := [0]
	check(await until(func() -> bool:
		between[0] += 1 if m.global_position.y < -0.01 and m.global_position.y > Crawlways.FLOOR + 0.01 else 0
		return m.burrow.stage == Burrow.POUNDING, 45.0) and between[0] == 0 and Crawlways.inside(m.global_position), "along the tunnels, never in the concrete (%d)" % between[0])
	check(await until(func() -> bool: return not m.burrow.on(), 9.0) and m.global_position.y == 0.0 and w.hatches.any(func(h: CrawlHatch) -> bool: return h.global_position.distance_to(m.global_position) < 4.0), "and out of another hatch")
	m.set_physics_process(false)
	m.threat_set = -1.0
	m.global_position = g.facility.cell_pos(g.facility.lair)
	for p: Player in g.players.values():
		p.safe = 0.0
	await wait(1.0)

func by_a_lid(at: Vector3) -> bool:
	return g.facility.crawl.hatches.any(func(h: CrawlHatch) -> bool: return h.global_position.distance_to(at) < 1.6)

func _host() -> void:
	var w := g.facility.crawl
	var id: int = g.players.keys().filter(func(k: int) -> bool: return k != 1)[0]
	var them: Player = g.players[id]
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	var heard := []
	NoiseBus.noise_made.connect(func(at: Vector3, r: float, _b: bool) -> void: heard.append([at, r]))
	check(await until(func() -> bool: return them.climbing > 0.0, 15.0), "sees them climb")
	check(await until(func() -> bool: return w.hatches[0].lid.rotation.z > 0.5, 1.0), "and the lid open for them")
	var between := [0]
	check(await until(func() -> bool:
		between[0] += 1 if them.global_position.y < -0.01 and them.global_position.y > Crawlways.FLOOR + 0.01 else 0
		return them.crawling(), 4.0) and between[0] == 0, "and then they are below, never in the concrete")
	check(await until(func() -> bool: return them.thief.crawl == 1.0 and them.thief.moving > 0.5, 5.0), "on hands and knees")
	await wait(0.8)
	check(heard.filter(func(n: Array) -> bool: return n[1] == Tuning.NOISE_CRAWL and n[0].y == Crawlways.FLOOR).size() >= 1, "their crawling reaches the entity from down there")
	check(heard.any(func(n: Array) -> bool: return n[1] == Tuning.NOISE_HATCH and n[0].y == 0.0), "and so did the hatch")
	g.break_system("sprinklers")
	await wait(0.5)
	g.rain_age = Tuning.CRAWL_FILL * 0.985
	check(await until(func() -> bool: return w.flooded(), 8.0), "the tunnels are full")
	check(them.alive, "they still have air")
	check(await until(func() -> bool: return not them.alive, 12.0), "and then not")
	check(g.state == Game.State.PLAY and g.monster.body.kill < 0.0 and g.kill_clock < 0.0, "drowned, and the run goes on")
	check(g.remains.has(id) and by_a_lid(g.remains[id].global_position) and g.remains[id].global_position.y > 0.0, "they come up by a hatch")
	print("ASHORE ", (g.remains[id].global_position * 10.0).round())
	check(await until(func() -> bool: return g.remains[id].can_go(), 2.0), "and lie there")
	await wait(Tuning.DROWN_TIME + 1.0)
	g.player.set_physics_process(false)
	g.player.global_position = g.remains[id].global_position * Vector3(1, 0, 1)
	g.request_remains(id)
	check(g.carried.get(1) == id, "picked up")
	g.player.global_position = Help.at_control(g)
	g.request_clone()
	check(g.in_tank == id, "into the tank")
	await wait(1.0)
	g.tank_left = 1.0
	check(await until(func() -> bool: return them.alive, 4.0), "and out again")
	await wait(2.0)
	# And nobody is left to fetch the host: the guest is caught first
	g.catch_player(them)
	g.player.global_position = w.ladders[1].global_position
	g.player.set_physics_process(true)
	g.player.air = 0.05
	check(await until(func() -> bool: return g.state == Game.State.DEAD, 4.0) and g.drown_clock >= 0.0, "the last one drowns, and it is over")
	await wait(2.0)
	_check_map()
	await wait(2.0)

func _guest() -> void:
	var w := g.facility.crawl
	var p := g.player
	p.global_position = w.hatches[0].global_position + Vector3(0.2, 0, 0)
	await wait(1.0)
	p.find_interactable().call("interact", g)
	check(p.climbing > 0.0, "climbs")
	check(await until(func() -> bool: return p.crawling() and p.climbing <= 0.0, 3.0), "down")
	Input.action_press("forward")
	await wait(1.5)
	Input.action_release("forward")
	check(await until(func() -> bool: return g.raining, 8.0), "the sprinklers come on")
	g.rain_age = Tuning.CRAWL_FILL * 0.985
	check(await until(func() -> bool: return p.under(), 8.0), "under water")
	await wait(2.0)
	check(p.alive and p.air < 0.95 and p.air > 0.7, "holding out (%.2f)" % p.air)
	p.air = 0.1
	check(await until(func() -> bool: return not p.alive, 5.0), "drowned")
	check(g.drown_clock >= 0.0 and g.kill_clock < 0.0, "in the dark water")
	check(g.remains.has(p.peer_id) and by_a_lid(g.remains[p.peer_id].global_position), "and up by the same hatch")
	print("ASHORE ", (g.remains[p.peer_id].global_position * 10.0).round())
	check(await until(func() -> bool: return g.watched != null, Tuning.DROWN_TIME + 3.0) and g.drown_clock < 0.0, "looking through the host's eyes")
	check(await until(func() -> bool: return p.alive, 15.0), "grown again")
	await wait(0.3)
	check(not p.crawling() and p.air == 1.0 and absf(p.cam.position.y - 1.6) < 0.1, "on dry land")
	check(await until(func() -> bool: return not p.alive, 6.0), "caught, this time")
	check(await until(func() -> bool: return g.state == Game.State.DEAD, 8.0), "and the host drowns")
	check(g.kill_clock >= 0.0 and g.drown_clock < 0.0, "which is not how you went")
	await wait(1.0)
	_check_map()

func _check_map() -> void:
	var wet := g.record.ends.filter(func(e: Dictionary) -> bool: return e.drowned)
	check(wet.size() == 2 and g.record.ends.size() == 3 and wet.all(func(e: Dictionary) -> bool: return Crawlways.inside(e.pos)) and g.recap.clock >= 0.0, "two drowned in there and one caught: all of it is on the map")
