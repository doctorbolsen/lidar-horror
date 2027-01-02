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

## On the floor in front of something, on the side of the room's middle.
static func _before(t: Node, thing: Vector3) -> Vector3:
	return ((t.g.lesson._middle(AdvancedMap.CLONES) - thing) * Vector3(1, 0, 1)).normalized() * 0.9

## Along the tunnel to a place in it, turning with the mouse.
static func crawl(t: Node, to: Vector3, secs := 30.0) -> bool:
	var p: Player = t.g.player
	var w: Crawlways = t.g.facility.crawl
	Input.action_press("forward")
	var there := false
	for i in int(secs * 60):
		if t.g.kill_clock >= 0.0:
			break
		var path := w.path(p.global_position, to)
		var goal := to
		if path.size() > 2: # the middle of the next cell, from the middle of this one
			var along := (path[1] - path[0]).normalized()
			goal = path[1] if (p.global_position - path[0]).slide(along).slide(Vector3.UP).length() < 0.25 else path[0]
		elif path.size() == 2 and ((to - path[0]) * Vector3(1, 0, 1)).length() > 0.5 and not there:
			there = ((p.global_position - path[0]) * Vector3(1, 0, 1)).length() < 0.2
			goal = to if there else path[0]
		var d := (goal - p.global_position) * Vector3(1, 0, 1)
		if ((to - p.global_position) * Vector3(1, 0, 1)).length() < 0.35:
			Input.action_release("forward")
			return true
		P.turn(t, atan2(-d.x, -d.z))
		await t.get_tree().physics_frame
	Input.action_release("forward")
	return false

## The maintenance tunnels, past the gate that does not open.
static func _under(t: Node) -> void:
	var g: Game = t.g
	var f := g.facility
	var p := g.player
	var m := g.monster
	var w := f.crawl
	t.check(w.hatches.size() == 2 and f.blast_doors[AdvancedMap.Door.LAST].closed, "the gate stays shut")
	await P.walk(t, f.cell_pos(AdvancedMap.DOWN))
	p.velocity = Vector3.ZERO
	await t.frames(5)
	key(t, "interact")
	t.check(await P.at(t, "recess", 3.0) and p.crawling() and m.docile > 0.0, "down the hatch, and the entity is still asleep")
	await t.until(func() -> bool: return p.climbing <= 0.0, 2.0)
	t.check(p.find_interactable() == null, "there is no way back")
	var recess: Vector3 = g.lesson._recess()
	t.check(await crawl(t, recess) and await P.at(t, "still"), "into the recess, %d m on" % w.distance(w.ladders[0].global_position, recess))
	t.check(p.alive and m.burrow.stage == Burrow.TEARING and w.distance(w.ladders[1].global_position, recess) > 20.0, "it comes in by the other hatch, %d m off" % w.distance(w.ladders[1].global_position, recess))
	# Out into its way
	await crawl(t, Crawlways.foot(Vector2i(floori(recess.x / 4), floori(recess.z / 4))), 4.0)
	t.check(await t.until(func() -> bool: return g.kill_clock >= 0.0, 15.0), "whoever is in its way is caught")
	await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0)
	await t.frames(5)
	t.check(p.alive and w.in_niche(p.global_position) and g.lesson.now() == "still" and g.lesson.hint != "" and m.burrow.stage == Burrow.TEARING, "and put back into the recess, for another go")
	var near := [INF]
	t.check(await t.until(func() -> bool:
		near[0] = minf(near[0], p.global_position.distance_to(m.global_position))
		return g.lesson.now() == "water", 30.0) and near[0] < 2.0 and g.kill_clock < 0.0, "keeping still, it goes by, %.1f m away" % near[0])
	t.check(g.raining, "and the sprinklers come on")
	t.check(await crawl(t, w.ladders[1].global_position, 50.0), "on to the other hatch")
	t.check(w.level > 0.3, "through the water (%.2f)" % w.level)
	await t.frames(60 * 20)
	t.check(p.alive and not w.flooded() and p.air >= 1.0, "nobody drowns, however long they take (%.2f)" % w.level)
	key(t, "interact")
	t.check(await P.at(t, "panel", 4.0) and p.global_position.y == 0.0 and m.docile == 0.0 and not m.burrow.on() and m.global_position.x < f.cell_pos(Vector2i(14, 20)).x + 2.1, "up on the far side of the gate, with the entity behind it")

## The valuable in the acoustic room: seen first, then taken, and none of it counts.
static func _steal(t: Node) -> void:
	var g: Game = t.g
	var p := g.player
	var found := Feats.found.duplicate()
	await t.frames(5)
	var it: Valuable = g.loot.lying.get(AdvancedTutorial.LOOT)
	t.check(it != null and g.in_dead_air() and g.facility.kind_at(g.facility.cell_of(it.global_position)) == Facility.Kind.ANECHOIC, "something lies in the acoustic room")
	var lies := it.global_position * Vector3(1, 0, 1)
	# From the door, with the lidar as it is, until there is enough amber on it
	await face(t, g.facility.cell_pos(Vector2i(11, 5)), lies)
	t.check(p.tool == Player.Tool.LIDAR and p.find_interactable() != it, "not to be taken before it has been seen")
	var began := g.run_time
	p.cam.look_at(it.global_position)
	Input.action_press("use_tool")
	t.check(await t.until(func() -> bool: return it.is_in_group("interactable"), 25.0), "the lidar finds it, from %.1f m (%.1f s)" % [p.global_position.distance_to(lies), g.run_time - began])
	Input.action_release("use_tool")
	p.cam.rotation.x = 0.0
	t.check(g.record.amber.values().has(true) and g.lesson.now() == "worth", "in amber")
	await face(t, lies + Vector3.LEFT * 1.2, lies) # the chair is on the other side
	t.check(p.find_interactable() == it and it.prompt().contains(Settings.key("interact")), "and it can be taken, from %.1f m" % p.global_position.distance_to(lies))
	key(t, "interact")
	t.check(await P.at(t, "dock", 2.0) and g.loot.lying.is_empty() and not g.record.amber.values().has(true), "it is taken, and the amber goes with it")
	await t.frames(3)
	t.check(Feats.found == found and g.loot.held.is_empty() and g.loot.out.is_empty() and not g.job.any(), "but it was only for show: nothing is found, held or asked for")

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
	t.check(await P.at(t, "wind") and g.in_dead_air(), "the acoustic room")
	t.check(await P.hold(t, "crank", "worth", 14.0), "winding the lidar in there")
	await _steal(t)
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
	await face(t, g.lesson._intake() * Vector3(1, 0, 1) + _before(t, g.lesson._intake()), g.lesson._intake())
	t.check(g.clone_prompt() != "", "the tank wants blood")
	key(t, "interact")
	t.check(await P.at(t, "mates", 2.0) and g.sample == Game.Sample.GROWING, "and gets it")
	t.check(await P.at(t, "tracker", 9.0), "the cloning chamber")
	t.check(await t.until(func() -> bool: return g.sample == Game.Sample.WAITING, 12.0), "where somebody is waiting now")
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
	t.check(await P.hold(t, "smack", "hatch", 9.0), "the ice comes off")
	await t.frames(100)
	await _under(t)
	await P.use(t, f.panels[0])
	t.check(await t.until(func() -> bool: return g.hack.visible, 2.0), "the panel opens")
	g.report_hack(0, true)
	g.hack.close()
	t.check(await P.at(t, "run", Tuning.HUSH_TIME + 2.0) and await t.until(func() -> bool: return not g.unseen, 0.2), "it is broken, a pause, and the entity is off its lead")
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
	t.check(g.loot.brought().is_empty() and g.job.results().all(func(r: Dictionary) -> bool: return r.state != Job.State.DONE), "with nothing that counts")
	await t.frames(30)
	t.press(KEY_ENTER)
	await t.frames(3)
	t.check(g.state == Game.State.MENU and not g.tutorial, "and Enter leads back to the menu")
	g.start_tutorial()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await t.frames(2)
	t.check(not g.advanced and not g.lesson is AdvancedTutorial and g.facility.panels.size() == 2, "the first tutorial is still the first")
