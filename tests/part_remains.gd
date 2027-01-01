extends RefCounted
## Bringing a caught teammate back, with teammates who are only pretended: who may take
## what is left of whom, what becomes of it, and what steps out of the tank.
const Help := preload("res://tests/clone_help.gd")

static func begin(t, ids: Array) -> Game:
	var g: Game = t.g
	g._begin(9, PackedInt32Array(ids), false)
	g.tips.close()
	g.events.timer = 1e9
	g.set_physics_process(false) # nobody is really there to send anything to
	g.monster.set_physics_process(false)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	for p: Player in g.players.values():
		if not p.local:
			p.set_physics_process(false)
	for a in g.facility.airlocks: # nobody is there to open them for it
		g.facility.set_blast_door(a[2].index, false)
	Help.machine(g)
	return g

## Caught, and left lying.
static func fell(t, p: Player) -> void:
	t.g.monster.global_position = p.global_position + Vector3(0, 0, -1.2)
	t.g.catch_player(p)
	await t.until(func() -> bool: return p.thief != null and p.thief.hold == Thief.Hold.LYING, 6.0)
	t.g.monster.global_position = t.g.facility.cell_pos(t.g.facility.lair)

## Straight to the end of it.
static func hurry(t) -> void:
	t.g.tank_left = minf(t.g.tank_left, 0.05)
	await t.frames(6)

static func run(t) -> void:
	await t.fresh()
	await _alone(t)
	await _carrying(t)
	await _tank(t)
	await _yourself(t)
	await _leaving(t)
	await _endings(t)
	await _heard(t)
	t.g.to_menu()

static func _alone(t) -> void:
	var g := begin(t, [1])
	g.god = true
	g.catch_player(g.player)
	await t.frames(5)
	t.check(g.player.alive and g.remains.is_empty(), "god mode: nothing is left of you")
	await t.until(func() -> bool: return g.kill_clock < 0.0, 4.0)
	g.god = false
	g.carried = {}
	t.check("PUT" not in g.clone_prompt(), "alone, there is nobody to put in") # part_sample has the rest
	g.request_clone()
	g.request_remains(1)
	t.check(g.in_tank == 0 and g.carried.is_empty(), "and asking anyway does nothing")
	g.catch_player(g.player)
	t.check(g.state == Game.State.DEAD and g.remains.is_empty(), "one death still ends it")

static func _carrying(t) -> void:
	var g := begin(t, [1, 2, 3, 4])
	var f := g.facility
	var home := f.cell_pos(f.exit_cell)
	var a: Player = g.players[2]
	var b: Player = g.players[3]
	var c: Player = g.players[4]
	a.global_position = home + Vector3(0, 0, -8)
	b.global_position = f.cell_pos(f.lair)
	c.global_position = f.cell_pos(f.lair)
	g.player.global_position = home
	g.monster.global_position = a.global_position + Vector3(0, 0, -1.2)
	g.catch_player(a)
	g.take_remains(g.player, 2)
	t.check(g.remains.has(2) and g.carried.is_empty(), "nothing to take while it still has them")
	await t.until(func() -> bool: return a.thief.hold == Thief.Hold.LYING, 6.0)
	g.request_remains(2)
	t.check(g.carried.is_empty(), "nor from down the hall")
	await t.face(g.remains[2], a.global_position + Vector3(0, 0, 1.3))
	t.check(g.player.find_interactable() == g.remains[2] and "TAKE" in g.remains[2].prompt(), "a body can be picked up: " + g.remains[2].prompt())
	t.press(KEY_E)
	await t.frames(3)
	t.check(g.carried.get(1) == 2 and g.remains.is_empty() and not a.thief.visible and a.collision_layer == 0, "and then it is gone from the floor")
	t.check(g.hud.gauges.load_plate.visible, "and on your belt")
	g.request_remains(2)
	t.check(g.carried.size() == 1, "asking twice changes nothing")
	# One each
	b.global_position = g.player.global_position + Vector3(0, 0, 1.0)
	await fell(t, b)
	g.request_remains(3)
	t.check(g.remains.has(3) and g.carried[1] == 2 and g.remains[3].prompt() == "", "nobody carries two")
	g.take_remains(b, 3)
	t.check(g.remains.has(3) and not g.carried.has(3), "and the dead carry nobody")
	# Dropped by somebody who is caught
	c.global_position = g.player.global_position
	g.carried = {4: 2}
	await t.frames(3)
	t.check(c.thief._load != null, "the others see it on whoever has it")
	await fell(t, c)
	t.check(g.carried.is_empty() and g.remains.size() == 3 and g.remains[2].bagged and not g.remains[4].bagged, "whoever is caught drops it, and both can be collected")
	var r: Remains = g.remains[2]
	g.player.radar.contacts.clear()
	g.ping_team()
	var found := g.player.radar.contacts.filter(func(e: Dictionary) -> bool: return e.label.ends_with("remains"))
	t.check(found.size() == 3 and g.remains.values().all(func(o: Remains) -> bool: return found.any(func(e: Dictionary) -> bool: return e.pos.is_equal_approx(o.global_position))), "the pinger finds all three, bodies and sack")
	t.check(g.player.radar.contacts.size() == 3, "and marks nobody dead as alive")
	t.check(r.global_position.distance_to(c.global_position) < 1.0 and f.cell_of(r.global_position) in f.cells, "right where they were")
	await t.face(r, r.global_position + Vector3(0, 0, 0.5))
	for id in [3, 4]: # not the bodies beside it
		g.remains[id].remove_from_group("interactable")
	t.check(g.player.find_interactable() == r and r.prompt() != "", "the sack can be picked up again")
	g.request_remains(2)
	t.check(g.carried.get(1) == 2, "and is")
	# Out through the hatch with it
	g.carried = {4: 2}
	c.alive = true
	c.escaped = true
	c.global_position = home + Vector3(0, 0, 30)
	g._drop_remains(c)
	t.check(g.carried.is_empty() and g.remains[2].global_position.distance_to(home) < 1.5, "taken out of the building, it is left just inside")

static func _tank(t) -> void:
	var g := begin(t, [1, 2, 3])
	var f := g.facility
	var lab := f.clone_lab
	var a: Player = g.players[2]
	var b: Player = g.players[3]
	b.global_position = f.cell_pos(f.lair)
	a.global_position = f.cell_pos(f.exit_cell) + Vector3(0, 0, -3)
	await fell(t, a)
	g.player.global_position = a.global_position + Vector3(0, 0, 1.0)
	g.request_remains(2)
	g.request_clone()
	t.check(g.in_tank == 0 and g.carried.get(1) == 2, "the tank cannot be fed from afar")
	var heard := []
	var listen := func(_p: Vector3, r: float, _b: bool) -> void:
		if r == Tuning.NOISE_CLONE:
			heard.append(g.run_time)
	NoiseBus.noise_made.connect(listen)
	g.player.set_physics_process(false)
	g.player.global_position = Help.at_control(g)
	t.check("PUT" in g.clone_prompt(), "at the machine: " + g.clone_prompt())
	g.request_clone()
	g.request_clone()
	t.check(g.in_tank == 2 and lab.number == 2 and is_equal_approx(lab.whole, Tuning.CLONE_TIME) and g.carried.is_empty(), "in they go, for %d s" % lab.whole)
	t.check(g.clone_prompt() == "", "one at a time")
	g.player.global_position = f.cell_pos(f.exit_cell)
	await fell(t, b)
	g.player.global_position = b.global_position
	g.request_remains(3)
	g.player.global_position = Help.at_control(g)
	g.request_clone()
	t.check(g.in_tank == 2 and g.carried.get(1) == 3, "really one at a time")
	g.player.global_position = f.cell_pos(f.exit_cell)
	var began: float = heard[0]
	await t.until(func() -> bool: return a.alive, 60.0)
	t.check(absf(g.run_time - began - Tuning.CLONE_TIME) < 1.0 and heard.size() == ceili(Tuning.CLONE_TIME / Tuning.CLONE_NOISE_EVERY), "%.1f s, and heard %d times" % [g.run_time - began, heard.size()])
	NoiseBus.noise_made.disconnect(listen)
	t.check(a.global_position.distance_to(f.to_global(lab.out_spot)) < 0.01 and a in g.living() and lab.number == 0, "they step out where the machine says")
	t.check(a.collision_layer == 2 and a.is_in_group("radar_contact") and a.thief.hold == Thief.Hold.FREE and a.thief.is_visible_in_tree(), "on their feet, for the radar and for the eye")
	await t.frames(30)
	var shapes := a.get_children().filter(func(n: Node) -> bool: return n is CollisionShape3D).size()
	t.check(shapes == a.thief._hulls.size() + 1, "with one body's worth of shapes (%d)" % shapes)
	t.check(a.thief.skel.global_position.distance_to(a.global_position) < 0.1, "and standing there")
	# It does not notice them at first
	var m := g.monster
	m.global_position = a.global_position + Vector3(0.5, 0, 0)
	a.safe = Tuning.CLONE_SAFE
	t.check(m.look() == null and m._sense(0.0) == null, "for a few seconds it does not find them")
	await t.until(func() -> bool: return a.safe <= 0.0, 8.0)
	m._told[a] = [9.0, 0.0] # they have heard it by now
	t.check(m.look() == a, "and then it does")
	# Again takes longer
	await fell(t, a)
	t.check(g.remains.has(2) and not a.alive and a.thief.hold == Thief.Hold.LYING, "they can die again")
	g.carried = {}
	g.player.global_position = a.global_position
	g.request_remains(2)
	g.player.global_position = Help.at_control(g)
	g.request_clone()
	t.check(is_equal_approx(g.tank_whole, Tuning.CLONE_TIME + Tuning.CLONE_TIME_MORE), "the second time takes %d s" % g.tank_whole)
	await hurry(t)
	t.check(a.alive and g.grown[2] == 2, "and works as well")
	# The map afterwards
	var e: Array = g.record.ends.filter(func(d: Dictionary) -> bool: return d.id == 2)
	t.check(e.size() == 2 and e[0].back < e[1].time and e[1].back < INF, "both deaths are on record, and both returns")
	a.global_position += Vector3(0.5, 0, 0)
	await t.frames(40)
	g.catch_player(a)
	g.catch_player(g.player)
	t.check(g.state == Game.State.DEAD and g.recap.clock >= 0.0 and g.record.breaks[2].size() == 2, "the map takes it")
	var ok := true
	for i: int in g.record.breaks[2]:
		var when: PackedFloat32Array = g.record.tracks[2][1]
		ok = ok and g.recap.where(2, (when[i - 1] + when[i]) / 2.0) == g.record.tracks[2][0][i - 1]
	t.check(ok, "and nobody slides from where they died to the tank")
	g.recap.clock = 60.0
	await t.frames(5)

static func _yourself(t) -> void:
	var g := begin(t, [1, 2, 3])
	var f := g.facility
	var p := g.player
	var a: Player = g.players[2]
	a.global_position = f.cell_pos(f.exit_cell) + Vector3(0.8, 0, -4)
	g.players[3].global_position = f.cell_pos(f.lair + Vector2i.RIGHT)
	for i in 400:
		p.lidar._fire()
	var mine := p.lidar.count
	p.lidar.charge = 0.8
	p.radar.battery = 0.3
	await fell(t, p)
	g.record.others[2] = PackedVector3Array([Vector3(1, 1, 1), Vector3(2, 1, 1)])
	await t.until(func() -> bool: return g.watched != null, 5.0)
	g.watch(a)
	t.check(p.lidar.count == 2 and not a.body_mesh.visible, "you watch a teammate, with their dots")
	a.global_position = p.global_position
	g.take_remains(a, 1)
	a.global_position = Help.at_control(g)
	g.feed_tank(a)
	t.check(g.in_tank == 1, "who puts you in")
	await t.frames(20)
	a.global_position = f.cell_pos(f.exit_cell)
	await hurry(t)
	t.check(p.alive and g.living().size() == 3 and p.global_position.distance_to(f.to_global(f.clone_lab.out_spot)) < 0.3, "you are back")
	t.check(g.watched == null and g.kill_clock < 0.0 and g.dread < 0.1 and g.dead_for == 0.0 and not p.busy and a.body_mesh.visible, "with nothing left of dying or watching")
	t.check(p.lidar.count == mine and absf(p.lidar.charge - Tuning.CLONE_CHARGE) < 0.01 and p.stamina == 1.0 and p.tool == Player.Tool.LIDAR, "your own %d dots, and a nearly empty lidar" % p.lidar.count)
	t.check(p.thief == null and p.get_children().filter(func(n: Node) -> bool: return n is CollisionShape3D).size() == 1 and p.collision_layer == 2 and not p.is_in_group("radar_contact"), "in your own body, seen from inside")
	t.check(p.cam.position.distance_to(Vector3(0, 1.6, 0)) < 0.1 and not is_instance_valid(g.kill_lamp), "eyes where they belong")
	await t.frames(5)
	var from := p.global_position
	var way := -1.0
	for turn in 8: # whichever way is clear of the machine
		if way < 0.0 and p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.5, from + Vector3.UP * 0.5 + Vector3.FORWARD.rotated(Vector3.UP, turn * PI / 4) * 2.0, 1)).is_empty():
			way = turn * PI / 4
	p.rotation.y = way
	Input.action_press("forward")
	await t.frames(40)
	Input.action_release("forward")
	t.check(p.global_position.distance_to(from) > 0.8 and g.hud.gauges.visible, "and in control of it (%.1f m)" % p.global_position.distance_to(from))
	# And you can be caught again
	await t.until(func() -> bool: return p.safe <= 0.0, 8.0)
	await fell(t, p)
	t.check(not p.alive and g.remains.has(1) and g.state == Game.State.PLAY, "and you can be caught again")
	await t.until(func() -> bool: return g.watched != null, 5.0)
	t.check(g.watched != null and g.kill_clock < 0.0, "and watch again")

static func _leaving(t) -> void:
	var g := begin(t, [1, 2, 3])
	var f := g.facility
	var a: Player = g.players[2]
	var b: Player = g.players[3]
	b.global_position = f.cell_pos(f.lair)
	await fell(t, a)
	b.global_position = a.global_position
	g.take_remains(b, 2)
	var there := b.global_position
	g._on_peer_left(3)
	t.check(g.carried.is_empty() and g.remains.has(2) and g.remains[2].global_position.distance_to(there) < 1.0, "whoever disconnects leaves it where they were")
	g._on_peer_left(2)
	await t.frames(3)
	t.check(g.remains.is_empty() and g.get_tree().get_nodes_in_group("interactable").all(func(n: Node) -> bool: return not n is Remains), "and nothing is left of a dead one who does")
	g = begin(t, [1, 2, 3])
	a = g.players[2]
	await fell(t, a)
	g.player.set_physics_process(false)
	g.player.global_position = a.global_position
	g.request_remains(2)
	g._on_peer_left(2)
	await t.frames(3)
	t.check(g.carried.is_empty() and g.clone_prompt() == "", "not in your hands either")
	g = begin(t, [1, 2, 3])
	g.carried = {1: 2}
	g.players[2].alive = false
	g.player.set_physics_process(false)
	g.player.global_position = Help.at_control(g)
	g.request_clone()
	t.check(g.in_tank == 2, "somebody is growing")
	g._on_peer_left(2)
	await t.frames(3)
	t.check(g.in_tank == 0 and g.facility.clone_lab.number == 0 and g.state == Game.State.PLAY, "and the tank stops when they leave")

static func _endings(t) -> void:
	var g := begin(t, [1, 2])
	g.players[2].alive = false
	g.carried = {1: 2}
	g.player.set_physics_process(false)
	g.player.global_position = Help.at_control(g)
	g.request_clone()
	g.catch_player(g.player)
	t.check(g.state == Game.State.DEAD and g.in_tank == 0 and g.facility.clone_lab.number == 0, "the last one caught ends the run, whoever is in the tank")
	g = begin(t, [1, 2])
	t.check(g.remains.is_empty() and g.carried.is_empty() and g.in_tank == 0 and g.grown.is_empty(), "and the next begins with nothing of it")
	g.players[2].alive = false
	g.carried = {1: 2}
	g.player.set_physics_process(false)
	g.player.global_position = Help.at_control(g)
	g.request_clone()
	g._player_out.rpc()
	t.check(g.player.escaped and g.state == Game.State.WON, "the last one out ends it too")
	g = begin(t, [1, 2])
	g.players[2].alive = false
	g.carried = {1: 2}
	g.player.set_physics_process(false)
	g.player.global_position = Help.at_control(g)
	g.request_clone()
	g.to_menu()
	await t.frames(5)
	t.check(g.state == Game.State.MENU and g.in_tank == 0, "leaving for the menu stops it")

## It hears the tank from far away, even early in a run, and sets out for it. Now and then
## it is late, for the way round can be long; but a speaker can always draw it off.
static func _heard(t) -> void:
	var there := 0
	var told := ""
	for level: int in [Levels.EASY, Levels.MEDIUM, Levels.HARD]:
		t.g.level = level
		var g := begin(t, [1, 2, 3])
		var f := g.facility
		var m := g.monster
		var spot := f.to_global(f.clone_lab.out_spot)
		g.run_time = 400.0
		for p: Player in g.players.values(): # out of its way
			p.safe = 1e9
		var reach: float = Tuning.NOISE_CLONE * m._now(Tuning.HEARING) * g.rules.hearing * 0.75 # it cannot stroll out of earshot first
		var far := f.lair
		for c in f.cells:
			var d := f.cell_pos(c).distance_to(spot)
			if d < reach and d > f.cell_pos(far).distance_to(spot) and not f.dead_air(f.cell_pos(c)):
				far = c
		m.global_position = f.cell_pos(far)
		m.set_physics_process(true)
		g.in_tank = 2
		g.players[2].alive = false
		g.tank_left = Tuning.CLONE_TIME
		var from := m.global_position.distance_to(spot)
		var off: bool = await t.until(func() -> bool: return m.state == Monster.S.INVESTIGATE and m.target.distance_to(spot) < 16.0, Tuning.CLONE_NOISE_EVERY * 2 + 1.0)
		t.check(off, "%s: from %.0f m away it hears the tank and sets out" % [Levels.NAMES[level], from])
		if await t.until(func() -> bool: return m.global_position.distance_to(spot) < 10.0, g.tank_left):
			there += 1
		told += " %.0f" % m.global_position.distance_to(spot)
		var near: Speaker = null # one that it can get to
		for sp in f.speakers:
			if near == null or f.path_distance(m.global_position, sp.global_position) < f.path_distance(m.global_position, near.global_position):
				near = sp
		g.request_speaker(near.index, true)
		await t.frames(3)
		g._tank_noise = 0.0
		await t.frames(3)
		t.check(m.state in [Monster.S.LURED, Monster.S.SMASH, Monster.S.RAMPAGE], "and a speaker still draws it off")
	t.check(there >= 1, "it gets there before they are done, %d times out of 3 (metres left:%s)" % [there, told])
	t.g.level = Levels.MEDIUM
