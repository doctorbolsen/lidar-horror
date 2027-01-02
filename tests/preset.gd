extends Node
## The custom page over a real network: the host loads a saved building in the lobby and
## presses PLAY right there. Start two copies at once:
##   godot --headless --path . res://tests/preset.tscn -- host
##   godot --headless --path . res://tests/preset.tscn -- guest
const PORT := 24614
const OWN := {size = 1, panels = 5, offices = 2, bays = 0, measured = 1, silent = 0, crawl = 1, temper = 0, wits = 3, rain = 2, batteries = 7, speakers = 1, doors = 3}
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
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	get_viewport().push_input(e)

func _ready() -> void:
	Reach.online = false
	g.name = "Game"
	add_child(g)
	g.skip_intro = true
	var own := CustomRules.checked(OWN)
	if who == "host":
		Settings.presets = [["The Cellar", own]]
		var peer := ENetMultiplayerPeer.new()
		check(peer.create_server(PORT, Game.MAX_PLAYERS - 1) == OK, "opened a port")
		multiplayer.multiplayer_peer = peer
		g.reach.way = Reach.Way.HOME
		g.state = Game.State.LOBBY
		g.choose_mode(Game.Mode.CONTRACTED)
		g.choose_wants({valuables = true, contract = false, challenge = true})
		check(await until(func() -> bool: return g.profiles.everyone().size() == 2, 20.0), "the guest is there")
		g.choose_level(Levels.CUSTOM)
		g.custom_ui.open()
		await wait(0.3)
		var ui := g.custom_ui
		ui.choice = range(ui.rows()).find_custom(func(i: int) -> bool: return ui.lines()[i] == "load")
		press(KEY_ENTER)
		await wait(0.2)
		check(ui.presets.visible, "the list of presets")
		press(KEY_ENTER)
		check(g.custom == own and not ui.presets.visible and ui.lines()[ui.choice] == "play", "Enter loads it, and PLAY is lit")
		await wait(1.5) # the guest looks at it
		press(KEY_ENTER)
	else:
		await wait(1.0)
		g.join_game("127.0.0.1:%d" % PORT)
		check(await until(func() -> bool: return g.state == Game.State.LOBBY and g.profiles.everyone().size() == 2, 20.0), "in the lobby")
		check(await until(func() -> bool: return g.level == Levels.CUSTOM and g.custom == own, 10.0), "the guest is told what was loaded")
		g.custom_ui.open()
		check(not g.custom_ui.visible, "and cannot open the page")
		check(g.job.goals.values().all(func(v: Variant) -> bool: return not v is Dictionary or v.is_empty()), "nor knows any objective")
	check(await until(func() -> bool: return g.state == Game.State.PLAY, 15.0), "PLAY starts it, with no contract to choose")
	check(not g.custom_ui.visible and g.rules.get("custom", false) and g.facility.panels.size() == own.panels and g.players.size() == 2 and not g.fair, "in that building, both of them")
	check(g.job.results().map(func(r: Dictionary) -> String: return r.kind) == ["valuables", "challenge"], "with the two objectives that were asked for")
	print("MAP %d" % hash([g.facility.cells, g.facility.panels.map(func(p: Panel3D) -> Vector3: return p.position)]))
	print("GOALS %s" % [g.job.results().map(func(r: Dictionary) -> String: return r.text)])
	await wait(3.0 if who == "host" else 0.5)
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)
