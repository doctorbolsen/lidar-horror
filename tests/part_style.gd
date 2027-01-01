## The menus by mouse: what is drawn is what can be clicked, and faders can be dragged.
static func run(t: Node) -> void:
	var g := Game.new()
	t.g = g
	g.skip_intro = true
	t.add_child(g)
	await t.frames(3)
	var o := g.options
	for px: Vector2 in [Vector2(1280, 720), Vector2(1706, 720), Vector2(1280, 1600)]:
		_fits(t, g, px)
	# The title
	await point(t, g.title._row(5).get_center())
	t.check(g.title.choice == 5, "pointing at a plate chooses it")
	await point(t, g.title._row(5).end + Vector2(30, 0))
	click(t)
	t.check(o.page == OptionsUI.Page.NONE, "a click beside the plates does nothing")
	await point(t, g.title._row(Title.ITEMS.find("OPTIONS")).position + Vector2(2, 2))
	click(t)
	t.check(o.page == OptionsUI.Page.OPTIONS, "a click on the very corner of OPTIONS opens them")
	o.close()
	# Its sheets
	for way: Array in [["PLAY", Title.Sheet.LEVEL], ["TUTORIAL", Title.Sheet.TUTORIAL], ["CO-OP", Title.Sheet.CO_OP]]:
		await plate(t, way[0])
		t.check(g.title.sheet == way[1] and g.state == Game.State.MENU, "a click on %s opens its sheet" % way[0])
		if way[1] == Title.Sheet.CO_OP:
			await plate(t, "JOIN")
			t.check(g.address.visible, "a click on JOIN asks for the code")
			await point(t, g.title._row(0).get_center())
			t.check(g.title.items()[g.title.choice] == "JOIN", "and the plates wait while it is typed")
			g.close_address()
			await plate(t, "HOST")
			t.check(g.state == Game.State.LOBBY, "a click on HOST opens the lobby")
			g.to_menu()
		await plate(t, "BACK")
		t.check(g.title.sheet == Title.Sheet.MAIN and g.state == Game.State.MENU, "and one on BACK leaves it again")
	await plate(t, "OPTIONS")
	# Faders
	for i in o.rows():
		var id := o._line(i)
		if not OptionsUI.slides(id):
			continue
		var track := o._track(i)
		await point(t, track.position + Vector2(track.size.x * 0.75, 3))
		button(t, true)
		t.check(absf(o.level(id) - 0.75) < 0.02, "%s: pressing at three quarters sets it there" % id)
		await point(t, track.position + Vector2(track.size.x * 0.25, 30))
		t.check(absf(o.level(id) - 0.25) < 0.02 and o.dragging, "dragged down to one quarter, even off the line")
		await point(t, track.position + Vector2(-400, 3))
		t.check(absf(o.level(id)) < 0.001, "and no further than the end")
		button(t, false)
		await point(t, track.end)
		t.check(absf(o.level(id)) < 0.001 and not o.dragging, "let go, it stays")
	Settings.mouse = 1.0
	if Settings.get("volumes") is Dictionary:
		o.set_level("volume:master", 1.0)
	else:
		Settings.set("volume", 1.0)
	Settings.apply()
	# Breakers
	for i in o.rows():
		if o._line(i) == "tips":
			await point(t, o._row(i).position + Vector2(360, 20))
	var was: bool = Settings.tips
	click(t)
	t.check(Settings.tips != was, "a click throws the breaker")
	Settings.tips = was
	# The quality has three plates to press
	o._go(OptionsUI.Page.GRAPHICS)
	_fits(t, g, o.size)
	await point(t, o._preset(0, 0).get_center())
	click(t)
	t.check(Graphics.preset(Settings.gfx) == 0, "a click on LOW")
	await point(t, o._preset(0, 2).get_center())
	click(t)
	t.check(Graphics.preset(Settings.gfx) == 2, "and on HIGH")
	o._go(OptionsUI.Page.OPTIONS)
	# More channels go on a page of their own
	var had := o.channels
	o.channels = [["master", "Master"], ["a", "A"], ["b", "B"], ["c", "C"], ["d", "D"], ["e", "E"], ["f", "F"]]
	_fits(t, g, o.size)
	await point(t, o._row(2).get_center())
	click(t)
	t.check(o.page == OptionsUI.Page.SOUND and o.rows() == 8, "several channels get a page")
	_fits(t, g, o.size)
	t.press(KEY_ESCAPE)
	t.check(o.page == OptionsUI.Page.OPTIONS and o.choice == 2, "and Esc comes back from it")
	o.channels = had
	for i in o.rows():
		if o._line(i) == "controls":
			await point(t, o._row(i).get_center())
	click(t)
	t.check(o.page == OptionsUI.Page.CONTROLS, "on to the keys")
	await point(t, o._row(OptionsUI.ACTIONS.size() + 1).get_center())
	click(t)
	await point(t, o._row(o.rows() - 1).get_center())
	click(t)
	t.check(o.page == OptionsUI.Page.NONE, "and out again, all by mouse")
	# Paused
	await t.fresh()
	g.set_paused(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await wait(t)
	await point(t, g.pause._row(1).get_center())
	click(t)
	await wait(t)
	t.check(o.page == OptionsUI.Page.OPTIONS, "OPTIONS from the pause menu")
	o.close()
	await wait(t)
	await point(t, g.pause._row(0).get_center())
	click(t)
	t.check(not g.paused, "RESUME")

## No two plates of a menu overlap, and none hangs over the edge.
static func _fits(t: Node, g: Game, px: Vector2) -> void:
	var o := g.options
	var kept := o.size
	var page := o.page
	var ok := true
	for ui: Control in [g.title, g.pause, o]:
		ui.size = px
	var most := 0 # the title has several sheets, one in the place of the other
	var was := g.title.sheet
	for s: Title.Sheet in Title.Sheet.values():
		g.title.sheet = s
		most = maxi(most, g.title.items().size())
	g.title.sheet = was
	var sets: Array = [range(most).map(g.title._row), range(PauseUI.ITEMS.size()).map(g.pause._row)]
	var sheets: Array = [[g.pause._sheet(), sets[1]]]
	for p: OptionsUI.Page in [OptionsUI.Page.OPTIONS, OptionsUI.Page.SOUND, OptionsUI.Page.CONTROLS]:
		o.page = p
		sheets.append([o._sheet(), range(o.rows()).map(o._row)])
		sets.append(range(o.rows()).map(o._row))
	for all: Array in sets:
		for i in all.size():
			if not Rect2(Vector2.ZERO, px - Vector2(0, 40)).encloses(all[i]):
				ok = false
				print("  over the edge: ", all[i], " of ", px)
			for j in i:
				if all[i].intersects(all[j]):
					ok = false
					print("  overlap: ", all[i], all[j])
	for pair: Array in sheets: # and what is on a sheet keeps clear of its edge
		var inside: Rect2 = pair[0].grow(-Style.PAD + 0.5)
		if not Rect2(Vector2.ZERO, px).encloses(pair[0]) or not pair[1].all(func(r: Rect2) -> bool: return inside.encloses(r)):
			ok = false
			print("  off its sheet: ", pair[0], " of ", px)
	o.page = page
	for ui: Control in [g.title, g.pause, o]:
		ui.size = kept
	t.check(ok, "every plate fits at %d x %d" % [px.x, px.y])

## Click on this plate of the title.
static func plate(t: Node, named: String) -> void:
	await point(t, t.g.title._row(t.g.title.items().find(named)).get_center())
	click(t)
	await wait(t)

static func point(t: Node, p: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	t.get_viewport().push_input(e, true)
	await wait(t)

static func wait(t: Node) -> void:
	for i in 3:
		await t.get_tree().process_frame

static func button(t: Node, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = MenuRows.pointer
	e.global_position = e.position
	e.pressed = down
	t.get_viewport().push_input(e, true)

static func click(t: Node) -> void:
	button(t, true)
	button(t, false)
