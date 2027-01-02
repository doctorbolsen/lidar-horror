extends Node
## Two players, and the host's computer takes seven seconds over the map: nobody may be
## dropped for that. The building is one of the host's own, and the same for both (MAP). tests/run.sh runs both, as -- host and -- guest.
const PORT := 24592
const SLOW := 7000 ## milliseconds

var g := Game.new()
var who := OS.get_cmdline_user_args()[0]

func _ready() -> void:
	Reach.online = false
	g.name = "Game"
	g.skip_intro = true
	add_child(g)
	if who == "host":
		get_tree().node_added.connect(func(n: Node) -> void:
			if n is Facility:
				OS.delay_msec(SLOW))
		var peer := ENetMultiplayerPeer.new()
		peer.create_server(PORT, Game.MAX_PLAYERS - 1)
		multiplayer.multiplayer_peer = peer
		g.state = Game.State.LOBBY
		await _until(func() -> bool: return g.lobby_size() == 2, 15.0)
		await get_tree().create_timer(0.5).timeout
		g.choose_custom({size = 0, panels = 5, offices = 0, bays = 0, crawl = 0, batteries = 3, temper = 0})
		g.choose_level(Levels.CUSTOM)
		g.start()
	else:
		await get_tree().create_timer(1.0).timeout
		g.join_game("127.0.0.1:%d" % PORT)
		await _until(func() -> bool: return g.state == Game.State.PLAY, 20.0)
	var f := g.facility
	if f:
		print("MAP ", hash([g.custom, f.cells, f.edges, f.panels.map(func(p: Panel3D) -> Vector3: return p.position), f.lair, f.get_child_count()]))
	await get_tree().create_timer(3.0 if who == "host" else 13.0).timeout
	var ok: bool = g.state == Game.State.PLAY and g.players.size() == 2 and multiplayer.get_peers().size() == 1 and g.level == Levels.CUSTOM and g.custom.size == 0 and g.facility.panels.size() == 5 and not g.fair
	print("%s  %s: still together after a slow start" % ["PASS" if ok else "FAIL", who])
	print("RESULT %s: %d failure(s)" % [who, 0 if ok else 1])
	if who == "host": # not before the guest has looked
		await get_tree().create_timer(8.0).timeout
	get_tree().quit(0 if ok else 1)

func _until(cond: Callable, secs: float) -> void:
	var end := Time.get_ticks_msec() + secs * 1000
	while not cond.call() and Time.get_ticks_msec() < end:
		await get_tree().physics_frame
