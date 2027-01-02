extends RefCounted
## Achievements: each is earned when it should be, and not when it just should not; the list,
## the note, and the file. What guests see of it is in tests/feats.gd.

const IDS := ["certified", "zero", "mawson", "progress", "alone", "overstimulated", "smell", "address", "cooling", "ratman", "love", "plan", "blueprints",
	"back", "cecil", "keep", "radaro", "tundra", "undetected", "echolocation", "ethical", "o2"]

static func run(t) -> void:
	_table(t)
	await t.fresh()
	await _out(t)
	await _tools(t)
	await _long(t)
	await _together(t)
	await _map(t)
	await _tank(t)
	await _lessons(t)
	_file(t)
	await _note(t)
	await _list(t)
	Feats.done = {}
	Feats.lessons = {}
	Feats.waiting.clear()

static func begin(t, level := Levels.MEDIUM, ids := [1]) -> Game:
	var g: Game = t.g
	Feats.done = {}
	Feats.waiting.clear()
	g.tutorial = false
	g._begin(21, PackedInt32Array(ids), false, level)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.tips.close()
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	for p: Player in g.players.values():
		p.set_physics_process(false)
	return g

static func has(ids: Array) -> bool:
	return ids.all(func(id: String) -> bool: return Feats.has(id))

static func none(ids: Array) -> bool:
	return not ids.any(func(id: String) -> bool: return Feats.has(id))

static func _table(t) -> void:
	var ids := Achievements.ALL.map(func(a: Array) -> String: return a[0])
	t.check(ids == IDS, "all 22 of them, in their order")
	var icons: GDScript = load("res://scripts/feat_icons.gd")
	var drawn := icons.get_script_method_list().map(func(m: Dictionary) -> String: return m.name)
	t.check(ids.all(func(id: String) -> bool: return id in drawn), "each has a picture")
	var fits := Achievements.ALL.all(func(a: Array) -> bool:
		return a.size() == 4 and a[3] != "" and MenuRows.width(a[2], Style.SMALL) < FeatsUI.CELL.x - FeatsUI.TEXT - 8 and MenuRows.width(a[1], 17, Style.HEAD) < FeatsUI.CELL.x - FeatsUI.TEXT - 30 and MenuRows.width(a[3], 17) < 800)
	t.check(fits, "and words that fit on its plate")
	t.check(not Feats.FILE.is_empty() and not Settings.persist, "the real file is left alone")

## Getting out, and what that says.
static func _out(t) -> void:
	var feats := ["zero", "mawson", "progress", "alone"]
	var ok := true
	for lv in 4:
		var g := begin(t, lv)
		g._player_out.rpc()
		ok = ok and Feats.has(feats[lv]) and feats.filter(func(id: String) -> bool: return Feats.has(id)).size() == 1
	t.check(ok, "one for each difficulty")
	var clean := ["cooling", "love", "undetected", "echolocation", "ethical"]
	t.check(has(clean) and none(["keep", "back", "address", "radaro"]), "hands off everything: all of those at once")
	var g := begin(t)
	g.catch_player(g.player)
	t.check(g.state == Game.State.DEAD and Feats.done.is_empty(), "nothing of the kind for dying")
	# One thing at a time that spoils them
	g = begin(t)
	g.entity_broke_speaker(0)
	g._player_out.rpc()
	t.check(none(["love", "address"]) and has(["cooling", "ethical"]), "a broken speaker: not everything in it was loved")
	g = begin(t)
	g._panel_down(0, true)
	g._player_out.rpc()
	t.check(none(["love"]) and has(["cooling"]), "nor with a smashed panel")
	g = begin(t)
	g._panel_down(0, false)
	g._door_moved(0, true)
	g._player_out.rpc()
	t.check(has(["love"]), "hacking one and closing a door do no harm")
	g = begin(t)
	g._door_wrecked(0)
	g._player_out.rpc()
	t.check(none(["love"]) and has(["cooling"]), "a wrecked door does")
	g = begin(t)
	g.burst_coolant()
	g._player_out.rpc()
	t.check(g.frozen and none(["love", "cooling"]) and has(["mawson"]), "nor cool, once the bay has burst")
	g = begin(t)
	g.request_speaker(0, true)
	g.request_speaker(0, false)
	g._player_out.rpc()
	t.check(none(["ethical"]) and has(["love", "undetected"]), "a speaker is a concern")
	g = begin(t)
	for i in g.facility.panels.size():
		g._panel_down(i, false)
	g.end_hush()
	t.check(g.escaping and g.facility.speakers[0].on, "the alarm sets them all off")
	g._player_out.rpc()
	t.check(has(["ethical"]), "but that is nobody's doing")
	g = begin(t)
	g.use_flash()
	g._player_out.rpc()
	t.check(none(["ethical"]), "the bypass board is")
	g = begin(t)
	g.god = true
	g._player_out.rpc()
	t.check(Feats.has("mawson"), "what does not count is the mode, not the switch")
	g.god = false
	g.mode = Game.Mode.PRACTICE
	g = begin(t)
	g._player_out.rpc()
	g.mode = Game.Mode.ESCAPE
	t.check(Feats.done.is_empty(), "practice earns nothing, even with nothing switched on")
	# The cradle
	for lv: int in [Levels.EASY, Levels.MEDIUM]:
		g = begin(t, lv)
		g.player.global_position = g.facility.ranging.cradle.global_position
		g.request_dock(true)
		t.check(g.dock_holder == 1, "the lidar is in the cradle")
		g._player_out.rpc()
		t.check(Feats.has("keep") == (lv == Levels.MEDIUM), "and stays there: %s" % ["not enough in the OUTPOST", "they can keep it"][lv])
	g = begin(t, Levels.COMPLEX)
	g.player.global_position = g.facility.rangings[1].cradle.global_position
	g.request_dock(true)
	t.check(g.dock_of(1) == g.facility.rangings[1], "COMPLEX has a second cradle")
	g._player_out.rpc()
	t.check(Feats.has("keep"), "which will do as well")

static func _tools(t) -> void:
	var g := begin(t)
	var p := g.player
	p.set_physics_process(true)
	p.select(Player.Tool.LIDAR)
	p.swap_left = 0.0
	await t.frames(3)
	Input.action_press("use_tool")
	await t.frames(4)
	Input.action_release("use_tool")
	await t.frames(2)
	t.check(Feats.lidar and not Feats.radar, "the lidar was used")
	p.select(Player.Tool.RADAR)
	p.swap_left = 0.0
	await t.frames(3)
	t.check(not Feats.radar, "holding the radar is not using it")
	g._player_out.rpc()
	t.check(none(["undetected"]) and has(["echolocation"]), "one spoiled, the other not")
	g = begin(t)
	p = g.player
	t.check(not Feats.lidar, "a new run starts clean")
	p.set_physics_process(true)
	p.select(Player.Tool.RADAR)
	p.swap_left = 0.0
	await t.frames(3)
	Input.action_press("use_tool")
	await t.frames(4)
	Input.action_release("use_tool")
	g._player_out.rpc()
	t.check(has(["undetected"]) and none(["echolocation"]), "and the other way about")
	# The opening fires the lidar by itself
	g = begin(t)
	g.state = Game.State.INTRO
	Feats.used("lidar")
	g.state = Game.State.PLAY
	t.check(not Feats.lidar, "the opening scene does not count")
	# The bypass board
	for i in 4:
		g.use_flash()
	t.check(none(["overstimulated", "smell"]), "four times is not enough")
	g.use_flash()
	t.check(has(["overstimulated"]) and none(["smell"]), "five are")
	for d: float in [2.2, 1.8]:
		g.monster.global_position = g.player.global_position + Vector3(d, 2.4, 0)
		g.use_flash()
		t.check(Feats.has("smell") == (d < 2.0), "%.1f m from it" % d)
	g = begin(t)
	g.monster.global_position = Vector3(g.player.global_position.x, Crawlways.FLOOR, g.player.global_position.z)
	g.use_flash()
	t.check(none(["smell"]), "a floor apart is not close")
	# The collar
	for n: int in [3, 4]:
		g = begin(t, Levels.HARD)
		g.tracker_holder = 1
		for i in n:
			g.request_speaker(i, true)
		g.press_tracker()
		t.check(g.tracker_left > 0.0 and Feats.has("cecil") == (n == 4), "it is called with %d speakers on" % n)

static func _long(t) -> void:
	var g := begin(t)
	var p := g.player
	p.global_position = Crawlways.foot(g.facility.crawl.bore.keys()[0])
	Feats.crawled = Feats.UNDERGROUND - 0.2
	await t.frames(4)
	t.check(none(["ratman"]), "not quite ten minutes in the tunnels")
	await t.frames(20)
	t.check(has(["ratman"]), "ten minutes")
	p.global_position = g.facility.cell_pos(g.facility.exit_cell)
	var was := Feats.crawled
	await t.frames(10)
	t.check(Feats.crawled == was, "only in there")
	Feats.breathless = Feats.BREATHLESS - 0.2
	await t.frames(20)
	t.check(none(["o2"]), "breathing")
	p.holding = true
	await t.frames(20)
	t.check(has(["o2"]), "three minutes without")
	p.holding = false
	Feats.open_for = Feats.DRAUGHT - 0.2
	await t.frames(20)
	t.check(none(["tundra"]), "the way out is shut")
	for i in g.facility.panels.size():
		g._panel_down(i, false)
	g.end_hush()
	await t.frames(20)
	t.check(has(["tundra"]), "open for five minutes")
	g.set_paused(true)
	was = Feats.open_for
	await t.frames(10)
	t.check(Feats.open_for == was, "none of it runs on while the game is paused")
	g.set_paused(false)
	g = begin(t, Levels.MEDIUM, [1, 2])
	g.escaping = true
	Feats.open_for = Feats.DRAUGHT
	g.catch_player(g.player)
	await t.frames(10)
	t.check(none(["tundra"]) and g.state == Game.State.PLAY, "nor for the dead")

static func _together(t) -> void:
	var g := begin(t, Levels.MEDIUM, [1, 2])
	for s in g.facility.speakers.slice(1):
		g.entity_broke_speaker(s.index)
	await t.frames(20)
	t.check(none(["address"]), "one speaker left")
	g.entity_broke_speaker(0)
	await t.frames(20)
	t.check(has(["address"]), "none")
	for lv: int in [Levels.EASY, Levels.MEDIUM]:
		g = begin(t, lv, [1, 2])
		for b in g.facility.batteries.size() - 1:
			g._battery_taken(b, 1 + b % 2)
		await t.frames(20)
		t.check(none(["radaro"]), "one battery left")
		g._battery_taken(g.facility.batteries.size() - 1, 2)
		await t.frames(20)
		t.check(Feats.has("radaro") == (lv == Levels.MEDIUM), "all of them, between two: %s" % ["too easy in the OUTPOST", "yes"][lv])
	# What a friend does with their own hands is theirs
	g = begin(t, Levels.MEDIUM, [1, 2])
	g._overload()
	g._player_out.rpc()
	t.check(has(["ethical"]), "a friend's bypass board is their business")
	g = begin(t, Levels.HARD, [1, 2])
	g.players[2].escaped = true
	g._check_over()
	g.catch_player(g.player)
	t.check(g.state == Game.State.WON and Feats.done.is_empty(), "a friend got out, and you did not")

## Dots in this share of the cells, as the map at the end wants them.
static func _scan(g: Game, share: float) -> void:
	var f := g.facility
	for c in f.cells.slice(0, roundi(f.cells.size() * share)):
		for i in Recap.ENOUGH + 1:
			g.record.add(f.cell_pos(c) + Vector3(i * 0.3 - 0.9, 0.0, 0.1), RunLog.WALL, 1.0)

static func _map(t) -> void:
	for a: Array in [[Levels.HARD, 0.91, true, "plan"], [Levels.HARD, 0.88, true, ""], [Levels.HARD, 0.12, true, ""], [Levels.HARD, 0.08, true, "blueprints"], [Levels.COMPLEX, 0.08, true, "blueprints"],
			[Levels.MEDIUM, 0.91, true, ""], [Levels.MEDIUM, 0.0, true, ""], [Levels.HARD, 0.91, false, "plan"], [Levels.HARD, 0.05, false, ""]]:
		var g := begin(t, a[0])
		_scan(g, a[1])
		if a[2]:
			g._player_out.rpc()
		else:
			g.catch_player(g.player)
		var got := ["plan", "blueprints"].filter(func(id: String) -> bool: return Feats.has(id))
		t.check(got == ([a[3]] if a[3] else []), "%s, %d%% of it mapped, %s: %s" % [Levels.NAMES[a[0]], roundi(g.recap.share * 100), "out" if a[2] else "caught", a[3] if a[3] else "nothing"])
	await t.frames(1)

static func _tank(t) -> void:
	var g := begin(t, Levels.MEDIUM, [1, 2])
	g.catch_player(g.player)
	t.check(none(["back"]), "caught")
	g.in_tank = 1
	g._clone_steps_out(1)
	t.check(g.player.alive and has(["back"]), "and grown again")
	g = begin(t, Levels.MEDIUM, [1, 2])
	g.catch_player(g.players[2])
	g.in_tank = 2
	g._clone_steps_out(2)
	t.check(none(["back"]), "a friend, but not you")
	g = begin(t)
	g.sample = Game.Sample.WAITING
	g.catch_player(g.player)
	t.check(await t.until(func() -> bool: return g.wake_clock >= 0.0, 12.0) and none(["back"]), "alone, you come to in the tank")
	t.check(await t.until(func() -> bool: return g.player.alive, 12.0) and has(["back"]), "and step out")

static func _lessons(t) -> void:
	var g: Game = t.g
	Feats.done = {}
	Feats.lessons = {}
	for second: bool in [false, true]:
		g.start_tutorial(second)
		g.player.set_physics_process(false)
		g.monster.set_physics_process(false)
		g.use_flash()
		for i in g.facility.panels.size():
			g._panel_down(i, false)
		t.check(none(["certified"]), "not before the end")
		g._player_out.rpc()
		await t.frames(2)
		t.check(g.state == Game.State.WON and Feats.has("certified") == second and Feats.count() == int(second), "both tutorials, and nothing else for them" if second else "one tutorial is half of it")
	Feats.done = {}
	Feats.lessons = {}
	g.start_tutorial()
	g._player_out.rpc()
	g.start_tutorial()
	g._player_out.rpc()
	t.check(none(["certified"]), "the same one twice does not do")
	g.to_menu()
	await t.frames(2)

static func _file(t) -> void:
	var path := OS.get_temp_dir().path_join("detection-feats-%d.cfg" % OS.get_process_id())
	Feats.done = {"zero": 1798800000}
	Feats.lessons = {"basic": true}
	Feats.save(path)
	# Another copy of the game adds one meanwhile
	Feats.done = {"mawson": 1798800001}
	Feats.lessons = {}
	Feats.save(path)
	Feats.done = {}
	Feats.lessons = {}
	Feats.load_file(path)
	t.check(Feats.done == {"zero": 1798800000, "mawson": 1798800001} and Feats.lessons == {"basic": true} and Feats.count() == 2, "saved and loaded, and nothing lost between two copies")
	t.check(not FileAccess.file_exists(path + ".new"), "with no leftovers")
	var bad := ConfigFile.new()
	bad.set_value("done", "zero", "yes")
	bad.set_value("done", "mawson", -5)
	bad.set_value("done", "back", 1.5)
	bad.set_value("done", "from_later", 1798800000)
	bad.set_value("done", "o2", 1798800000)
	bad.set_value("lessons", "basic", 7)
	bad.set_value("lessons", "other", true)
	bad.save(path)
	Feats.done = {}
	Feats.lessons = {}
	Feats.load_file(path)
	t.check(Feats.done.keys() == ["from_later", "o2"] and Feats.count() == 1 and Feats.lessons.is_empty(), "nonsense is ignored, and what a newer version wrote is kept")
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("[done\nzero==={{{\u0001")
	f.close()
	Feats.done = {}
	Feats.load_file(path)
	t.check(Feats.done.is_empty(), "a broken file is no file")
	Feats.award("zero")
	Feats.save(path)
	Feats.done = {}
	Feats.load_file(path)
	t.check(Feats.has("zero"), "and is written afresh")
	DirAccess.remove_absolute(path)
	Feats.award("zero")
	Feats.waiting.clear()
	Feats.award("zero")
	Feats.award("no such thing")
	t.check(Feats.waiting.is_empty() and Feats.count() == 1, "nothing is earned twice")

static func _note(t) -> void:
	var g := begin(t, Levels.MEDIUM, [1, 2])
	var n := g.feat_note
	n.id = ""
	Feats.waiting.clear()
	await t.frames(2)
	t.check(not n.visible, "no note without a reason")
	g.catch_player(g.player)
	Feats.award("zero")
	Feats.award("love")
	await t.frames(3)
	t.check(not n.visible and Feats.waiting.size() == 2, "a death is not the moment")
	t.check(await t.until(func() -> bool: return n.visible, 9.0) and not n.held() and not g.player.alive, "but afterwards, for who is still looking on")
	g = begin(t)
	n.id = ""
	Feats.waiting.assign(["zero", "love"])
	g.state = Game.State.INTRO
	await t.frames(3)
	t.check(not n.visible, "nor is the opening")
	g.state = Game.State.PLAY
	await t.frames(20)
	t.check(n.visible and n.id == "zero", "then the first")
	var r := n.plate()
	t.check(r.end.x <= n.size.x - Style.MARGIN + 1.0 and r.position.y >= Style.MARGIN - 1.0 and r.position.x > n.size.x * 0.6, "at the top right")
	g.open_board(g.facility.boards[0])
	await t.frames(3)
	t.check(not n.visible, "it makes way for the office board")
	g.board.close()
	await t.frames(3)
	t.check(n.visible and n.id == "zero", "and comes back")
	t.check(await t.until(func() -> bool: return n.id == "love", 9.0), "the next one after it")
	t.check(MenuRows.width(Achievements.title("love"), 18, Style.HEAD) + 66 < n.plate().size.x, "as wide as its name")
	g.set_paused(true)
	t.check(await t.until(func() -> bool: return not n.visible and n.id == "", 9.0) and Feats.waiting.is_empty(), "and it goes again, also in the pause menu")
	g.set_paused(false)
	g._player_out.rpc()
	await t.frames(20)
	t.check(g.state == Game.State.WON and n.visible, "on the last screen")
	g.to_menu()
	await t.frames(5)
	t.check(n.visible, "and on the title")
	t.check(Sfx.bus("feat") == "interface", "its sound goes by the interface slider")

static func _list(t) -> void:
	var g: Game = t.g
	var all := Achievements.ALL.size()
	g.title.sheet = Title.Sheet.MAIN
	g.title.choice = 0
	for i in Title.ITEMS.find("ACHIEVEMENTS"):
		t.press(KEY_DOWN)
	t.press(KEY_ENTER)
	var l := g.feats
	l.set_anchors_preset(Control.PRESET_TOP_LEFT)
	l.size = Vector2(1280, 720) # there is no window here to be that small
	t.check(l.visible and g.title.covered() and l.choice == 0, "ACHIEVEMENTS opens the list")
	await t.frames(2)
	t.check(l._sheet().position.y >= 0 and l._sheet().end.y <= l.size.y and l._sheet().end.x <= l.size.x, "which fits on the screen (%d rows of %d)" % [l.shown(), FeatsUI.rows()])
	t.check(l.shown() < FeatsUI.rows(), "but not all at once")
	t.press(KEY_RIGHT)
	t.press(KEY_RIGHT)
	t.check(l.choice == 1, "across")
	t.press(KEY_LEFT)
	t.press(KEY_LEFT)
	t.check(l.choice == 0, "and back")
	var seen := true
	for i in FeatsUI.rows() - 1:
		t.press(KEY_DOWN)
		seen = seen and l.choice == (i + 1) * 2 and l._row(l.choice).has_area()
	t.check(seen and l.top == FeatsUI.rows() - l.shown(), "down, and the list goes along")
	t.press(KEY_DOWN)
	t.check(l._is_back(l.choice), "to the last row")
	t.press(KEY_DOWN)
	t.check(l.choice == 0 and l.top == 0, "and round")
	t.press(KEY_UP)
	t.press(KEY_ENTER)
	t.check(not l.visible and g.state == Game.State.MENU and g.title.items()[g.title.choice] == "ACHIEVEMENTS", "Back is back at its plate")
	t.press(KEY_ENTER)
	t.press(KEY_H)
	t.check(g.state == Game.State.MENU, "nothing behind it listens")
	t.press(KEY_ESCAPE)
	t.check(not l.visible, "Esc closes it too")
	# By mouse
	await _mouse(t, g.title._row(Title.ITEMS.find("ACHIEVEMENTS")).get_center(), MOUSE_BUTTON_LEFT)
	t.check(l.visible, "a click opens it")
	await _mouse(t, l._row(5).get_center())
	t.check(l.choice == 5, "pointing chooses")
	await _mouse(t, l._row(5).get_center(), MOUSE_BUTTON_WHEEL_DOWN)
	t.check(l.top == 1 and l.choice == 7, "the wheel scrolls (%d, %d)" % [l.top, l.choice])
	for i in 20:
		await _mouse(t, l._row(7).get_center(), MOUSE_BUTTON_WHEEL_DOWN)
		if l.top == FeatsUI.rows() - l.shown():
			break
	t.check(l._row(all - 1).has_area() and not l._row(0).has_area(), "to the end and no further")
	await _mouse(t, l._row(all).get_center(), MOUSE_BUTTON_LEFT)
	t.check(not l.visible, "and a click on Back leaves")
	# By controller
	var Hand := load("res://tests/part_pad.gd")
	Hand.tap(t, JOY_BUTTON_A)
	t.check(l.visible and Pad.active, "A opens it")
	Hand.tap(t, JOY_BUTTON_DPAD_DOWN)
	Hand.tap(t, JOY_BUTTON_DPAD_RIGHT)
	t.check(l.choice == 3, "the D-pad walks through it")
	Hand.tap(t, JOY_BUTTON_B)
	t.check(not l.visible and g.state == Game.State.MENU, "B closes it")
	t.press(KEY_F5)
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# The title has seven plates now
	g.title.sheet = Title.Sheet.MAIN
	t.check(g.title._row(Title.ITEMS.size() - 1).end.y < g.title.size.y - Style.MARGIN - 20, "seven plates fit on the title")

static func _mouse(t, at: Vector2, b := MOUSE_BUTTON_NONE) -> void:
	var m := InputEventMouseMotion.new()
	m.position = at
	t.get_viewport().push_input(m, true)
	await t.frames(2)
	if b != MOUSE_BUTTON_NONE:
		for down: bool in [true, false]:
			var e := InputEventMouseButton.new()
			e.button_index = b
			e.position = at
			e.pressed = down
			t.get_viewport().push_input(e, true)
	await t.frames(2)
