extends Node
## The co-op lobby and the briefing. Start three copies at once:
##   godot --headless --path . res://tests/vote.tscn -- host
##   godot --headless --path . res://tests/vote.tscn -- guest
##   godot --headless --path . res://tests/vote.tscn -- quitter
const PORT := 24602
const FakeJob := preload("res://tests/fake_job.gd")
var g := Game.new()
var fake: FakeJob = FakeJob.into(g)
var failures := 0
var who := OS.get_cmdline_user_args()[0]
var theirs := {} ## the goals on the host's computer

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

func briefed() -> bool:
	return g.state == Game.State.BRIEF and g.brief.visible

## Everything that this computer knows of the run to come, in one text.
func known() -> String:
	var out := str(theirs)
	for n: Node in [g, g.brief, g.job, g.loot]:
		for prop in n.get_property_list():
			if prop.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				out += " " + str(n.get(prop.name)) if typeof(n.get(prop.name)) in [TYPE_DICTIONARY, TYPE_ARRAY, TYPE_STRING] else ""
	return out

@rpc("authority", "call_remote", "reliable")
func _goals_are(what: Dictionary) -> void:
	theirs = what

func _ready() -> void:
	Reach.online = false
	g.name = "Game"
	add_child(g)
	g.skip_intro = true
	if who == "host":
		await _host()
	else:
		await wait(1.0)
		g.join_game("127.0.0.1:%d" % PORT)
		await _guest()
	print("RESULT %s: %d failure(s)" % [who, failures])
	get_tree().quit(1 if failures else 0)

func _host() -> void:
	var peer := ENetMultiplayerPeer.new()
	check(peer.create_server(PORT, Game.MAX_PLAYERS - 1) == OK, "opened a port")
	multiplayer.multiplayer_peer = peer
	g.state = Game.State.LOBBY
	g.reach.way = Reach.Way.HOME
	check(await until(func() -> bool: return g.lobby.here.size() == 3, 15.0) and g.lobby.here[0] == 1, "three names in the lobby, the host's first")
	await wait(0.5)
	g.choose_level(Levels.CUSTOM)
	g.choose_mode(Game.Mode.CONTRACTED)
	g.choose_wants({valuables = false, contract = true, challenge = true})
	await wait(2.5)
	g.choose_level(Levels.EASY)
	await wait(1.0)
	press(KEY_ENTER)
	check(briefed() and g.brief.offers.size() == 3, "Enter leads to the contracts")
	check("fake_rule" in known() and not "fake_rule" in str(g.brief.offers), "the host keeps the challenge to itself")
	await wait(0.8)
	check(g.brief.votes.is_empty() and g.brief.left < 0.0, "no clock before the first vote, and nonsense is no vote")
	press(KEY_ENTER)
	check(g.brief.votes.get(1) == 0 and g.brief.left > 29.0, "the first one starts it")
	check(await until(func() -> bool: return g.brief.votes.size() == 2, 5.0), "the guest votes")
	check(await until(func() -> bool: return g.brief.votes.values().has(1), 5.0) and g.brief.votes.size() == 2, "and changes their mind")
	await wait(Brief.HOLD + 0.3)
	check(briefed() and g.brief.picked < 0 and g.brief.left < 29.0, "one is missing, so it waits")
	check(await until(func() -> bool: return g.lobby_size() == 2, 10.0), "who then leaves")
	check(await until(func() -> bool: return g.brief.picked >= 0, 4.0) and g.brief.picked in [0, 1], "which does not hold it up: a tie, and chance decides")
	check(await until(func() -> bool: return g.state == Game.State.PLAY, 15.0) and g.players.size() == 2, "the run begins")
	check(fake.got.contract == FakeJob.OFFERS[g.brief.picked if g.brief.picked >= 0 else FakeJob.OFFERS.find(fake.got.contract)] and fake.got.contract != FakeJob.OFFERS[2] and fake.got.challenge.id == "fake_rule" and fake.got.valuables.is_empty(), "with one of the two, and what was asked for")
	_goals_are.rpc(fake.got)
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	await wait(2.0)
	g._finish.rpc(false)
	await wait(0.5)
	fake.got = {}
	press(KEY_ENTER) # Again
	check(briefed() and g.world == null and g.players.is_empty() and g.brief.votes.is_empty(), "again: other contracts, and nothing left of the run before")
	check(await until(func() -> bool: return g.brief.votes.size() == 1, 8.0), "only the guest votes")
	g.brief.left = 0.4
	check(await until(func() -> bool: return g.state == Game.State.PLAY, 15.0) and fake.got.contract == FakeJob.OFFERS[2], "time is up, and one vote is enough")
	_goals_are.rpc(fake.got)
	await wait(2.0)
	g._finish.rpc(false)
	await wait(0.5)
	g.choose_wants({valuables = true, contract = false, challenge = false})
	g.start()
	check(g.state == Game.State.PLAY and not g.brief.visible and fake.got.contract.is_empty() and fake.got.valuables.id == "fake_loot", "without contracts the run begins straight away")
	_goals_are.rpc(fake.got)
	await wait(2.0)
	g.to_menu()
	await wait(1.0)

func _guest() -> void:
	check(await until(func() -> bool: return g.lobby.here.size() == 3, 15.0) and g.lobby.here[0] == 1 and multiplayer.get_unique_id() in g.lobby.here, "three names in the lobby, and one of them is ours")
	check(await until(func() -> bool: return g.mode == Game.Mode.CONTRACTED and g.level == Levels.CUSTOM and g.wants == {valuables = false, contract = true, challenge = true}, 6.0), "sees the mode, the level and the switches")
	press(KEY_LEFT)
	press(KEY_UP)
	press(KEY_LEFT)
	press(KEY_ENTER)
	check(g.mode == Game.Mode.CONTRACTED and g.level == Levels.CUSTOM and g.state == Game.State.LOBBY, "and cannot change them")
	check(await until(func() -> bool: return g.level == Levels.EASY, 8.0), "until the host does")
	check(await until(briefed, 8.0) and g.brief.offers == FakeJob.OFFERS, "the contracts, the same ones")
	check(not "fake_rule" in known() and not "fake_loot" in known() and "fake_scan" in known(), "and not a word about a challenge or valuables")
	g.brief._vote.rpc_id(1, 99)
	g.brief._vote.rpc_id(1, -1)
	check(await until(func() -> bool: return g.brief.votes.get(1) == 0 and g.brief.left > 0.0, 5.0), "sees the host's vote, and the clock")
	if who == "quitter":
		await wait(4.5)
		return
	press(KEY_LEFT)
	press(KEY_ENTER)
	check(await until(func() -> bool: return g.brief.votes.get(multiplayer.get_unique_id()) == 2, 3.0), "our own too, once it has arrived")
	await wait(0.5)
	press(KEY_LEFT)
	press(KEY_ENTER)
	check(await until(func() -> bool: return g.brief.picked >= 0, 15.0), "told which it will be")
	check(not "fake_rule" in known() and fake.got.is_empty(), "but still not what else")
	check(await until(func() -> bool: return g.state == Game.State.PLAY, 15.0) and await until(func() -> bool: return not theirs.is_empty(), 10.0) and theirs == fake.got and "fake_rule" in known(), "the run begins, with the host's goals")
	theirs = {}
	check(await until(func() -> bool: return g.state == Game.State.DEAD, 10.0), "it ends")
	check(await until(briefed, 5.0) and g.world == null and g.brief.votes.is_empty(), "other contracts, without the old world")
	fake.got = {}
	check(not "fake_rule" in known(), "and no challenge again")
	press(KEY_LEFT)
	press(KEY_ENTER)
	check(await until(func() -> bool: return not theirs.is_empty(), 20.0) and theirs == fake.got and theirs.contract.id == "fake_long", "our vote was the only one")
	theirs = {}
	check(await until(func() -> bool: return g.state == Game.State.DEAD, 10.0), "over again")
	check(await until(func() -> bool: return g.state != Game.State.DEAD, 10.0) and g.state == Game.State.PLAY and not g.brief.visible, "nothing to vote on: straight in")
	check(await until(func() -> bool: return not theirs.is_empty(), 10.0) and theirs == fake.got and theirs.valuables.id == "fake_loot", "and now we know of the valuables")
	check(await until(func() -> bool: return g.state == Game.State.MENU, 10.0) and g.menu_note != "", "and when the host leaves, so do we")
