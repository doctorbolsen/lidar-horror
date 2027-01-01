extends RefCounted
## Plays the whole tutorial with key presses and mouse movement, getting caught
## twice on the way.

static func turn(t: Node, yaw: float) -> void:
	var p: Player = t.g.player
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(-angle_difference(p.rotation.y, yaw) / Tuning.MOUSE_SENS, 0)
	t.get_viewport().push_input(e, true) # not scaled to the window

## Walk there through the building, turning with the mouse.
static func walk(t: Node, to: Vector3, stop := 0.4, secs := 40.0, quit := Callable()) -> bool:
	var p: Player = t.g.player
	var f: Facility = t.g.facility
	Input.action_press("forward")
	var there := false
	for i in int(secs * 60):
		if t.g.kill_clock >= 0.0 or t.g.state != Game.State.PLAY or (quit.is_valid() and quit.call()):
			break
		var path := f.route(p.global_position, to)
		var goal := to
		if path.size() > 1:
			var a := f.cell_pos(Vector2i(path[0]))
			goal = f.cell_pos(Vector2i(path[1]))
			var way := (goal - a).normalized()
			var off := p.global_position - a
			if (off - way * off.dot(way)).slide(Vector3.UP).length() > 0.4: # line up with the doorway first
				goal = a + way * minf(off.dot(way), 1.0)
		var d := goal - p.global_position
		if path.size() < 2 and Vector2(d.x, d.z).length() < stop:
			there = true
			break
		turn(t, atan2(-d.x, -d.z))
		await t.get_tree().physics_frame
	Input.action_release("forward")
	return there

static func at(t: Node, id: String, secs := 1.0) -> bool:
	var ok: bool = await t.until(func() -> bool: return t.g.lesson and t.g.lesson.now() == id, secs)
	if not ok:
		print("  wanted '%s', at '%s'" % [id, t.g.lesson.now() if t.g.lesson else "nothing"])
	return ok

static func hold(t: Node, action: String, id: String, secs: float) -> bool:
	Input.action_press(action)
	var ok := await at(t, id, secs)
	Input.action_release(action)
	return ok

## Up to a thing on a wall, facing it, and press the interact key.
static func use(t: Node, thing: Node3D) -> void:
	var p: Player = t.g.player
	await walk(t, thing.global_position + thing.global_basis.z * 0.9)
	p.velocity = Vector3.ZERO
	var d := thing.global_position - p.global_position
	turn(t, atan2(-d.x, -d.z))
	await t.frames(2)
	t.press(KEY_E)

static func click() -> void:
	Input.action_press("use_tool")

static func run(t: Node) -> void:
	var g := Game.new()
	t.g = g
	g.skip_intro = true
	t.add_child(g)
	g.start_tutorial()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await t.frames(2)
	var f := g.facility
	var p := g.player
	var m := g.monster
	var began := g.run_time
	t.check(g.tutorial and g.state == Game.State.PLAY and f.panels.size() == 2 and f._reach(f.exit_cell, func(_c: Vector2i) -> bool: return true).size() == f.cells.size(), "the tutorial map is built, and all of it joins up")
	t.check(g.lesson.now() == "look" and g.lesson.words("{crouch} {use_tool}").count("[") == 2, "the first step is up, naming the keys")
	Input.action_press("forward")
	await t.frames(20)
	Input.action_release("forward")
	t.check(g.lesson.now() == "look", "nothing moves on until you do what it says")
	for i in 4:
		turn(t, p.rotation.y + 0.5)
		await t.frames(2)
	t.check(await at(t, "move"), "looking round")
	await walk(t, f.cell_pos(TutorialMap.O + Vector2i(4, 11)))
	await walk(t, f.cell_pos(TutorialMap.O + Vector2i(5, 11)))
	t.check(await at(t, "scan"), "walking")
	t.check(f.blast_doors.slice(0, 4).all(func(d: BlastDoor) -> bool: return d.closed and not d.is_in_group("interactable")), "the way on is shut, and cannot be lifted")
	t.check(await hold(t, "use_tool", "crank", 6.0), "scanning")
	await t.frames(2)
	t.check(p.lidar.charge < 0.25, "the lidar has run down")
	t.check(await hold(t, "crank", "leave", 8.0), "winding it up")
	await t.frames(100)
	await walk(t, f.cell_pos(TutorialMap.O + Vector2i(6, 11)))
	t.check(await at(t, "crouch"), "out into the hallway")
	Input.action_press("crouch")
	await walk(t, f.cell_pos(TutorialMap.O + Vector2i(7, 11)) + Vector3(0.5, 0, 0))
	await walk(t, f.cell_pos(TutorialMap.O + Vector2i(6, 11)))
	Input.action_release("crouch")
	t.check(await at(t, "breath"), "crouching")
	Input.action_release("forward")
	Input.action_press("breath")
	t.check(await at(t, "wall", 5.0), "holding their breath")
	Input.action_release("breath")
	turn(t, 0.0)
	await hold(t, "forward", "sprint", 3.0)
	t.check(await at(t, "sprint"), "touching a wall")
	Input.action_press("sprint")
	await walk(t, f.cell_pos(TutorialMap.O + Vector2i(10, 11)))
	Input.action_release("sprint")
	t.check(await at(t, "puddle"), "running")
	await walk(t, f.cell_pos(TutorialMap.PUDDLE))
	await t.frames(100)
	t.check(await at(t, "battery"), "water")
	await t.frames(100)
	await use(t, f.batteries[0])
	t.check(await at(t, "radar") and p.radar.battery > 0.3, "the battery")
	var seen := p.global_position.distance_to(m.global_position)
	t.press(KEY_2 if InputMap.action_get_events("tool_radar")[0].physical_keycode == KEY_2 else InputMap.action_get_events("tool_radar")[0].physical_keycode)
	p.look_at(p.global_position * 2.0 - Vector3(m.global_position.x, 0, m.global_position.z)) # the wrong way
	t.check(not await hold(t, "use_tool", "office", 3.0), "nothing, with your back to it")
	p.look_at(Vector3(m.global_position.x, 0, m.global_position.z))
	t.check(await hold(t, "use_tool", "office", 12.0), "the radar finds the entity, %d m away" % seen)
	t.check(m.global_position.distance_to(f.cell_pos(TutorialMap.LURK)) < 1.0 and g.unseen, "which stands where it was told to, harmless")
	await walk(t, f.cell_pos(TutorialMap.O + Vector2i(12, 13)))
	t.check(await at(t, "board"), "the office")
	await use(t, f.boards[0])
	t.check(await at(t, "speaker"), "the board")
	t.press(KEY_1)
	t.check(await at(t, "wait") and f.speakers[0].on, "the speaker")
	t.check(await t.until(func() -> bool: return not g.board.reports().is_empty(), 15.0) and g.lesson.now() == "wait", "the plan shows where it moves")
	t.check(await at(t, "pen", 25.0), "the entity goes to it")
	t.press(KEY_2)
	t.check(await at(t, "panel") and f.blast_doors[TutorialMap.Door.PEN].closed, "and is shut in")
	t.press(KEY_E)
	await t.frames(100)
	t.check(not g.board.visible, "the board closes")
	await use(t, f.panels[0])
	t.check(await at(t, "hack", 3.0), "the first panel")
	# Run out of time once
	g.hack.left = 0.05
	await t.frames(10)
	t.check(g.lesson.hint != "" and f.panels[0].cooldown <= 4.0, "failing costs a few seconds, and says so")
	await t.until(func() -> bool: return f.panels[0].cooldown <= 0.0, 5.0)
	await use(t, f.panels[0])
	for i in 60 * 25:
		if f.panels[0].dead:
			break
		if g.hack.visible and g.hack.showing < 0.0 and i % 8 == 0:
			t.press([KEY_W, KEY_D, KEY_S, KEY_A][g.hack.sequence[g.hack.entered]])
		await t.frames(1)
	t.check(await at(t, "bypass") and g.panels_left == 1 and not g.escaping, "is broken")
	t.check(m.global_position.x < f.cell_pos(TutorialMap.O + Vector2i(10, 17)).x, "the entity is still shut away")
	await t.frames(60 * 5)
	t.check(g.lesson.now() == "bypass" and p.alive, "and waits as long as you like")
	t.press(InputMap.action_get_events("tool_flash")[0].physical_keycode)
	t.check(await at(t, "stun", 3.0), "the bypass board")
	# Stand there and be caught
	t.check(await t.until(func() -> bool: return g.kill_clock >= 0.0, 60.0), "wait too long and it comes for you")
	t.check(await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0) and g.state == Game.State.PLAY and p.alive and g.lesson.now() == "stun" and g.lesson.hint != "", "but in here you only go back a little")
	await t.frames(30)
	t.check(m.global_position.distance_to(p.global_position) > 15.0 and p.cam.position.y > 1.5, "with the entity far off again")
	await t.frames(60 * 3)
	click()
	t.check(await at(t, "clear") and m.state == Monster.S.STUN, "the overload stuns it")
	Input.action_release("use_tool")
	await t.frames(100)
	await walk(t, f.cell_pos(TutorialMap.O + Vector2i(13, 20)) + Vector3(0, 0, 0.5))
	t.check(await at(t, "last", 3.0) and f.blast_doors[TutorialMap.Door.STORES].closed, "on, and the gate shuts behind you")
	await use(t, f.panels[1])
	for i in 60 * 14:
		if f.panels[1].dead:
			break
		if g.hack.level + g.hack.rise * 0.35 < g.hack.band():
			Input.action_press("use_tool")
		else:
			Input.action_release("use_tool")
		await t.frames(1)
	Input.action_release("use_tool")
	t.check(await at(t, "hush", 2.0) and not g.escaping, "the last panel, and the quiet after it")
	t.check(await at(t, "run", Tuning.HUSH_TIME + 2.0) and await t.until(func() -> bool: return not g.unseen, 0.1) and g.escaping and not g.unseen, "the last panel lifts the lockdown")
	# Dawdle, and be caught again
	t.check(await t.until(func() -> bool: return g.kill_clock >= 0.0, 60.0), "now it hunts in earnest")
	await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0)
	t.check(p.alive and g.state == Game.State.PLAY and g.escaping and g.lesson.now() == "run", "caught again, back again")
	var out := false
	for go in 4: # it may well catch you more than once: run again
		Input.action_press("sprint")
		if await walk(t, f.cell_pos(f.exit_cell)):
			turn(t, PI)
			Input.action_press("forward")
			out = await t.until(func() -> bool: return g.state == Game.State.WON or g.kill_clock >= 0.0, 10.0) and g.state == Game.State.WON
		Input.action_release("forward")
		Input.action_release("sprint")
		if out:
			break
		await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0)
	if not out:
		print("  player %s, exit %s, entity %s in state %d, kill %.1f, hint '%s', hatch %.2f, stamina %.2f" % [p.global_position, f.cell_pos(f.exit_cell), m.global_position, m.state, g.kill_clock, g.lesson.hint, f.door.rotation.y, p.stamina])
	t.check(out and p.escaped, "out through the hatch")
	print("  played through in %d s without reading" % (g.run_time - began))
	await t.frames(30)
	t.press(KEY_ENTER)
	await t.frames(3)
	t.check(g.state == Game.State.MENU and not g.tutorial and not g.unseen, "and Enter leads back to the menu")
	# Leaving half-way, and the real thing afterwards
	g.start_tutorial()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await t.frames(5)
	g.set_paused(true)
	t.check(t.get_tree().paused, "it can be paused")
	g.to_menu()
	await t.frames(3)
	t.check(g.state == Game.State.MENU and not g.tutorial, "and left")
	await t.fresh()
	t.check(g.lesson == null and g.tracker != null and g.facility.rooms.size() >= 15, "a normal run is untouched")
