extends Node
## Practice for two over a real network. Start two copies at once:
##   godot --headless --path . res://tests/practice.tscn -- host
##   godot --headless --path . res://tests/practice.tscn -- guest
## The guest is caught with F1 on and walks away, is not noticed with F3 on, cannot drown,
## and can turn nothing on. It has a port of its own.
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

func press(k: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		get_viewport().push_input(e)

func _ready() -> void:
	Settings.persist = false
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
		g.choose_mode(Game.Mode.PRACTICE)
		g.choose_level(Levels.MEDIUM)
		g.start()
	else:
		await wait(1.0)
		g.join_game("127.0.0.1:%d" % PORT)
	check(await until(func() -> bool: return g.state == Game.State.PLAY and g.players.size() == 2, 25.0), "the run begins with two")
	check(g.practice.active() and not g.fair and g.practice.bits() == 0, "it is practice, with everything off")
	g.events.timer = 1e9
	g.monster.set_physics_process(who != "host")
	if who == "host":
		await _host()
	else:
		await _guest()
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)

func _host() -> void:
	var them: Player = g.players[g.players.keys().filter(func(k: int) -> bool: return k != 1)[0]]
	var m := g.monster
	var f := g.facility
	g.player.set_physics_process(false)
	m.woken = true
	m.stalk_rest = 1e9
	m.leap_wait = 1e9
	await wait(2.5) # the guest tries its keys
	check(g.practice.bits() == 0, "a guest's keys turn nothing on")
	# Not noticed
	press(KEY_F3)
	check(g.unnoticed(them) and g.unnoticed(g.player) and m._quarry().is_empty(), "F3 is for both")
	m.global_position = them.global_position + Vector3(0, 0, -1.6)
	m.target = m.global_position
	m.state = Monster.S.SEARCH
	m.timer = 9.0
	m._told[them] = [9.0, 0.0]
	m.set_physics_process(true)
	await wait(2.0)
	check(m.state not in [Monster.S.CHASE, Monster.S.KILL] and them.alive, "it stands beside a guest and does not notice")
	m.set_physics_process(false)
	press(KEY_F3)
	# Caught
	press(KEY_F1)
	m.global_position = them.global_position + Vector3(0, 0, -1.6)
	m.state = Monster.S.CHASE
	m.prey = them
	m.warning = 0.0
	m._told[them] = [9.0, 0.0]
	m.set_physics_process(true)
	check(await until(func() -> bool: return m.state == Monster.S.KILL, 8.0) and g.spared == them.peer_id and them.alive and g.kill_clock < 0.0, "it catches the guest")
	check(await until(func() -> bool: return m.state != Monster.S.KILL, Tuning.KILL_TIME + 1.0), "and is done with them")
	check(them.alive and g.spared == 0 and g.remains.is_empty() and f.path_distance(m.global_position, them.global_position) >= Tuning.WAKE_DISTANCE and m.fed <= 0.0, "they live, and it is well away")
	await wait(2.0)
	check(m.state != Monster.S.KILL and g.state == Game.State.PLAY, "and goes about its business")
	m.set_physics_process(false)
	g.drown_player(them)
	check(them.alive, "nor do they drown")
	# The rest
	for k: Key in [KEY_F2, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9]:
		press(k)
	check(await until(func() -> bool: return g.panels_left == f.panels.size() - 1, 8.0) and not f.panels[0].smashed, "the guest takes a panel down at once")
	await wait(1.0)
	press(KEY_F1)
	check(not g.god and g.bright, "F1 off again")
	g.catch_player(them)
	check(not them.alive and g.spared == 0, "and now it is real")
	await wait(3.0)

func _guest() -> void:
	var p := g.player
	await wait(0.6)
	for k in Practice.KEYS:
		press(k)
	check(g.practice.bits() == 0, "our keys do nothing")
	press(Practice.FOLD)
	check(g.practice.folded, "but for putting the strip away")
	press(Practice.FOLD)
	g.set_paused(true)
	g.practice_page.open()
	g.practice_page.choose()
	check(g.practice.bits() == 0, "nor does the page behind the pause menu")
	g.set_paused(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	check(await until(func() -> bool: return g.unseen, 6.0), "F3 arrives")
	check(await until(func() -> bool: return g.god and not g.unseen, 6.0), "off again, and F1")
	check(await until(func() -> bool: return g.kill_clock >= 0.0, 10.0) and p.busy and p.alive, "the scene plays here")
	check(await until(func() -> bool: return g.kill_clock < 0.0, Tuning.KILL_TIME + 1.5), "to its end")
	check(p.alive and not p.busy and p.cam.position.distance_to(Vector3(0, p.eyes(), 0)) < 0.1 and g.state == Game.State.PLAY, "and we stand where we stood")
	await wait(0.3)
	check(g.monster.state != Monster.S.KILL and g.monster.global_position.distance_to(p.global_position) > 10.0, "with the entity somewhere else")
	check(await until(func() -> bool: return g.practice.bits() == Practice.ALL & ~(1 << Practice.Switch.UNSEEN), 8.0) and g.sun.visible, "the others arrive, lights and all")
	p.lidar.charge = 0.1
	await wait(0.3)
	check(p.lidar.charge == 1.0 and g.hud.practice.marks().size() > 10, "full charge, and markers, here as well")
	var at := g.facility.panels[0]
	g.open_hack(at)
	check(await until(func() -> bool: return at.dead, 3.0) and not g.hack.visible, "a panel gives in at once")
	check(await until(func() -> bool: return not g.god, 6.0), "F1 off")
	check(await until(func() -> bool: return not p.alive, 4.0), "caught for good")
	await wait(1.0)
