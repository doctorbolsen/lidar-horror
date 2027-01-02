extends Node
## Names and colours over a real network. Start three copies at once:
##   godot --headless --path . res://tests/people.tscn -- host
##   godot --headless --path . res://tests/people.tscn -- named    (who leaves in the middle of it)
##   godot --headless --path . res://tests/people.tscn -- plain    (who has no name, and sends nonsense)
const PORT := 24601
const ODD := "Żółw 100%s [E]" # letters, a per cent sign and brackets that must not upset anything
var g := Game.new()
var failures := 0
var who := OS.get_cmdline_user_args()[0]
var said: Array[String] = [] ## every message on the screen so far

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

func _process(_dt: float) -> void:
	if g.message != "" and (said.is_empty() or said[-1] != g.message):
		said.append(g.message)

## By name; 0 for nobody.
func find(called: String) -> int:
	for id in g.profiles.everyone():
		if g.profiles.name_of(id) == called:
			return id
	return 0

## The one without a name: whoever is called after their number.
func nameless() -> int:
	for id in g.profiles.everyone():
		if g.profiles.name_of(id) == "Player %d" % g.profiles.number_of(id):
			return id
	return 0

func _ready() -> void:
	Reach.online = false
	g.name = "Game"
	add_child(g)
	g.skip_intro = true
	Feats.done = {"alone": 1, "overstimulated": 1, "spyware": 1} if who != "plain" else {}
	match who:
		"host":
			Settings.called = "Ada"
			Settings.hue = "red"
			Settings.guise = "glow"
		"named":
			Settings.called = ODD
			Settings.hue = "electric_blue"
			Settings.guise = "fade"
			Settings.trail = "fade"
	if who == "host":
		var peer := ENetMultiplayerPeer.new()
		check(peer.create_server(PORT, Game.MAX_PLAYERS - 1) == OK, "opened a port")
		multiplayer.multiplayer_peer = peer
		g.state = Game.State.LOBBY
	else:
		await wait(1.0)
		g.join_game("127.0.0.1:%d" % PORT)
	# In the lobby, where there are no players yet
	check(await until(func() -> bool: return g.profiles.everyone().size() == 3 and find("Ada") == 1 and find(ODD) > 1, 20.0), "all three are in the lobby, two of them by name")
	var other := find(ODD)
	var plain := nameless()
	check(g.players.is_empty() and plain > 1 and g.profiles.number_of(plain) in [2, 3] and g.profiles.number_of(1) == 1, "the third is called by number: %s" % g.profiles.name_of(plain))
	check(g.profiles.colour_of(1) == Profiles.hue("red") and g.profiles.colour_of(other) == Profiles.hue("electric_blue") and g.profiles.colour_of(plain) == Profiles.hue(Profiles.UNCHOSEN[g.profiles.number_of(plain) - 1]), "each in their colour")
	check(_dressed(other, plain), "and with their effects")
	if who == "host":
		await _host(other, plain)
	else:
		await _guest(other, plain)
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)

## The effects on everybody's name and trail, as all three should see them.
func _dressed(other: int, plain: int) -> bool:
	var p := g.profiles
	return [p.guise_of(1), p.trail_of(1), p.guise_of(other), p.trail_of(other), p.guise_of(plain), p.trail_of(plain)] == ["glow", "", "fade", "fade", "", ""]

func _host(other: int, plain: int) -> void:
	var told := [0]
	g.profiles.changed.connect(func() -> void: told[0] += 1)
	check(await until(func() -> bool: return g.profiles.name_of(plain) == "x".repeat(Profiles.LONGEST), 10.0), "nonsense is cut down to something usable")
	check(await until(func() -> bool: return g.profiles.name_of(plain) == "Player %d" % g.profiles.number_of(plain) and g.profiles.colour_of(plain) == Profiles.hue("green"), 8.0), "and the last thing they said holds")
	check(told[0] <= 5, "three hundred changes at once are passed on as %d" % told[0])
	await wait(1.0)
	g.start()
	await _run(other, plain)
	g.catch_player(g.players[plain])
	g.catch_player(g.player)
	await _over(other, plain)
	g.start()
	await _again(plain)
	await wait(1.5)

func _guest(other: int, plain: int) -> void:
	if who == "plain":
		await wait(1.0) # until the others have looked round
		for bad: Variant in [42, null, [], [1, 2, 3], {"called": "x"}, ["a", "b"], ["a", "red", "glow"], ["\n\u202e\u0007", "", "", ""], ["x".repeat(200000), "nothing", "nothing", "nothing"]]:
			g.profiles._said.rpc_id(1, bad)
		await wait(1.5)
		for i in 300:
			g.profiles._said.rpc_id(1, ["Nr %d" % i, "blue", "dots", ""])
		Settings.hue = "green"
		Settings.guise = "frost" # which is locked, so nobody gets to see it
		Settings.save()
	check(await until(func() -> bool: return g.state == Game.State.PLAY, 25.0), "the run begins")
	await _run(other, plain)
	if who == "named":
		await wait(2.5) # long enough to have left footprints, even if the others are slow to begin
		g.to_menu()
		check(g.profiles.everyone().size() == 1 and g.profiles.name_of(1) == ODD and g.profiles.name_of(plain) == "Player 1", "back in the menu the others are forgotten")
		return
	await _over(other, plain)
	await _again(plain)

func _run(other: int, plain: int) -> void:
	check(await until(func() -> bool: return g.players.size() == 3, 20.0), "three in the run")
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	check(g.profiles.name_of(1) == "Ada" and g.profiles.name_of(other) == ODD and g.profiles.name_of(plain) == "Player %d" % g.players[plain].number and g.profiles.colour_of(plain) == Profiles.hue("green"), "the same names in the run")
	check(_dressed(other, plain), "and the same effects")
	g.ping_team()
	var marks := g.player.radar.contacts
	check(marks.size() == 2 and marks.all(func(m: Dictionary) -> bool: return g.players.keys().any(func(id: int) -> bool: return id != g.player.peer_id and m.label == g.profiles.name_of(id) and m.color == g.profiles.colour_of(id) and m.guise == g.profiles.guise_of(id))), "the pinger shows them by name, in their colours and with their effects")
	if who == "named":
		return
	check(await until(func() -> bool: return not g.players.has(other), 15.0), "one of them leaves")
	check(said.any(func(s: String) -> bool: return s == ODD + "  DISCONNECTED"), "and is missed by name")
	check(g.profiles.name_of(other) == ODD and g.profiles.colour_of(other) == Profiles.hue("electric_blue") and g.profiles.guise_of(other) == "fade", "which is kept")
	await wait(0.5)

func _over(other: int, plain: int) -> void:
	check(await until(func() -> bool: return g.state == Game.State.DEAD, 15.0), "it is over")
	check(g.profiles.name_of(other) == ODD and g.recap.colour(other) == Profiles.hue("electric_blue") and g.record.tracks.has(other) and g.profiles.number_of(plain) == g.players[plain].number, "the map at the end still knows who left")
	await wait(1.0)

func _again(plain: int) -> void:
	check(await until(func() -> bool: return g.state == Game.State.PLAY and g.players.size() == 2, 15.0), "the next run, with two")
	check(g.profiles.name_of(plain) == "Player 2" and g.profiles.name_of(1) == "Ada" and g.profiles.everyone().size() == 2, "and nobody else in it")
