## Options, key bindings, the pause menu, and the cards about each tool.
static func run(t: Node) -> void:
	var g := Game.new()
	t.g = g
	g.skip_intro = true
	t.add_child(g)
	await t.frames(2)
	t.check(not Settings.persist and Settings.keys.is_empty(), "the tests leave the player's own settings alone")
	# Options, from the title, by keyboard
	for i in Title.ITEMS.find("OPTIONS"):
		t.press(KEY_DOWN)
	t.press(KEY_ENTER)
	var o := g.options
	t.check(o.visible and o.page == OptionsUI.Page.OPTIONS and g.title.covered(), "OPTIONS opens from the title")
	t.press(KEY_S)
	t.press(KEY_S)
	t.press(KEY_ENTER)
	t.check(o.page == OptionsUI.Page.SOUND and o.rows() == Settings.CHANNELS.size() + 1, "every channel has its slider on the sound page")
	t.press(KEY_LEFT)
	t.press(KEY_A)
	t.check(is_equal_approx(Settings.volumes.master, 0.9) and absf(AudioServer.get_bus_volume_db(0) - linear_to_db(0.9)) < 0.01, "the volume goes down in steps, and is heard")
	t.press(KEY_S)
	t.press(KEY_S)
	t.press(KEY_LEFT)
	t.check(is_equal_approx(Settings.volumes.entity, 0.95), "each on its own")
	Settings.volumes.entity = 1.0
	t.press(KEY_ESCAPE)
	t.press(KEY_S)
	t.press(KEY_RIGHT)
	t.check(is_equal_approx(Settings.mouse, 1.1), "so does the mouse sensitivity")
	t.press(KEY_S)
	t.press(KEY_ENTER)
	t.check(Settings.tips, "tool tips switch on")
	Settings.tips = false
	t.press(KEY_S)
	t.press(KEY_ENTER)
	t.check(o.page == OptionsUI.Page.CONTROLS, "on to the controls")
	# Rebinding
	_pick(o, "crank")
	t.press(KEY_ENTER)
	t.check(o.taking == "crank", "Enter waits for a new key")
	t.press(KEY_F1)
	t.check(o.taking == "crank" and o.note != "", "a key the game needs is refused")
	t.press(KEY_T)
	t.check(o.taking == "" and Settings.key("crank") == "T" and _sets_off(KEY_T, "crank") and not _sets_off(KEY_R, "crank"), "crank moves from R to T")
	_pick(o, "tool_radar")
	t.press(KEY_ENTER)
	t.press(KEY_1)
	t.check(Settings.key("tool_radar") == "1" and Settings.key("tool_lidar") == "2", "a key already in use swaps over")
	_pick(o, "crouch")
	t.press(KEY_ENTER)
	_button(t, MOUSE_BUTTON_RIGHT)
	t.check(Settings.main_code("crouch") == -MOUSE_BUTTON_RIGHT and Settings.codes("crouch").has(KEY_C), "a mouse button works too, and the spare key still does")
	_pick(o, "interact")
	t.press(KEY_ENTER)
	t.press(KEY_C)
	t.check(not Settings.codes("crouch").has(KEY_C) and _sets_off(KEY_C, "interact"), "unless the spare key is wanted for something else")
	_pick(o, "sprint")
	t.press(KEY_ENTER)
	t.press(KEY_ESCAPE)
	t.check(o.taking == "" and o.visible and Settings.key("sprint") == "Shift", "Esc gives up on it")
	# Saved, and read back
	var file := OS.get_temp_dir().path_join("detection-test-%d.cfg" % OS.get_process_id())
	Settings.save(file)
	var kept: Dictionary = Settings.keys.duplicate()
	Settings.keys = {}
	Settings.volumes.master = 1.0
	Settings.load_file(file)
	t.check(Settings.keys == kept and kept.size() == 5 and is_equal_approx(Settings.volumes.master, 0.9), "saved and loaded again")
	var bad := ConfigFile.new()
	bad.set_value("settings", "keys", {"crank": "what", "nonsense": 4, "left": KEY_ESCAPE, "right": KEY_L})
	bad.set_value("settings", "volume", 90.0)
	bad.save(file)
	Settings.load_file(file)
	t.check(Settings.keys == {"right": KEY_L} and Settings.volumes.master == 1.0, "nonsense in the file is ignored")
	# From when Tab could still be put on something
	bad = ConfigFile.new()
	bad.set_value("settings", "keys", {"crank": KEY_TAB, "sprint": KEY_L})
	bad.save(file)
	Settings.load_file(file)
	t.check(Settings.keys == {"sprint": KEY_L}, "Tab belongs to the objectives, and what was on it gets its own key back")
	bad.set_value("settings", "keys", {"smack": KEY_TAB, "crank": KEY_F})
	bad.save(file)
	Settings.load_file(file)
	t.check(Settings.key("crank") == "F" and Settings.key("smack") == "R" and not Settings.bindable(KEY_TAB), "or a free one, if that is taken")
	Settings.keys = {"right": KEY_L}
	DirAccess.remove_absolute(file)
	o.choice = OptionsUI.ACTIONS.size()
	t.press(KEY_ENTER)
	t.check(Settings.keys.is_empty() and _sets_off(KEY_R, "crank") and _sets_off(KEY_UP, "forward"), "back to the defaults")
	t.press(KEY_ESCAPE)
	t.check(o.page == OptionsUI.Page.OPTIONS, "Esc goes back a page")
	t.press(KEY_ESCAPE)
	t.check(not o.visible and g.state == Game.State.MENU and g.title.choice == Title.ITEMS.find("OPTIONS"), "and back to the title")
	Settings.mouse = 1.0
	# How hard
	g.title.choice = 0
	t.press(KEY_ENTER)
	t.check(g.title.sheet == Title.Sheet.MODE and g.title.items()[g.title.choice] == "ESCAPE" and g.state == Game.State.MENU, "PLAY asks which way, and suggests the last one")
	t.press(KEY_ENTER)
	t.check(g.title.sheet == Title.Sheet.LEVEL and g.title.choice == Levels.MEDIUM and g.state == Game.State.MENU, "then how hard, and suggests the last one")
	t.press(KEY_ESCAPE)
	t.check(g.title.sheet == Title.Sheet.MODE and g.state == Game.State.MENU, "Esc takes that back")
	t.press(KEY_ESCAPE)
	t.check(g.title.sheet == Title.Sheet.MAIN and g.title.choice == 0 and g.state == Game.State.MENU, "and once more")
	for want: int in [Levels.HARD, Levels.EASY, Levels.MEDIUM]:
		t.press(KEY_ENTER)
		t.press(KEY_ENTER)
		while g.title.choice != want:
			t.press(KEY_DOWN)
		t.press(KEY_ENTER)
		t.check(g.state in [Game.State.PLAY, Game.State.INTRO] and g.level == want and g.facility.panels.size() == want + 3 and g.facility.boards.size() == (2 if want == Levels.HARD else 1), "%s has %d panels" % [Levels.NAMES[want], g.facility.panels.size()])
		g.to_menu()
		await t.frames(2)
		t.check(g.title.sheet == Title.Sheet.MAIN and g.title.choice == 0 and Settings.level == want, "and is remembered")
	# The other two that ask first
	for lesson: String in ["BASIC", "ADVANCED"]:
		_choose(t, "TUTORIAL")
		t.check(g.title.sheet == Title.Sheet.TUTORIAL and g.title.choice == 0 and g.state == Game.State.MENU, "TUTORIAL asks which")
		t.press(KEY_ESCAPE)
		t.check(g.title.sheet == Title.Sheet.MAIN and g.title.items()[g.title.choice] == "TUTORIAL", "Esc goes back to its plate")
		t.press(KEY_ENTER)
		_choose(t, "BACK")
		t.check(g.title.sheet == Title.Sheet.MAIN and g.title.items()[g.title.choice] == "TUTORIAL", "so does BACK")
		t.press(KEY_ENTER)
		_choose(t, lesson)
		t.check(g.tutorial and g.advanced == (lesson == "ADVANCED") and g.state == Game.State.PLAY, "%s starts that one" % lesson)
		g.to_menu()
		await t.frames(2)
		t.check(g.title.sheet == Title.Sheet.MAIN and g.title.items()[g.title.choice] == "TUTORIAL", "leaving it ends up at TUTORIAL")
	_choose(t, "CO-OP")
	t.check(g.title.sheet == Title.Sheet.CO_OP and g.state == Game.State.MENU, "CO-OP asks which side")
	_choose(t, "JOIN")
	await t.frames(2)
	t.check(g.address.visible, "JOIN asks for a code")
	t.press(KEY_ESCAPE)
	t.check(not g.address.visible and g.title.sheet == Title.Sheet.CO_OP and g.title.items()[g.title.choice] == "JOIN", "Esc gives up on the code, one step back")
	_choose(t, "HOST")
	t.check(g.state == Game.State.LOBBY, "HOST opens the lobby")
	t.press(KEY_ESCAPE)
	t.check(g.state == Game.State.MENU and g.title.sheet == Title.Sheet.CO_OP and g.title.items()[g.title.choice] == "HOST", "Esc leaves it, back to HOST")
	t.press(KEY_ESCAPE)
	t.check(g.title.sheet == Title.Sheet.MAIN and g.title.items()[g.title.choice] == "CO-OP", "and once more, to CO-OP")
	# What the plates say
	var digits := RegEx.create_from_string("\\d")
	var bare := true
	for s: Title.Sheet in Title.Sheet.values():
		g.title.sheet = s
		bare = bare and g.title.notes().size() == g.title.items().size()
		for note: String in g.title.notes():
			bare = bare and digits.search(note.get_slice("best ", 0)) == null
	g.title.sheet = Title.Sheet.MAIN
	t.check(bare and Levels.NAMES == ["OUTPOST", "STATION", "FACILITY", "COMPLEX"] and Levels.NOTES == ["Easy", "Normal", "Hard", "Unfair"], "no note gives away a number, but for the best time")
	g.state = Game.State.LOBBY
	g.reach.way = Reach.Way.HOME
	g.choose_level(Levels.EASY)
	t.press(KEY_RIGHT)
	t.press(KEY_RIGHT)
	t.check(g.level == Levels.HARD, "the arrows choose in the lobby")
	t.press(KEY_LEFT)
	t.check(g.level == Levels.MEDIUM and Settings.level == Levels.MEDIUM, "both ways")
	g.reach.way = Reach.Way.NONE
	t.press(KEY_LEFT)
	t.check(g.level == Levels.MEDIUM, "but a guest has no say")
	g.state = Game.State.MENU
	# The keys of the tools
	await t.fresh()
	var p := g.player
	g.monster.set_physics_process(false)
	var order: Array[int] = []
	for i in 3:
		t.press(KEY_Q)
		order.append(p.tool)
	t.check(order == [Player.Tool.RADAR, Player.Tool.FLASH, Player.Tool.LIDAR], "Q: radar, bypass board, and round to the lidar")
	g.tracker_holder = p.peer_id
	var by_key: Array[int] = []
	for k: Key in [KEY_2, KEY_3, KEY_4, KEY_1, KEY_0]:
		t.press(k)
		by_key.append(p.tool)
	t.check(by_key == [Player.Tool.RADAR, Player.Tool.FLASH, Player.Tool.TRACKER, Player.Tool.LIDAR, Player.Tool.LIDAR], "2 radar, 3 bypass board, 4 tracker, 1 lidar, and 0 nothing when alone")
	# Paused
	t.press(KEY_ESCAPE)
	await _wait(t, 0.1)
	t.check(g.paused and t.get_tree().paused and g.pause.visible, "Esc pauses")
	t.press(KEY_2)
	t.check(p.tool == Player.Tool.LIDAR, "no swapping tools meanwhile")
	t.press(KEY_DOWN)
	t.press(KEY_ENTER)
	await _wait(t, 0.1)
	t.check(o.page == OptionsUI.Page.OPTIONS and not g.pause.visible, "options from the pause menu")
	t.press(KEY_ESCAPE)
	await _wait(t, 0.1)
	t.check(g.paused and g.pause.visible and not o.visible, "Esc comes back to it, still paused")
	t.press(KEY_UP)
	t.press(KEY_ENTER)
	t.check(not g.paused and not t.get_tree().paused, "RESUME")
	# Cards
	Settings.tips = true
	g.start()
	g.monster.set_physics_process(false)
	var before := g.run_time
	await _wait(t, 0.4)
	t.check(g.tips.at == 0 and g.tips.visible and t.get_tree().paused and g.run_time == before and not g.paused, "cards when a run begins, and the world waits")
	t.press(KEY_ENTER)
	await _wait(t, 0.3)
	t.check(g.tips.at == 1, "Enter turns to the next")
	t.press(KEY_ESCAPE)
	await _wait(t, 0.1)
	t.check(g.paused and not g.tips.visible, "you can pause on top of them")
	t.press(KEY_ESCAPE)
	await _wait(t, 0.1)
	t.check(not g.paused and g.tips.visible and t.get_tree().paused, "and come back to them")
	for i in 4:
		t.press(KEY_ENTER)
		await _wait(t, 0.3)
	t.check(g.tips.at == -1 and not t.get_tree().paused, "five of them alone, then the world goes on")
	g.start()
	await _wait(t, 0.3)
	t.press(KEY_BACKSPACE)
	t.check(g.tips.at == -1 and Settings.tips and not t.get_tree().paused, "skip them all, this once")
	g.start()
	await _wait(t, 0.3)
	t.press(KEY_N)
	t.check(g.tips.at == -1 and not Settings.tips, "or never again")
	g.start()
	t.check(g.tips.at == -1 and not t.get_tree().paused, "and then there are none")
	Settings.tips = true
	g.tutorial = true
	g.tips.start()
	t.check(g.tips.at == -1, "nor in the tutorial")
	g.tutorial = false
	# In co-op nothing waits
	g.players[2] = p
	g.tips.start()
	t.check(g.tips.at == 0 and not t.get_tree().paused and g.tips.count() == 6, "in co-op they do not stop the world, and there is one for the pinger")
	g.tips.close()
	g.players.erase(2)
	Settings.tips = false
	# Leaving
	t.press(KEY_ESCAPE)
	g.pause.choice = 3
	t.press(KEY_ENTER)
	await t.frames(2)
	t.check(g.state == Game.State.MENU and not t.get_tree().paused and not g.paused and g.title.visible, "LEAVE TO MENU")

## By keyboard, on whatever sheet is open.
static func _choose(t: Node, plate: String) -> void:
	for i in t.g.title.items().size():
		if t.g.title.items()[t.g.title.choice] != plate:
			t.press(KEY_DOWN)
	t.press(KEY_ENTER)

static func _wait(t: Node, secs: float) -> void:
	await t.get_tree().create_timer(secs, true).timeout

static func _pick(o: OptionsUI, action: String) -> void:
	for i in OptionsUI.ACTIONS.size():
		if OptionsUI.ACTIONS[i][0] == action:
			o.choice = i

static func _button(t: Node, b: MouseButton) -> void:
	for down: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = b
		e.pressed = down
		t.get_viewport().push_input(e)

static func _sets_off(k: Key, action: String) -> bool:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.pressed = true
	return e.is_action_pressed(action)
