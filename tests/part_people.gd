extends RefCounted
## Names, colours and trails: the lists, what is locked, the CUSTOMISE page by keyboard,
## mouse and controller, and where the names turn up. tests/people.gd has the network.
const PadHelp := preload("res://tests/part_pad.gd")

static func run(t: Node) -> void:
	var g := Game.new()
	t.g = g
	g.skip_intro = true
	t.add_child(g)
	await t.frames(2)
	Settings.called = ""
	Settings.hue = "white"
	Settings.trail = ""
	_lists(t)
	_names(t)
	_file(t)
	await _page(t)
	await _locked(t)
	await _pad(t)
	await _in_a_run(t)
	g.to_menu()

static func _lists(t: Node) -> void:
	t.check(Profiles.hues.map(func(a: Array) -> String: return a[0]) == ["blue", "green", "red", "yellow", "orange", "pink", "cyan", "white"] and Profiles.hues.all(func(a: Array) -> bool: return a.size() == 4 and a[2] is Color and a[3] == ""), "eight colours, free for everybody")
	t.check(Profiles.trails == [["", "NONE", ""]], "and no trail but none")
	t.check((Profiles.hues + Profiles.trails).all(func(a: Array) -> bool: return a[-1] == "" or Achievements.known(a[-1])), "whatever is locked has an achievement that exists")
	t.check("const float REACH = %.1f;" % Recap.TRAIL_WIDE in FileAccess.get_file_as_string("res://shaders/trail_effects.gdshaderinc"), "the map and the shader agree on how wide a trail is")

static func _names(t: Node) -> void:
	var p: Profiles = t.g.profiles
	t.check(p.name_of(1) == "Player 1" and p.colour_of(1) == Profiles.hue("white") and p.trail_of(1) == "", "without a name you are Player 1, in white")
	for a: Array in [["  Ada  ", "Ada"], ["a\nb\tc", "abc"], ["\u202eevil\u200b", "evil"], ["Żółw", "Żółw"], ["Zoë Ångström", "Zoë Ångström"], ["\u6f22\u5b57", ""], ["   ", ""], ["12345678901234567890", "1234567890123456"], ["a%d{b}[E]", "a%d{b}[E]"], ["1234567890abcde fg", "1234567890abcde"], ["Z\u0301\u0301\u0301", "Z"]]:
		var got := Profiles.clean(a[0])
		t.check(got == a[1], "%s becomes '%s'" % [a[0].c_escape(), got])
	var ok := true
	for at in range(32, 0x3000):
		var l := String.chr(at)
		if Profiles.writable(l):
			for face: Font in [Style.HEAD, Style.BODY, Style.DIAL]:
				for form: String in [l, l.to_upper()]:
					var f := form.unicode_at(0)
					ok = ok and (face.has_char(f) or face.fallbacks.any(func(o: Font) -> bool: return o.has_char(f)))
	t.check(ok, "every letter that is let in can be shown in every face, as a capital too")
	for bad: Variant in [null, 7, [], ["a"], [1, 2, 3], ["a", "b", 4], {}]:
		t.check(Profiles.checked(bad) == Profiles.NOBODY, "%s is nobody" % [bad])
	t.check(Profiles.checked(["Bo", "ultraviolet", "sparks"]) == {called = "Bo", hue = "white", trail = ""}, "a colour and a trail that do not exist are left out")

static func _file(t: Node) -> void:
	var p: Profiles = t.g.profiles
	var file := OS.get_temp_dir().path_join("detection-people-%d.cfg" % OS.get_process_id())
	Settings.called = "Ada"
	Settings.hue = "orange"
	Settings.save(file)
	Settings.called = ""
	Settings.hue = "white"
	Settings.load_file(file)
	t.check(p.name_of(1) == "Ada" and p.colour_of(1) == Profiles.hue("orange"), "kept in the settings")
	var bad := ConfigFile.new()
	bad.set_value("settings", "called", "A\nvery long name, far too long")
	bad.set_value("settings", "hue", "plaid")
	bad.set_value("settings", "trail", 12)
	bad.save(file)
	Settings.load_file(file)
	t.check(p.name_of(1) == "Avery long name," and p.colour_of(1) == Profiles.hue("white") and p.trail_of(1) == "", "nonsense in the file does no harm")
	DirAccess.remove_absolute(file)
	Settings.called = ""
	Settings.hue = "white"
	Settings.trail = ""

static func type(t: Node, text: String) -> void:
	for l in text:
		var e := InputEventKey.new()
		e.unicode = l.unicode_at(0)
		e.keycode = OS.find_keycode_from_string(l.to_upper())
		e.pressed = true
		t.get_viewport().push_input(e)

static func click(t: Node, at: Vector2) -> void:
	MenuRows.pointer = at
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = at
	t.get_viewport().push_input(e, true)

static func _page(t: Node) -> void:
	var g: Game = t.g
	var c := g.customise
	c.open()
	await t.frames(2)
	t.check(c.visible and g.title.covered() and not c.typing(), "the page opens over the title")
	t.press(KEY_ENTER)
	type(t, "  hJ Mara")
	t.check(c.typing() and g.state == Game.State.MENU and not g.address.visible, "H and J are letters here")
	t.press(KEY_ENTER)
	t.check(not c.typing() and Settings.called == "hJ Mara", "Enter keeps the name: %s" % Settings.called)
	t.press(KEY_ENTER)
	type(t, "xyz")
	t.press(KEY_ESCAPE)
	t.check(c.visible and not c.typing() and Settings.called == "hJ Mara", "Esc leaves it as it was, and the page open")
	t.press(KEY_ENTER)
	type(t, "漢 and much too long")
	await t.frames(2)
	t.check(c.line.text == "hJ Mara and much", "no more than fits, and nothing that cannot be shown: %s" % c.line.text)
	t.press(KEY_DOWN)
	t.check(not c.typing() and c.part == CustomiseUI.Part.HUE and Settings.called == "hJ Mara and much", "an arrow goes on to the colours")
	t.check(c.look == 7, "where yours is")
	t.press(KEY_RIGHT)
	t.check(Settings.hue == "blue" and g.profiles.colour_of(1) == Profiles.hue("blue"), "left and right choose one")
	t.press(KEY_D)
	t.check(Settings.hue == "green", "as do the keys you walk with")
	t.press(KEY_DOWN)
	t.press(KEY_RIGHT)
	t.check(c.part == CustomiseUI.Part.TRAIL and Settings.trail == "", "there is only one trail: none")
	t.press(KEY_DOWN)
	t.press(KEY_ENTER)
	t.check(not c.visible and g.state == Game.State.MENU and g.title.sheet == Title.Sheet.MAIN, "Back closes it, and nothing behind it has moved")
	# By mouse
	c.open()
	await t.frames(2)
	click(t, c._swatch(2).get_center())
	t.check(Settings.hue == "red" and c.part == CustomiseUI.Part.HUE, "a click takes a colour")
	click(t, c._field().get_center())
	t.check(c.typing(), "and one on the name writes it")
	click(t, c._back().get_center())
	t.check(not c.visible and Settings.called == "hJ Mara and much", "Back by mouse, and the name is kept")
	c.open()
	t.press(KEY_ESCAPE)
	t.check(not c.visible and g.state == Game.State.MENU, "so does Esc")
	for px: Vector2 in [Vector2(1280, 720), Vector2(1920, 1080), Vector2(900, 900)]:
		c.size = px
		var on := Rect2(Vector2.ZERO, px)
		t.check(on.encloses(c._sheet()) and c._sheet().encloses(c._swatch(7)) and c._back().position.y > c._plate().end.y + CustomiseUI.GLASS.y + 20, "fits %d x %d" % [px.x, px.y])
	c.size = c.get_viewport_rect().size

## With entries made up for this, for there are none yet.
static func _locked(t: Node) -> void:
	var g: Game = t.g
	var c := g.customise
	var had := Feats.done.duplicate()
	Feats.done = {}
	Profiles.hues.append(["test", "TEST", Color(0.5, 0.2, 0.9), "ratman"])
	Profiles.trails.append(["test", "TEST", "cecil"])
	Settings.hue = "test"
	Settings.trail = "test"
	t.check(g.profiles.colour_of(1) == Profiles.hue("white") and g.profiles.trail_of(1) == "", "what is locked does not count, whatever the settings say")
	Settings.hue = "white"
	Settings.trail = ""
	c.open()
	t.press(KEY_DOWN)
	t.press(KEY_RIGHT)
	await t.frames(2)
	t.check(c.look == 8 and Settings.hue == "white", "a locked colour can be looked at, and not taken")
	t.press(KEY_DOWN)
	t.press(KEY_RIGHT)
	await t.frames(2)
	t.check(c.look == 1 and Settings.trail == "" and c.glass.material.get_shader_parameter("effect") == 1, "nor can a trail, but you see what it would be")
	Feats.done = {"ratman": 1, "cecil": 1}
	t.press(KEY_LEFT)
	t.press(KEY_RIGHT)
	t.press(KEY_UP)
	t.press(KEY_DOWN)
	t.press(KEY_UP)
	t.press(KEY_RIGHT)
	t.check(Settings.trail == "test" and Settings.hue == "test" and g.profiles.colour_of(1) == Color(0.5, 0.2, 0.9) and g.profiles.trail_of(1) == "test", "until the achievement opens them")
	t.press(KEY_ESCAPE)
	# On the map at the end
	g.start()
	await t.frames(2)
	for i in 30:
		g.record.step(1, g.player.global_position + Vector3(0, 0, -i), i)
	g.recap.prepare(g.record, false)
	t.check(g.recap.trail_mats.size() == 1 and g.recap.trail_mats[0].get_shader_parameter("effect") == 1, "the map draws the trail")
	Settings.trail = ""
	g.recap.prepare(g.record, false)
	t.check(g.recap.trail_mats.is_empty(), "and nothing at all for none")
	Settings.hue = "white"
	g.to_menu()
	Profiles.hues.pop_back()
	Profiles.trails.pop_back()
	Feats.done = had
	await t.frames(2)

static func _pad(t: Node) -> void:
	var g: Game = t.g
	var c := g.customise
	Settings.called = ""
	c.open()
	PadHelp.tap(t, JOY_BUTTON_A)
	t.check(c.typing() and Pad.mode() == Pad.Mode.TYPING, "A begins to write")
	PadHelp.tap(t, JOY_BUTTON_DPAD_DOWN)
	PadHelp.tap(t, JOY_BUTTON_DPAD_DOWN)
	PadHelp.tap(t, JOY_BUTTON_DPAD_RIGHT)
	for i in 3:
		PadHelp.tap(t, JOY_BUTTON_DPAD_DOWN)
	t.check(c.line.text == "Bd", "the D-pad spells, a capital first: %s" % c.line.text)
	PadHelp.tap(t, JOY_BUTTON_X)
	t.check(c.line.text == "BD", "X changes its size")
	PadHelp.tap(t, JOY_BUTTON_Y)
	PadHelp.tap(t, JOY_BUTTON_DPAD_RIGHT)
	PadHelp.tap(t, JOY_BUTTON_DPAD_UP)
	t.check(c.line.text == "BD !", "Y is a space: %s" % c.line.text)
	PadHelp.tap(t, JOY_BUTTON_DPAD_LEFT)
	PadHelp.tap(t, JOY_BUTTON_A)
	t.check(Settings.called == "BD" and not c.typing() and c.visible, "A is done")
	PadHelp.tap(t, JOY_BUTTON_DPAD_DOWN)
	PadHelp.tap(t, JOY_BUTTON_DPAD_RIGHT)
	t.check(Settings.hue == "blue", "and then the colours")
	PadHelp.tap(t, JOY_BUTTON_B)
	t.check(not c.visible, "B closes the page")
	t.press(KEY_F5)
	Settings.called = ""
	Settings.hue = "white"

static func _in_a_run(t: Node) -> void:
	var g: Game = t.g
	Settings.called = "Me"
	g._begin(9, PackedInt32Array([1, 2, 3, 4]), false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.tips.close()
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	g.profiles._who[2] = Profiles.checked(["Mara", "pink", ""])
	g.profiles._who[3] = Profiles.checked(["Mara", "pink", ""])
	t.check(g.profiles.name_of(1) == "Me" and g.profiles.name_of(4) == "Player 4", "four in a run, one of them unnamed")
	g.ping_team()
	var marks := g.player.radar.contacts
	t.check(marks.filter(func(m: Dictionary) -> bool: return m.label == "Mara" and m.color == Profiles.hue("pink")).size() == 2, "two may have the same name and colour")
	g._player_caught(2, g.players[2].global_position)
	t.check(g.message == "Mara  DOWN", "what the screen says: %s" % g.message)
	g._player_gone(3)
	t.check(g.message == "Mara  DISCONNECTED" and g.profiles.name_of(3) == "Mara" and g.profiles.number_of(3) == 3, "and who left is still known")
	for id: int in g.remains:
		g.remains[id].bagged = true
		t.check(g.remains[id].prompt().ends_with("TAKE REMAINS, Mara"), "whose remains: %s" % g.remains[id].prompt())
	g.player.radar.contacts.clear()
	g.ping_team()
	t.check(g.remains.is_empty() or marks != g.player.radar.contacts and g.player.radar.contacts.any(func(m: Dictionary) -> bool: return m.label == "Mara, remains" and m.color == Profiles.faded(Profiles.hue("pink"))), "the pinger has them in a faded colour")
	t.check(g.recap.colour(2) == Profiles.hue("pink") and g.recap.colour(RunLog.IT) == Recap.RED, "the map at the end uses them")
	var got := Recap.fitted("W".repeat(16), 98.0, 16)
	t.check(Style.wide_of(got[0], got[1]) <= 98.0 and got[1] >= 12, "the widest name is cut to fit: %s" % got[0])
	Settings.called = ""
