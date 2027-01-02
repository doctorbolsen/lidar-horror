extends RefCounted
## Playing with a controller: the menus, a run, a panel, the office board, typing a code,
## the words on the screen, and giving the buttons other jobs.

static func say(_t: Node, e: InputEvent) -> void:
	e.device = 0
	Input.parse_input_event(e)
	Input.flush_buffered_events()

static func button(t: Node, b: JoyButton, down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.button_index = b
	e.pressed = down
	say(t, e)

static func tap(t: Node, b: JoyButton) -> void:
	button(t, b, true)
	button(t, b, false)

static func push(t: Node, axis: JoyAxis, v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.axis = axis
	e.axis_value = v
	say(t, e)

static func run(t: Node) -> void:
	var g := Game.new()
	t.g = g
	g.skip_intro = true
	t.add_child(g)
	await t.frames(2)
	await _menus(t)
	await _run(t)
	await _trouble(t)
	await _panels(t)
	await _board(t)
	await _code(t)
	_buttons(t)
	Settings.pads = {}
	Settings.stick = 1.0
	Settings.save()
	t.press(KEY_F5)
	t.check(not Pad.active and not Pad.crouched, "a key press hands back to the keyboard")

static func _menus(t: Node) -> void:
	var g: Game = t.g
	t.check(not Pad.active and Settings.key("interact") == "E" and Pad.says("[Enter] select") == "[Enter] select", "without a controller nothing changes")
	tap(t, JOY_BUTTON_DPAD_DOWN)
	t.check(Pad.active and g.title.choice == 1, "the D-pad moves through the title")
	push(t, JOY_AXIS_LEFT_Y, 0.9)
	t.check(g.title.choice == 2, "so does the stick, once for each push")
	push(t, JOY_AXIS_LEFT_Y, 0.95)
	t.check(g.title.choice == 2, "and not for every hair it moves")
	await t.frames(50)
	t.check(g.title.choice != 2, "held, it goes on by itself")
	push(t, JOY_AXIS_LEFT_Y, 0.0)
	var at: int = g.title.choice
	await t.frames(50)
	t.check(g.title.choice == at, "until you let go")
	g.title.choice = Title.ITEMS.find("OPTIONS")
	tap(t, JOY_BUTTON_A)
	t.check(g.options.page == OptionsUI.Page.OPTIONS, "A chooses")
	for i in 3:
		tap(t, JOY_BUTTON_DPAD_DOWN)
	tap(t, JOY_BUTTON_DPAD_RIGHT)
	t.check(is_equal_approx(Settings.stick, 1.1) and Settings.mouse == 1.0, "the slider is for the stick now")
	tap(t, JOY_BUTTON_B)
	t.check(g.options.page == OptionsUI.Page.NONE and g.state == Game.State.MENU, "B goes back")
	t.check(Settings.key("interact") == "A" and Settings.key("use_tool") == "RT" and Pad.says("[Enter] select     [Esc] back") == "[A] select     [B] back", "the words speak of its buttons")
	t.check(Tutorial.words("Walk with {forward} {left} {back} {right}.") == "Walk with the left stick." and Tutorial.words("Hold {use_tool} to scan.") == "Hold [RT] to scan.", "also in the tutorial")
	var clean := true
	for step: Array in Tutorial.STEPS + AdvancedTutorial.MORE:
		for i: int in [1, 2]:
			var said := Tutorial.words(step[i])
			for bad: String in ["{", "mouse", "[Enter]", "[Esc]", "[1]", "[2]", "Hold [B]", "Hold [L3]", "L stick] ["]:
				if bad in said:
					clean = false
					print("  ", said)
	t.check(clean, "and nothing is left in it that only a keyboard has")
	Pad.make = 1
	t.check(Settings.key("interact") == "Cross" and Settings.key("crank") == "L2", "a PlayStation's buttons have their own names")
	Pad.make = 0

static func _run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var p := g.player
	g.tips.close()
	g.monster.set_physics_process(false)
	t.check(Pad.active and not Pad.crouched, "in a run")
	var spin := p.rotation.y
	push(t, JOY_AXIS_RIGHT_X, 1.0)
	await t.frames(20)
	push(t, JOY_AXIS_RIGHT_X, 0.0)
	var turned := absf(wrapf(p.rotation.y - spin, -PI, PI))
	t.check(turned > 0.5 and p.rotation.y != spin, "the right stick looks about (%.2f)" % turned)
	spin = p.rotation.y
	push(t, JOY_AXIS_RIGHT_X, 0.1)
	await t.frames(20)
	push(t, JOY_AXIS_RIGHT_X, 0.0)
	t.check(p.rotation.y == spin, "a worn stick does not drift")
	p.global_position = g.facility.cell_pos(g.facility.exit_cell)
	p.rotation.y = 0.0
	push(t, JOY_AXIS_LEFT_Y, -0.55)
	await t.frames(30)
	var slow := p.velocity.length()
	push(t, JOY_AXIS_LEFT_Y, -1.0)
	await t.frames(30)
	var full := p.velocity.length()
	t.check(slow > 0.5 and slow < full * 0.8 and is_equal_approx(full, Tuning.WALK_SPEED), "the left stick walks, and slowly if you like (%.1f, %.1f)" % [slow, full])
	p.global_position = g.facility.cell_pos(g.facility.exit_cell)
	tap(t, JOY_BUTTON_LEFT_STICK)
	await t.frames(20)
	t.check(p.velocity.length() > Tuning.WALK_SPEED + 0.5, "a click on it runs")
	push(t, JOY_AXIS_LEFT_Y, 0.0)
	await t.frames(10)
	t.check(not Pad.sprinting, "until you stop")
	tap(t, JOY_BUTTON_B)
	await t.frames(5)
	t.check(p.crouching, "B crouches")
	await t.frames(20)
	t.check(p.crouching, "and stays down")
	tap(t, JOY_BUTTON_B)
	await t.frames(5)
	t.check(not p.crouching, "until the next one")
	var had := p.lidar.count
	push(t, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await t.frames(40)
	push(t, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await t.frames(2)
	t.check(p.lidar.count > had + 20 and not p.firing, "the right trigger scans, and stops (%d)" % (p.lidar.count - had))
	tap(t, JOY_BUTTON_DPAD_RIGHT)
	t.check(p.tool == Player.Tool.RADAR, "the D-pad takes out the radar")
	tap(t, JOY_BUTTON_RIGHT_SHOULDER)
	t.check(p.tool == Player.Tool.FLASH, "RB the next tool")
	tap(t, JOY_BUTTON_START)
	t.check(g.paused and not p.busy, "the menu button pauses")
	tap(t, JOY_BUTTON_DPAD_RIGHT)
	t.check(p.tool == Player.Tool.FLASH, "where its buttons do nothing to the run")
	tap(t, JOY_BUTTON_B)
	await t.frames(3)
	t.check(not g.paused and not Pad.crouched and not p.crouching, "B goes on, and does not crouch as well")

static func _trouble(t: Node) -> void:
	var g: Game = t.g
	tap(t, JOY_BUTTON_B)
	Input.joy_connection_changed.emit(0, false)
	t.check(g.paused and not Pad.active and not Pad.crouched, "unplugged, or flat: the game waits")
	tap(t, JOY_BUTTON_A)
	t.check(not g.paused and Pad.active, "and goes on with it")
	g.tips.at = 0
	g.tips.age = 1.0
	g.tips.visible = true
	tap(t, JOY_BUTTON_A)
	t.check(g.tips.at == 1, "A turns the cards")
	g.tips.age = 1.0
	tap(t, JOY_BUTTON_X)
	t.check(g.tips.at == -1, "X puts them away")

static func _panels(t: Node) -> void:
	var g: Game = t.g
	var f := g.facility
	await t.face(f.panels[0], f.cell_pos(f.cell_of(f.panels[0].global_position)))
	button(t, JOY_BUTTON_A, true)
	t.check(g.hack.visible, "A starts on a panel")
	await t.frames(3)
	button(t, JOY_BUTTON_A, false)
	t.check(g.hack.visible, "and letting go of it does nothing")
	var h := g.hack
	h.kind = HackUI.Kind.MEMORY
	h.sequence = [0, 1, 2, 3, 0, 1, 2, 3]
	h.entered = 0
	h.showing = -1.0
	h.left = 99.0
	tap(t, JOY_BUTTON_DPAD_UP)
	push(t, JOY_AXIS_LEFT_X, 1.0)
	push(t, JOY_AXIS_LEFT_X, 0.0)
	t.check(h.entered == 2, "a sequence goes in by D-pad or stick")
	h.kind = HackUI.Kind.CIRCUIT
	h.at = Vector2i.ZERO
	tap(t, JOY_BUTTON_DPAD_RIGHT)
	t.check(h.at == Vector2i(1, 0) and g.player.tool == Player.Tool.FLASH, "the D-pad picks a tile, and not a tool")
	h.kind = HackUI.Kind.TUMBLER
	h.pull = 0.0
	h.trace.resize(HackUI.TRACE) # as opening such a panel does
	tap(t, JOY_BUTTON_DPAD_RIGHT)
	t.check(h.pull > 0.0, "and nudges a dial")
	var far: Array[float] = []
	for fast: bool in [false, true]:
		button(t, JOY_BUTTON_LEFT_SHOULDER, fast)
		push(t, JOY_AXIS_LEFT_X, 1.0)
		var from := h.dial
		await t.frames(10)
		far.append(absf(wrapf(h.dial - from, -50.0, 50.0)))
		push(t, JOY_AXIS_LEFT_X, 0.0)
		await t.frames(20)
	button(t, JOY_BUTTON_LEFT_SHOULDER, false)
	t.check(far[0] > 0.1 and far[1] > far[0] * 1.5, "the stick turns it, and LB spins it (%.1f, %.1f)" % far)
	h.kind = HackUI.Kind.PRESSURE
	h.rise = 0.0
	button(t, JOY_BUTTON_A, true)
	await t.frames(10)
	t.check(h.rise > 0.0, "A pumps")
	button(t, JOY_BUTTON_A, false)
	# A trigger sends news for every hair it moves. One pull is one try.
	h.kind = HackUI.Kind.TUMBLER
	h.slip = 0.0
	h.gate = fposmod(h.dial + 50.0, 100.0)
	var left := h.left
	for v: float in [0.5, 0.6, 0.8, 1.0]:
		push(t, JOY_AXIS_TRIGGER_RIGHT, v)
	push(t, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	t.check(is_equal_approx(left - h.left, Tuning.HACK_SLIP), "one pull of the trigger is one try (%.1f s lost)" % (left - h.left))
	tap(t, JOY_BUTTON_B)
	await t.frames(3)
	t.check(not h.visible and not g.player.busy and not g.player.crouching, "B steps away")

static func _board(t: Node) -> void:
	var g: Game = t.g
	var f := g.facility
	var b: SecurityBoard = f.boards[0]
	await t.face(b, f.cell_pos(f.cell_of(b.global_position)))
	tap(t, JOY_BUTTON_A)
	t.check(g.board.visible and not b.speakers[0].on, "A opens the office board, and switches nothing yet")
	tap(t, JOY_BUTTON_DPAD_DOWN)
	tap(t, JOY_BUTTON_A)
	t.check(b.speakers[1].on, "the D-pad picks a switch and A throws it")
	tap(t, JOY_BUTTON_A)
	for i in b.speakers.size() - 1:
		tap(t, JOY_BUTTON_DPAD_DOWN)
	g.board.note = ""
	var was := b.doors[0].closed
	tap(t, JOY_BUTTON_A)
	t.check(b.doors[0].closed != was or g.board.note != "", "the doors come after the speakers")
	tap(t, JOY_BUTTON_B)
	t.check(not g.board.visible and not g.paused, "B steps away from it")
	g.to_menu()
	await t.frames(2)

static func _code(t: Node) -> void:
	var g: Game = t.g
	g.title.sheet = Title.Sheet.CO_OP
	g.title.choice = 1
	tap(t, JOY_BUTTON_A)
	await t.frames(2)
	t.check(g.address.visible and g.address.text == "", "JOIN asks for a code")
	var code := Reach.encode("84.20.3.7", 24565, Reach.Kind.HOST)
	var first := true
	for l in code.replace("-", ""):
		if not first:
			tap(t, JOY_BUTTON_DPAD_RIGHT)
		else:
			tap(t, JOY_BUTTON_DPAD_DOWN)
		first = false
		for i in Reach.LETTERS.find(l):
			tap(t, JOY_BUTTON_DPAD_DOWN)
	t.check(g.address.text == code and Reach.decode(g.address.text).port == 24565, "which the D-pad can spell: %s" % g.address.text)
	tap(t, JOY_BUTTON_DPAD_LEFT)
	t.check(g.address.text == code.left(-1), "and rub out")
	tap(t, JOY_BUTTON_B)
	t.check(not g.address.visible, "B gives up on it")
	g.title.sheet = Title.Sheet.MAIN

static func _buttons(t: Node) -> void:
	var o: OptionsUI = t.g.options
	var all := {}
	for a: String in Settings.DEFAULTS:
		if not Settings.WALK.has(a):
			all[Settings.pad_code(a)] = a
	t.check(all.size() == Settings.DEFAULTS.size() - 4, "every tool and move has a button of its own")
	o.open(OptionsUI.Page.CONTROLS)
	var pick := func(a: String) -> void: o.choice = range(OptionsUI.ACTIONS.size()).filter(func(i: int) -> bool: return OptionsUI.ACTIONS[i][0] == a)[0]
	pick.call("crank")
	tap(t, JOY_BUTTON_A)
	t.check(o.taking == "crank", "A waits for another button")
	tap(t, JOY_BUTTON_X)
	t.check(o.taking == "" and Settings.key("crank") == "X" and Settings.key("smack") == "LT", "the two swap")
	t.check(Settings.main_code("crank") == KEY_R, "and the keyboard keeps its own")
	var x := InputEventJoypadButton.new()
	x.button_index = JOY_BUTTON_X
	x.pressed = true
	t.check(InputMap.event_is_action(x, "crank") and not InputMap.event_is_action(x, "smack"), "and it works")
	pick.call("interact")
	tap(t, JOY_BUTTON_A)
	push(t, JOY_AXIS_TRIGGER_RIGHT, 1.0)
	push(t, JOY_AXIS_TRIGGER_RIGHT, 0.0)
	t.check(Settings.key("interact") == "RT" and Settings.key("use_tool") == "A", "a trigger will do as well")
	pick.call("breath")
	tap(t, JOY_BUTTON_A)
	tap(t, JOY_BUTTON_START)
	t.check(o.taking == "" and Settings.key("breath") == "LB", "the menu button gives up")
	pick.call("forward")
	tap(t, JOY_BUTTON_A)
	t.check(o.taking == "" and o.note != "", "the sticks stay as they are")
	var file := OS.get_temp_dir().path_join("detection-pad-%d.cfg" % OS.get_process_id())
	Settings.save(file)
	var kept := Settings.pads.duplicate()
	Settings.pads = {}
	Settings.load_file(file)
	t.check(Settings.pads == kept and kept.size() == 4, "saved and loaded again")
	var bad := ConfigFile.new()
	bad.set_value("settings", "pads", {"crank": "what", "nonsense": -100, "breath": Settings.button(JOY_BUTTON_START), "smack": -999, "tool_radar": KEY_A})
	bad.set_value("settings", "stick", 90.0)
	bad.save(file)
	Settings.load_file(file)
	t.check(Settings.pads.is_empty() and Settings.stick == Settings.MOUSE_RANGE.y, "nonsense in the file is ignored")
	DirAccess.remove_absolute(file)
	Settings.pads = kept
	o.choice = OptionsUI.ACTIONS.size()
	tap(t, JOY_BUTTON_A)
	t.check(Settings.pads.is_empty() and Settings.key("crank") == "LT", "back to the defaults")
	o.close()
