extends Node
## One player of tests/nat.sh. Arguments: who (host, guest, old), a folder to pass
## notes in, and for a guest what to do: answer (type codes both ways), code or list.
var g := Game.new()
var who := OS.get_cmdline_user_args()[0]
var box := OS.get_cmdline_user_args()[1]
var how := OS.get_cmdline_user_args()[2]

func until(cond: Callable, secs: float) -> bool:
	var end := Time.get_ticks_msec() + secs * 1000
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().process_frame
	return cond.call()

func note(id: String, text: String) -> void:
	var f := FileAccess.open(box.path_join(id + ".part"), FileAccess.WRITE)
	f.store_string(text)
	f.close()
	DirAccess.rename_absolute(box.path_join(id + ".part"), box.path_join(id))

func read(id: String) -> String:
	return FileAccess.get_file_as_string(box.path_join(id)) if FileAccess.file_exists(box.path_join(id)) else ""

func say(ok: bool, what: String) -> void:
	print("PASS  " if ok else "FAIL  ", who, ": ", what)

func _ready() -> void:
	Reach.stun = [["44.44.44.2", 3478], ["44.44.44.3", 3478]]
	g.name = "Game"
	g.skip_intro = true
	add_child(g)
	if who == "host":
		await _host()
	else:
		await _guest()
	g.to_menu()
	await get_tree().create_timer(0.3).timeout
	get_tree().quit()

func _host() -> void:
	g.host_game()
	await until(func() -> bool: return g.reach.way > Reach.Way.LOOKING, 12.0)
	print("WAY ", Reach.Way.keys()[g.reach.way], " ", Reach.decode(g.reach.code))
	note("code", g.reach.code if g.reach.code else "none")
	if how == "shut":
		return
	if how == "answer":
		say(await until(func() -> bool: return read("answer") != "", 30.0), "the guest was shown an answer")
		g._typed(read("answer"))
	var in_time := await until(func() -> bool: return g.lobby_size() == 2, 25.0)
	if how in ["version", "closed"]:
		say(not in_time, "they stay out")
		return
	say(in_time, "a friend came in")
	g.start()
	say(await until(func() -> bool: return g.state == Game.State.PLAY and g.players.size() == 2, 10.0), "and the run begins with both")
	await until(func() -> bool: return read("done") != "", 20.0)

func _guest() -> void:
	await until(func() -> bool: return read("code") != "", 20.0)
	if how == "version":
		(g.multiplayer as SceneMultiplayer).peer_authenticating.disconnect(g._greet)
		(g.multiplayer as SceneMultiplayer).peer_authenticating.connect(func(id: int) -> void: (g.multiplayer as SceneMultiplayer).send_auth(id, "0.1".to_ascii_buffer()))
		(g.multiplayer as SceneMultiplayer).auth_callback = func(_id: int, said: PackedByteArray) -> void: note("said", said.get_string_from_ascii())
	if how == "list":
		g.ask_address()
		say(await until(func() -> bool: return g.reach.nearby.size() > 0, 5.0), "the game is listed")
		g.join_game("")
	else:
		g.join_game(read("code"))
	var began := Time.get_ticks_msec()
	if how == "answer":
		await until(func() -> bool: return g.reach.code != "", 15.0)
		note("answer", g.reach.code)
	if how == "version":
		await until(func() -> bool: return read("said") != "", 12.0)
		say(read("said") == Reach.VERSION, "is told what the host has")
		return
	if how == "closed":
		say(await until(func() -> bool: return g.state == Game.State.MENU, 30.0) and g.menu_note.contains("network"), "is told that their own network is the trouble")
		return
	say(await until(func() -> bool: return g.multiplayer.get_peers().size() > 0, 25.0), "got in (%.1f s)" % ((Time.get_ticks_msec() - began) / 1000.0))
	say(await until(func() -> bool: return g.state == Game.State.PLAY and g.players.size() == 2, 15.0), "and plays")
	note("done", "yes")
