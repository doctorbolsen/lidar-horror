extends RefCounted
## Plays the whole advanced tutorial with key presses and mouse movement.
const P = preload("res://tests/part_tutorial.gd")

static func key(t: Node, action: String) -> void:
	t.press(InputMap.action_get_events(action)[0].physical_keycode)

## Up to it, facing it, from the given spot.
static func face(t: Node, from: Vector3, thing: Vector3) -> void:
	await P.walk(t, from, 0.3)
	t.g.player.velocity = Vector3.ZERO
	var d: Vector3 = thing - t.g.player.global_position
	P.turn(t, atan2(-d.x, -d.z))
	await t.frames(2)

static func run(t: Node) -> void:
	var g := Game.new()
	t.g = g
	g.skip_intro = true
	t.add_child(g)
	g.title.open(Title.Sheet.TUTORIAL)
	g.title.choice = g.title.items().find("ADVANCED")
	g.title.choose()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await t.frames(2)
	var f := g.facility
	var p := g.player
	var m := g.monster
	t.check(g.tutorial and g.advanced and g.lesson is AdvancedTutorial and f.panels.size() == 1 and f.ranging != null and f.clone_lab != null, "the menu starts it, with its own building")
	t.check(f._reach(f.exit_cell, func(_c: Vector2i) -> bool: return true).size() == f.cells.size(), "and all of that joins up")
	t.check(g.lesson.steps().all(func(s: Array) -> bool: return not Tutorial.words(s[1] + s[2]).contains("{")), "every key it names is a real one")
	t.check(await P.at(t, "pulse"), "the first step is up")
	key(t, "tool_radar")
	var motor: Node3D = null
	for n: Node3D in t.get_tree().get_nodes_in_group("radar_contact"):
		if n is Machine and (motor == null or n.global_position.distance_to(p.global_position) < motor.global_position.distance_to(p.global_position)):
			motor = n
	p.look_at(Vector3(motor.global_position.x, 0, motor.global_position.z))
	t.check(await P.hold(t, "use_tool", "airlock", 14.0), "the radar finds a machine")
	t.check(p.global_position.distance_to(m.global_position) > 40.0, "and not the entity, which is far away")
	# Through the airlock
	await P.walk(t, f.cell_pos(Vector2i(7, 5)))
	await face(t, f.cell_pos(Vector2i(7, 5)), f.blast_doors[AdvancedMap.Door.OUT].global_position)
	key(t, "interact")
	t.check(await t.until(func() -> bool: return not f.blast_doors[AdvancedMap.Door.OUT].closed, 15.0) and f.blast_doors[AdvancedMap.Door.IN].closed, "one door shuts before the other opens")
	await t.frames(100)
	await P.walk(t, f.cell_pos(Vector2i(8, 5)))
	t.check(await P.at(t, "silence"), "the airlock")
	await P.walk(t, f.cell_pos(Vector2i(11, 5)))
	t.check(await P.at(t, "wind") and g.in_dead_air(), "the acoustics room")
	t.check(await P.hold(t, "crank", "dock", 14.0), "winding the lidar in there")
	# The lidar test room
	await t.frames(100)
	var r := f.ranging
	await P.walk(t, f.cell_pos(Vector2i(17, 5)))
	await face(t, r.to_global(Vector3(0, 0, 2.2)) * Vector3(1, 0, 1), r.cradle.global_position)
	key(t, "interact")
	t.check(await P.at(t, "scope", 2.0) and g.dock_holder == p.peer_id, "the lidar is docked")
	await face(t, r.to_global(Vector3(-0.95, 0, 2.2)) * Vector3(1, 0, 1), r.stand.global_position)
	key(t, "interact")
	t.check(await P.at(t, "take", 20.0) and g.radar_holder == p.peer_id, "the docked radar finds the entity, %d m away" % r.global_position.distance_to(m.global_position))
	key(t, "interact")
	await t.frames(5)
	await face(t, r.to_global(Vector3(0, 0, 2.2)) * Vector3(1, 0, 1), r.cradle.global_position)
	key(t, "interact")
	t.check(await P.at(t, "lift", 2.0) and p.has_lidar() and p.has_radar(), "and both are taken back")
	# A door by hand
	await t.frames(100)
	var hand := f.blast_doors[AdvancedMap.Door.HAND]
	await P.walk(t, f.cell_pos(Vector2i(22, 6)))
	await face(t, hand.global_position * Vector3(1, 0, 1) + Vector3(0, 0, -1.2), hand.global_position)
	Input.action_press("interact")
	t.check(await t.until(func() -> bool: return not hand.closed, 20.0), "a door cranked by hand")
	Input.action_release("interact")
	await t.frames(100)
	await P.walk(t, f.cell_pos(Vector2i(22, 8)))
	t.check(await P.at(t, "clones"), "and through")
	await P.walk(t, f.cell_pos(Vector2i(23, 9)))
	t.check(await P.at(t, "tracker", 5.0), "the cloning chamber")
	# The tracker
	var lies := g.tracker.global_position * Vector3(1, 0, 1)
	await P.walk(t, f.cell_pos(Vector2i(23, 13)))
	await face(t, lies + Vector3(0, 0, 1.2), lies)
	key(t, "interact")
	t.check(await P.at(t, "press", 2.0) and p.has_tracker(), "the tracker")
	key(t, "tool_tracker")
	await t.frames(60)
	t.check(await P.hold(t, "use_tool", "vat", 2.0) and g.tracker_uses == Tuning.TRACKER_USES - 1, "sets off the collar")
	await t.frames(60 * 8)
	t.check(not g.frozen and m.state == Monster.S.CHEW and p.alive, "the entity gnaws at a vat, and waits for you to see it")
	# The coolant bay
	await P.walk(t, f.cell_pos(Vector2i(20, 15)))
	t.check(await P.at(t, "cold", 20.0) and m.state == Monster.S.DOCILE and f.kind_at(f.cell_of(m.global_position)) == Facility.Kind.COOLANT, "the vat bursts, and the entity curls up")
	await t.frames(60 * 90)
	t.check(m.docile > 0.0 and g.lesson.now() == "cold", "for as long as you take")
	t.check(p.frost(p.tool) >= 1.0, "the tool in hand freezes")
	await P.walk(t, f.cell_pos(Vector2i(AdvancedMap.WARM, 15)))
	t.check(await P.at(t, "ice", 3.0) and not g.is_cold(p.global_position), "past it, out of the gas (%.1f s)" % g.lesson.since)
	await t.frames(60 * 5)
	t.check(await P.hold(t, "smack", "on", 9.0), "the ice comes off")
	await t.frames(100)
	await P.walk(t, f.cell_pos(Vector2i(15, 20)) + Vector3(0.6, 0, 0))
	t.check(await P.at(t, "panel", 4.0) and f.blast_doors[AdvancedMap.Door.LAST].closed and m.docile == 0.0, "the gate shuts, with the entity behind it")
	await P.use(t, f.panels[0])
	t.check(await t.until(func() -> bool: return g.hack.visible, 2.0), "the panel opens")
	g.report_hack(0, true)
	g.hack.close()
	t.check(await P.at(t, "run", Tuning.HUSH_TIME + 2.0) and await t.until(func() -> bool: return not g.unseen, 0.2), "it is broken, and the entity is off its lead")
	t.check(await t.until(func() -> bool: return g.kill_clock >= 0.0, 60.0), "dawdle, and you are caught")
	await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0)
	t.check(p.alive and g.state == Game.State.PLAY and g.lesson.hint != "", "and only go back a little")
	var out := false
	var goes := 0
	while not out and goes < 4:
		goes += 1
		Input.action_press("sprint")
		if await P.walk(t, f.cell_pos(f.exit_cell)):
			P.turn(t, PI)
			Input.action_press("forward")
			out = await t.until(func() -> bool: return g.state == Game.State.WON or g.kill_clock >= 0.0, 10.0) and g.state == Game.State.WON
		Input.action_release("forward")
		Input.action_release("sprint")
		await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0)
	t.check(out, "out through the hatch, at attempt %d" % goes)
	await t.frames(30)
	t.press(KEY_ENTER)
	await t.frames(3)
	t.check(g.state == Game.State.MENU and not g.tutorial, "and Enter leads back to the menu")
	g.start_tutorial()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await t.frames(2)
	t.check(not g.advanced and not g.lesson is AdvancedTutorial and g.facility.panels.size() == 2, "the first tutorial is still the first")
