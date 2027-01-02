extends RefCounted
## Practice: every switch on and off, alone, by its key and by the page behind the pause
## menu; nothing at all in the other modes, and nothing left over afterwards.

const LAST := 9

static func run(t: Node) -> void:
	var had := [Settings.best, Feats.done, Feats.waiting]
	Settings.best = {}
	Feats.done = {}
	Feats.waiting = [] as Array[String]
	await _other_modes(t)
	await _each(t)
	await _caught(t)
	await _tools(t)
	await _markers(t)
	await _page(t)
	await _over(t)
	await _let_go(t)
	t.g.mode = Game.Mode.ESCAPE
	t.g.to_menu()
	Settings.best = had[0]
	Feats.done = had[1]
	Feats.waiting = had[2]

static func practice(t: Node) -> Game:
	if t.g == null:
		await t.fresh()
	t.g.mode = Game.Mode.PRACTICE
	await t.fresh()
	t.g.monster.set_physics_process(false)
	return t.g

static func _other_modes(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	for mode: int in [Game.Mode.ESCAPE, Game.Mode.CONTRACTED]:
		g.mode = mode
		g.launch({})
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		await t.frames(2)
		for k in Practice.KEYS + [Practice.FOLD]:
			t.press(k)
		await t.frames(2)
		t.check(g.practice.bits() == 0 and not g.practice.folded and not g.hud.practice.visible and not g.practice_page.visible, "no key does anything in mode %d" % mode)
		t.check(g.pause.items() == PauseUI.ITEMS, "nor is there a page for them")
		t.check(g.pause.items()[-1] == "LEAVE TO MENU" and not "QUIT GAME" in g.pause.items(), "and leaving for the menu is the last thing on it")
	g.mode = Game.Mode.PRACTICE # chosen in the menu, and then a lesson is opened
	for second: bool in [false, true]:
		g.start_tutorial(second)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		await t.frames(3)
		var was := g.practice.bits()
		for k in Practice.KEYS:
			t.press(k)
		t.check(g.practice.bits() == was and not g.practice.active() and g.fair, "nor in a tutorial")
	g.to_menu()
	for k in Practice.KEYS:
		t.press(k)
	t.check(g.practice.bits() == 0, "nor in the menu")

static func _each(t: Node) -> void:
	var g: Game = await practice(t)
	t.check(not g.fair and g.practice.bits() == 0 and g.hud.practice.visible, "practice begins with everything off, and does not count")
	var alone := true
	for i in LAST:
		t.press(Practice.KEYS[i])
		alone = alone and g.practice.bits() == 1 << i and g.practice.is_on(i)
		t.press(Practice.KEYS[i])
		alone = alone and g.practice.bits() == 0
	t.check(alone, "each key is a switch of its own, on and off")
	for k in Practice.KEYS:
		t.press(k)
	t.check(g.practice.bits() == Practice.ALL and g.sun.visible and g.god and g.unseen and g.bright, "all of them at once")
	t.press(Practice.FOLD)
	await t.frames(2)
	t.check(g.practice.folded and g.hud.practice.strip.size == PracticeHud.FOLDED and g.practice.bits() == Practice.ALL, "F10 folds the strip away, and no more")
	t.press(Practice.FOLD)
	await t.fresh()
	t.check(g.practice.bits() == 0 and not g.sun.visible and g.look_env.ambient_light_source == Environment.AMBIENT_SOURCE_DISABLED, "the next run begins with all of it off")
	t.press(KEY_F2)
	t.press(KEY_F3)
	g.to_menu()
	t.check(g.practice.bits() == 0 and not g.sun.visible and g.look_env.ambient_light_source == Environment.AMBIENT_SOURCE_DISABLED, "and so is the menu")
	g.mode = Game.Mode.ESCAPE
	await t.fresh()
	t.check(g.practice.bits() == 0 and g.fair, "an ordinary run after it counts again")

## Invincible, and not noticed.
static func _caught(t: Node) -> void:
	var g: Game = await practice(t)
	var m := g.monster
	var p := g.player
	p.set_physics_process(false)
	t.press(KEY_F1)
	m.set_physics_process(true)
	m.global_position = p.global_position + Vector3(0, 0, -2)
	m.state = Monster.S.CHASE
	m._told[p] = [9.0, 0.0]
	t.check(await t.until(func() -> bool: return g.kill_clock >= 0.0, 3.0), "caught with F1 on: the scene plays")
	t.press(KEY_F1) # too late to matter
	t.check(await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0) and p.alive and not p.busy and g.state == Game.State.PLAY, "and lets you go, even if it is switched off meanwhile")
	t.check(m.state != Monster.S.KILL and g.spared == 0 and g.facility.path_distance(m.global_position, p.global_position) >= Tuning.WAKE_DISTANCE, "the entity is well away, and has other things to do")
	# In its own chamber
	t.press(KEY_F1)
	p.global_position = g.facility.cell_pos(g.facility.lair)
	m.global_position = p.global_position + Vector3(0, 0, -1)
	m.state = Monster.S.KILL
	g.catch_player(p)
	await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0)
	t.check(g.facility.path_distance(m.global_position, p.global_position) >= Tuning.GRACE_DISTANCE, "not back home, if that is where you are")
	m.set_physics_process(false)
	g.drown_player(p)
	t.check(p.alive, "nobody drowns")
	t.press(KEY_F1)
	# Unnoticed
	p.global_position = g.facility.cell_pos(g.facility.exit_cell)
	t.press(KEY_F3)
	t.check(g.unnoticed(p) and not g.held(p) and m._quarry().is_empty(), "with F3 on it knows of nobody")
	m.woken = true
	m.scanned = 0.0
	m.state = Monster.S.WANDER
	m.global_position = p.global_position + Vector3(0, 0, -3)
	g.report_scan(p.global_position, 500)
	t.check(m.scanned == 0.0 and m.state == Monster.S.WANDER, "nor does it mind being scanned")
	t.press(KEY_F3)
	t.check(not g.unnoticed(p) and m._quarry() == [p], "off, and it does")

static func _tools(t: Node) -> void:
	var g: Game = await practice(t)
	var p := g.player
	p.lidar.charge = 0.2
	p.lidar.heat = 0.5
	p.radar.battery = 0.2
	p.flash_charge = 0.2
	p.ping_cool = 3.0
	await t.frames(3)
	t.check(p.lidar.charge < 0.25 and p.radar.battery < 0.25 and p.flash_charge < 0.25 and p.ping_cool > 2.0, "tools run down as ever")
	t.press(KEY_F6)
	p._ice[Player.Tool.LIDAR] = 1.0
	p._warm = -99.0
	Input.action_press("use_tool")
	await t.frames(120)
	Input.action_release("use_tool")
	await t.frames(3)
	t.check(p.lidar.charge > 0.99 and p.lidar.heat < 0.02 and p.radar.battery == 1.0 and p.flash_charge == 1.0 and p.ping_cool == 0.0, "F6: nothing is used up, and the lidar stays cool")
	t.check(p.frost(Player.Tool.LIDAR) > 0.9, "but ice is still ice")
	p._ice.clear()
	p.select(Player.Tool.PINGER)
	p.swap_left = 0.0
	Input.action_press("use_tool")
	await t.frames(3)
	t.check(p.ping_cool > 0.0, "holding the pinger down is one ping")
	Input.action_release("use_tool")
	await t.frames(2)
	t.check(p.ping_cool == 0.0, "and the next can follow at once")
	t.press(KEY_F6)
	p.select(Player.Tool.LIDAR)
	# Sprinting, up the long hall
	var far := [0.0, 0.0]
	for i in 2:
		if i == 1:
			t.press(KEY_F7)
		p.stamina = 1.0
		p.velocity = Vector3.ZERO
		p.global_position = g.facility.cell_pos(g.facility.exit_cell)
		p.rotation = Vector3.ZERO
		Input.action_press("forward")
		Input.action_press("sprint")
		await t.frames(50)
		far[i] = Vector2(p.velocity.x, p.velocity.z).length()
		t.check((p.stamina < 0.95) == (i == 0), "sprinting tires you" if i == 0 else "but not with F7")
		Input.action_release("forward")
		Input.action_release("sprint")
		await t.frames(20)
	t.check(absf(far[0] - Tuning.SPRINT_SPEED) < 0.1 and absf(far[1] - Tuning.SPRINT_SPEED * 2.0) < 0.2, "twice as fast (%.1f, %.1f m/s)" % far)
	t.press(KEY_F7)
	# Panels
	var f := g.facility
	await t.face(f.panels[0], f.cell_pos(f.cell_of(f.panels[0].global_position)))
	t.press(KEY_F9)
	t.press(KEY_E)
	t.check(f.panels[0].dead and not f.panels[0].smashed and g.panels_left == f.panels.size() - 1 and not g.hack.visible and not p.busy, "F9: E takes a panel down at once, hacked and not smashed")
	t.press(KEY_F9)
	await t.face(f.panels[1], f.cell_pos(f.cell_of(f.panels[1].global_position)))
	t.press(KEY_E)
	t.check(g.hack.visible and not f.panels[1].dead, "off again, and there is a lock to pick")
	t.press(KEY_ESCAPE)

static func _markers(t: Node) -> void:
	for lv: int in [Levels.EASY, Levels.COMPLEX]:
		if t.g:
			t.g.level = lv
		var g: Game = await practice(t)
		var h: PracticeHud = g.hud.practice
		var f := g.facility
		var of := func(word: String) -> int: return h.marks().filter(func(m: Dictionary) -> bool: return m.text == word).size()
		t.check(h.marks().is_empty(), "no markers to begin with")
		t.press(KEY_F4)
		g.monster.state = Monster.S.STALK
		t.check(h.marks().size() == 1 and h.marks()[0].under == "STALKING", "F4: one on the entity, with what it is doing")
		t.press(KEY_F4)
		t.press(KEY_F5)
		t.check(of.call("PANEL") == f.panels.size() and h.marks().size() == f.panels.size(), "F5: one on every panel")
		g._panel_down(0, false)
		t.check(of.call("PANEL") == f.panels.size() - 1, "that is still up")
		t.press(KEY_F5)
		t.press(KEY_F8)
		t.check(of.call("SECURITY") == g.rules.offices and of.call("LIDAR TEST") == f.rangings.size() and of.call("ACOUSTICS") == g.rules.tests and of.call("CLONING") == 1 and of.call("COOLANT") == 1 and of.call("CONTAINMENT") == 1
			and of.call("HATCH") == f.crawl.hatches.size() and of.call("BATTERY") == f.batteries.size() and of.call("AIRLOCK") == f.airlocks.size() and of.call("TRACKER") == 1 and of.call("EXIT") == 1, "F8: everything worth finding (%d)" % h.marks().size())
		t.press(KEY_F4)
		t.press(KEY_F5)
		# Never a heap, wherever you look
		var bad := 0
		var most := 0
		g.player.set_physics_process(false)
		for i in 40:
			g.player.global_position = f.cell_pos(f.cells[i * 37 % f.cells.size()])
			g.player.rotation.y = i * 0.9
			await t.frames(1)
			var laid := h.laid_out()
			var said := laid.filter(func(m: Dictionary) -> bool: return m.words != "")
			most = maxi(most, said.size())
			for a in said:
				for b in said:
					bad += 1 if a != b and a.rect.intersects(b.rect) else 0
				bad += 1 if a.rect.intersects(Rect2(h.strip.position, h.strip.size)) else 0
		t.check(bad == 0 and most > 1, "no two labels on top of each other, nor on the strip (%d at most)" % most)
		t.check(Monster.S.size() == PracticeHud.DOING.size(), "a word for everything it does")
	t.g.level = Levels.MEDIUM

## Without function keys: the arrows, the mouse, or a controller, which speaks arrows.
static func _page(t: Node) -> void:
	var g: Game = await practice(t)
	t.press(KEY_ESCAPE)
	await t.frames(2)
	t.check(g.paused and g.pause.visible and g.pause.items()[1] == "PRACTICE", "the pause menu has a page for it")
	t.press(KEY_DOWN)
	t.press(KEY_ENTER)
	await t.frames(2)
	var page := g.practice_page
	t.check(page.visible and not g.pause.visible, "Enter opens it")
	var ok := true
	for i in LAST:
		t.press(KEY_ENTER)
		ok = ok and g.practice.bits() == 1 << i
		t.press(KEY_LEFT)
		ok = ok and g.practice.bits() == 0
		t.press(KEY_DOWN)
	t.check(ok, "every switch is there, for Enter and the arrows")
	t.press(KEY_ENTER)
	t.check(g.practice.folded, "the strip folds from there too")
	t.press(KEY_ENTER)
	t.press(KEY_F4)
	t.check(g.practice.entity and page.active(), "the keys go on working")
	var was := MenuRows.pointer
	MenuRows.pointer = page._row(6).get_center()
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	page._unhandled_input(e)
	t.check(g.practice.sprint and page.choice == 6, "a click does it")
	MenuRows.pointer = was
	t.press(KEY_ESCAPE)
	await t.frames(2)
	t.check(g.paused and g.pause.visible and not page.visible, "Esc goes back to the pause menu")
	t.press(KEY_ESCAPE)
	t.check(not g.paused and g.practice.entity and g.practice.sprint, "and then to the run, with the switches as they were")

## Out of the door with everything on.
static func _over(t: Node) -> void:
	var g: Game = await practice(t)
	t.press(KEY_F3)
	t.press(KEY_F9)
	g.run_time = 5.0
	g._player_out.rpc()
	await t.frames(3)
	t.check(g.state == Game.State.WON and Settings.best.is_empty() and not g.new_best and Feats.done.is_empty(), "no best time and no achievement for getting out")
	t.press(KEY_F4)
	t.check(not g.practice.entity, "and the keys rest once it is over")

## The alarm goes off while it has you.
static func _let_go(t: Node) -> void:
	var g: Game = await practice(t)
	t.press(KEY_F1)
	g.player.set_physics_process(false)
	g.monster.set_physics_process(true)
	g.monster.global_position = g.player.global_position + Vector3(0, 0, -1)
	g.monster.state = Monster.S.KILL
	g.monster.timer = Tuning.KILL_TIME
	g.catch_player(g.player)
	await t.frames(10)
	for p in g.facility.panels:
		g._panel_down(p.index, false)
	g.end_hush()
	t.check(g.escaping and g.monster.stun_next, "the alarm starts while it has you")
	t.check(await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0) and g.monster.state == Monster.S.STUN and not g.monster.stun_next and g.player.alive, "it lets you go, and is stunned as it should be")
	t.check(await t.until(func() -> bool: return g.monster.state == Monster.S.HAVOC or g.monster.state == Monster.S.FRENZY, 9.0), "and then it runs wild like any other time")
