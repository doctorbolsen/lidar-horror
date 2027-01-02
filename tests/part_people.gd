extends RefCounted
## Names, colours, effects and trails: the lists, what is locked, the CUSTOMISE page by keyboard,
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
	Settings.guise = ""
	Settings.trail = ""
	_lists(t)
	_names(t)
	await _effects(t)
	_file(t)
	await _page(t)
	await _locked(t)
	await _pad(t)
	await _in_a_run(t)
	g.to_menu()

static func _lists(t: Node) -> void:
	t.check(Profiles.hues.filter(func(a: Array) -> bool: return a[3] == "").map(func(a: Array) -> String: return a[0]) == ["blue", "green", "red", "yellow", "orange", "pink", "cyan", "white"] and Profiles.hues.all(func(a: Array) -> bool: return a.size() == 4 and a[2] is Color), "eight colours, free for everybody")
	t.check(_locks(Profiles.hues) == {electric_blue = "overstimulated", electric_yellow = "radaro", light_electric_blue = "itsme"}, "and three to be earned")
	t.check(_locks(Profiles.guises) == {glow = "alone", frost = "tundra", outline = "undetected", dots = "plan", fade = "spyware"} and Profiles.guises[0] == ["", "NONE", ""], "five effects on a name, all to be earned")
	t.check(Profiles.trails == [["", "NONE", ""], ["glow", "GLOW", "alone"], ["fade", "FADE", "spyware"]], "and two on a trail, in the order the shader knows them by")
	t.check((Profiles.hues + Profiles.guises + Profiles.trails).all(func(a: Array) -> bool: return a[-1] == "" or Achievements.known(a[-1])), "whatever is locked has an achievement that exists")
	var near := 9.0
	for a in Profiles.hues:
		for b in Profiles.hues:
			if a != b:
				near = minf(near, Vector3(a[2].r - b[2].r, a[2].g - b[2].g, a[2].b - b[2].b).length())
	t.check(near > 0.25, "no two colours are alike (%.2f)" % near)
	t.check(Recap.INSTEAD.all(func(id: String) -> bool: return "const int %s = %d;" % [id.to_upper(), CustomiseUI.place(id)] in FileAccess.get_file_as_string("res://shaders/trail_effects.gdshaderinc")), "and the one that draws the route itself has the number the shader thinks")
	t.check("const float REACH = %.1f;" % Recap.TRAIL_WIDE in FileAccess.get_file_as_string("res://shaders/trail_effects.gdshaderinc"), "the map and the shader agree on how wide a trail is")

static func _locks(list: Array[Array]) -> Dictionary:
	var out := {}
	for a in list:
		if a[-1]:
			out[a[0]] = a[-1]
	return out

## The effects themselves: what is remembered of them, and that none of them changes anything else.
static func _effects(t: Node) -> void:
	var on := Control.new()
	t.add_child(on)
	on.draw.connect(func() -> void:
		for a in Profiles.guises + ([["sparks"]] as Array[Array]):
			for text: String in ["", " ", "Mara", "Żółw 100%s [E]", "W".repeat(16)]:
				for face: Font in [Style.DIAL, Style.BODY, Style.HEAD]:
					NameTag.write(on, face, Vector2(20, 40), text, 15, Color.WHITE, a[0], 6)
		t.set_meta("drawn", NameTag._meshes.size())
		var before := Time.get_ticks_usec()
		for i in 200:
			NameTag.write(on, Style.DIAL, Vector2(20, 40), "Nr %d" % i, 14, Color.WHITE, "dots")
		t.set_meta("took", (Time.get_ticks_usec() - before) / 200.0 / 1000.0))
	on.queue_redraw()
	await t.frames(3)
	t.check(t.get_meta("drawn", 0) == 30, "dots and frost are worked out once for each name, face and size (%d)" % t.get_meta("drawn", 0))
	t.check(NameTag._meshes.size() == NameTag.KEPT and NameTag._shapes.size() <= NameTag.LETTERS, "and not kept for ever (%.2f ms for a new one)" % t.get_meta("took", 0.0))
	var mesh := NameTag._mesh(Style.DIAL, "Mara", 14, false)
	var box := mesh.get_aabb()
	t.check(box.position.x > -2 and box.end.x < Style.wide_of("Mara", 14, Style.DIAL) + 2 and box.position.y > -14 and box.end.y < 3 and box.size.y > 8, "the dots lie where the letters are: %s" % box)
	on.queue_free()
	var least := 1.0
	var most := 0.0
	for i in 400: # the real clock: as good a part of a breath as comes along
		least = minf(least, NameTag.breath())
		most = maxf(most, NameTag.breath())
	t.check(least >= NameTag.FAINT and most <= 1.0 and NameTag.BREATH > 3.0, "the fade never takes a name away, and is slow")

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
	for bad: Variant in [null, 7, [], ["a"], [1, 2, 3], ["a", "b", 4], ["a", "b", "c"], ["a", "red", "", 4], {}]:
		t.check(Profiles.checked(bad) == Profiles.NOBODY, "%s is nobody" % [bad])
	t.check(Profiles.checked(["Bo", "ultraviolet", "confetti", "sparks"]) == {called = "Bo", hue = "", guise = "", trail = ""} and Profiles.checked(["Bo", "red", "dots", "fade"]) == {called = "Bo", hue = "red", guise = "dots", trail = "fade"}, "a colour and effects that do not exist are left out")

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
	bad.set_value("settings", "guise", "sparks")
	bad.set_value("settings", "trail", 12)
	bad.save(file)
	Settings.load_file(file)
	t.check(p.name_of(1) == "Avery long name," and p.colour_of(1) == Profiles.hue("white") and p.trail_of(1) == "" and p.guise_of(1) == "", "nonsense in the file does no harm")
	DirAccess.remove_absolute(file)
	Settings.called = ""
	Settings.hue = "white"
	Settings.guise = ""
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
	t.check(c.look == 8 and Settings.hue == "white", "the next is locked")
	for i in 3:
		t.press(KEY_RIGHT)
	t.check(Settings.hue == "blue" and g.profiles.colour_of(1) == Profiles.hue("blue"), "left and right choose one, all the way round")
	t.press(KEY_D)
	t.check(Settings.hue == "green", "as do the keys you walk with")
	t.press(KEY_DOWN)
	t.check(c.part == CustomiseUI.Part.GUISE and c.look == 0 and Settings.hue == "green", "down goes on to the effects, and your colour stays")
	t.press(KEY_RIGHT)
	t.check(c.look == 1 and Settings.guise == "", "all of them are locked as yet")
	t.press(KEY_DOWN)
	t.press(KEY_RIGHT)
	t.check(c.part == CustomiseUI.Part.TRAIL and Settings.trail == "", "and so are the trails")
	t.press(KEY_DOWN)
	t.press(KEY_ENTER)
	t.check(not c.visible and g.state == Game.State.MENU and g.title.sheet == Title.Sheet.MAIN, "Back closes it, and nothing behind it has moved")
	# By mouse
	c.open()
	await t.frames(2)
	click(t, c._swatch(2).get_center())
	t.check(Settings.hue == "red" and c.part == CustomiseUI.Part.HUE, "a click takes a colour")
	click(t, c._guise(3).get_center())
	t.check(c.part == CustomiseUI.Part.GUISE and c.look == 3 and Settings.guise == "", "and one on an effect looks at it")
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
		t.check(on.encloses(c._sheet()) and c._sheet().encloses(c._swatch(10)) and c._sheet().encloses(c._guise(5)) and c._swatch(10).end.y < c._guise(0).position.y and c._back().position.y > c._plate().end.y + CustomiseUI.GLASS.y + 20, "fits %d x %d" % [px.x, px.y])
	c.size = c.get_viewport_rect().size

static func _locked(t: Node) -> void:
	var g: Game = t.g
	var c := g.customise
	var had := Feats.done.duplicate()
	Feats.done = {}
	Settings.hue = "electric_blue"
	Settings.guise = "dots"
	Settings.trail = "glow"
	t.check(g.profiles.colour_of(1) == Profiles.hue("white") and g.profiles.guise_of(1) == "" and g.profiles.trail_of(1) == "", "what is locked does not count, whatever the settings say")
	Settings.hue = "white"
	Settings.guise = ""
	Settings.trail = ""
	c.open()
	t.press(KEY_DOWN)
	t.press(KEY_RIGHT)
	await t.frames(2)
	t.check(c.look == 8 and Settings.hue == "white" and c._ink(Profiles.mine()) == Profiles.hue("electric_blue"), "a locked colour can be looked at, and not taken")
	t.press(KEY_DOWN)
	t.press(KEY_LEFT)
	await t.frames(2)
	t.check(c.look == 5 and Settings.guise == "", "nor can an effect")
	t.press(KEY_DOWN)
	t.press(KEY_RIGHT)
	await t.frames(2)
	t.check(c.look == 1 and Settings.trail == "" and c.glass.material.get_shader_parameter("effect") == 1, "nor can a trail, but you see what it would be")
	Feats.done = {"overstimulated": 1, "spyware": 1, "alone": 1}
	t.press(KEY_LEFT)
	t.press(KEY_RIGHT)
	t.press(KEY_UP)
	t.press(KEY_LEFT)
	t.press(KEY_UP)
	t.press(KEY_RIGHT)
	t.check(Settings.trail == "glow" and Settings.guise == "fade" and Settings.hue == "electric_blue" and g.profiles.colour_of(1) == Profiles.hue("electric_blue") and g.profiles.guise_of(1) == "fade" and g.profiles.trail_of(1) == "glow", "until the achievement opens them")
	t.press(KEY_ESCAPE)
	# On the map at the end
	g.start()
	await t.frames(2)
	for i in 30:
		g.record.step(1, g.player.global_position + Vector3(0, 0, -i), i)
	g.recap.prepare(g.record, false)
	t.check(g.recap.trail_mats.size() == 1 and g.recap.trail_mats[0].get_shader_parameter("effect") == 1, "the map draws the trail")
	var drawn := _route(g)
	Settings.trail = "fade"
	g.recap.prepare(g.record, false)
	t.check(drawn > 0 and _route(g) == 0 and g.recap.trail_mats.size() == 1, "one that fades takes the place of the route, which would stay")
	Settings.guise = ""
	Settings.trail = ""
	g.recap.prepare(g.record, false)
	t.check(g.recap.trail_mats.is_empty(), "and nothing at all for none")
	Settings.hue = "white"
	g.to_menu()
	Feats.done = had
	await t.frames(2)

## How many corners of the plain routes are in our colour.
static func _route(g: Game) -> int:
	for n in g.recap.scene.get_children():
		if n is MeshInstance3D and n.material_override == g.recap.line_mat:
			var ink := g.recap.colour(1)
			return Array(n.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]).filter(func(c: Color) -> bool: return absf(c.r - ink.r) + absf(c.g - ink.g) + absf(c.b - ink.b) < 0.02).size()
	return 0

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
	PadHelp.tap(t, JOY_BUTTON_DPAD_LEFT)
	t.check(Settings.hue == "cyan", "and then the colours")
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
	g.profiles._who[2] = Profiles.checked(["Mara", "pink", "dots", ""])
	g.profiles._who[3] = Profiles.checked(["Mara", "pink", "dots", ""])
	t.check(g.profiles.name_of(1) == "Me" and g.profiles.name_of(4) == "Player 4", "four in a run, one of them unnamed")
	g.ping_team()
	var marks := g.player.radar.contacts
	t.check(marks.filter(func(m: Dictionary) -> bool: return m.label == "Mara" and m.color == Profiles.hue("pink") and m.guise == "dots").size() == 2, "two may have the same name and colour")
	g._player_caught(2, g.players[2].global_position)
	t.check(g.message == "Mara  DOWN", "what the screen says: %s" % g.message)
	g._player_gone(3)
	t.check(g.message == "Mara  DISCONNECTED" and g.profiles.name_of(3) == "Mara" and g.profiles.number_of(3) == 3, "and who left is still known")
	for id: int in g.remains:
		g.remains[id].bagged = true
		t.check(g.remains[id].prompt().ends_with("TAKE REMAINS, Mara"), "whose remains: %s" % g.remains[id].prompt())
	g.player.radar.contacts.clear()
	g.ping_team()
	t.check(g.remains.is_empty() or marks != g.player.radar.contacts and g.player.radar.contacts.any(func(m: Dictionary) -> bool: return m.label == "Mara, remains" and m.color == Profiles.faded(Profiles.hue("pink")) and m.guise == "dots"), "the pinger has them in a faded colour")
	t.check(g.recap.colour(2) == Profiles.hue("pink") and g.recap.colour(RunLog.IT) == Recap.RED, "the map at the end uses them")
	var got := Recap.fitted("W".repeat(16), 98.0, 16)
	t.check(Style.wide_of(got[0], got[1]) <= 98.0 and got[1] >= 12, "the widest name is cut to fit: %s" % got[0])
	Settings.called = ""
