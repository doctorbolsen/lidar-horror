extends RefCounted
## Alone: a sample left in the cloning tank is a second life, once, and only if it is done.
const Help := preload("res://tests/clone_help.gd")

static func begin(t) -> Game:
	var g: Game = t.g
	g._begin(9, PackedInt32Array([1]), false)
	g.tips.close()
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	g.player.set_physics_process(false)
	return g

static func leave(t) -> void:
	t.g.player.global_position = Help.at_control(t.g)
	t.g.request_clone()
	await t.frames(2)

static func ready(t) -> void:
	t.g.tank_left = minf(t.g.tank_left, 0.02)
	await t.frames(4)

static func caught(t) -> void:
	var p: Player = t.g.player
	t.g.monster.global_position = p.global_position + Vector3(0, 0, -1.2)
	t.g.catch_player(p)

static func run(t) -> void:
	await t.fresh()
	await _without(t)
	await _second(t)
	await _way_out(t)
	await _got_out(t)
	await _with_others(t)
	t.g.to_menu()

static func _without(t) -> void:
	var g := begin(t)
	t.check("SAMPLE" in g.clone_prompt(), "alone, the machine offers: " + g.clone_prompt())
	g.player.global_position = g.facility.cell_pos(g.facility.exit_cell)
	g.request_clone()
	t.check(g.sample == Game.Sample.NONE and g.in_tank == 0, "not from afar")
	caught(t)
	t.check(g.state == Game.State.DEAD, "no sample: one death ends it")
	g = begin(t)
	t.check(g.sample == Game.Sample.NONE and g.monster.grace(), "a new run starts without one")
	var heard := []
	var listen := func(_p: Vector3, r: float, _b: bool) -> void:
		if r == Tuning.NOISE_CLONE:
			heard.append(g.run_time)
	NoiseBus.noise_made.connect(listen)
	await leave(t)
	t.check(g.sample == Game.Sample.GROWING and g.clone_prompt() == "" and is_equal_approx(g.facility.clone_lab.whole, Tuning.SAMPLE_TIME), "a sample goes in, for %d s, and only one" % Tuning.SAMPLE_TIME)
	t.check(not g.monster.grace(), "which ends the quiet start")
	await t.until(func() -> bool: return g.run_time > 20.0, 25.0)
	t.check(heard.size() == ceili(20.0 / Tuning.CLONE_NOISE_EVERY), "as loud and as often as with a teammate (%d in 20 s)" % heard.size())
	NoiseBus.noise_made.disconnect(listen)
	caught(t)
	t.check(g.state == Game.State.DEAD and g.in_tank == 0 and g.facility.clone_lab.number == 0, "caught before it is done: over")

static func _second(t) -> void:
	var g := begin(t)
	var f := g.facility
	var lab := f.clone_lab
	var p := g.player
	p.lidar.spread = 0.6
	for i in 400:
		p.lidar._fire()
	g._panel_down(0, false)
	await leave(t)
	await t.until(func() -> bool: return g.sample == Game.Sample.WAITING, Tuning.SAMPLE_TIME + 2.0)
	t.check(g.sample == Game.Sample.WAITING and g.in_tank == 0 and lab.waiting and lab.level > 0.95 and lab.grow == 1.0, "after a minute somebody waits in there")
	await t.frames(300)
	t.check(lab.run == 0.0 and not lab._loop.playing and lab.glow < 0.4 and lab._light.visible and not lab.is_in_group("radar_contact"), "quietly, in a dim light")
	t.check(g.clone_prompt() == "", "and one is enough")
	# Caught with everything that can be lost
	g.tracker_holder = 1
	if g.tracker:
		g.tracker.queue_free()
		g.tracker = null
	g._dock_set(1, false)
	g._dock_set(1, true)
	p.radar.battery = 0.5
	var at := f.cell_pos(f.exit_cell) + Vector3(0, 0, -4)
	p.global_position = at
	var clock := g.run_time
	var kept: int = p.lidar.kept().size()
	var children := g.world.get_child_count()
	g.monster.set_physics_process(true)
	caught(t)
	t.check(g.state == Game.State.PLAY and not p.alive and g.kill_clock >= 0.0, "caught with one waiting: the kill, but not the end")
	t.check(g.tracker != null and g.tracker.global_position.distance_to(at) < 1.0 and g.dock_holder == 0 and g.radar_holder == 0, "the tracker lies there, and nothing is docked any more")
	t.check(await t.until(func() -> bool: return g.wake_clock >= 0.0, Tuning.KILL_TIME + 2.0), "then you come to in the tank")
	await t.frames(3)
	t.check(p.cam.global_position.distance_to(lab.global_position) < 2.3 and not p.alive and g.kill_clock < 0.0, "looking out of it")
	var far := f.path_distance(g.monster.global_position, f.to_global(lab.out_spot))
	t.check(far >= Tuning.WAKE_DISTANCE - 4.0, "with the entity well away (%.0f m)" % far)
	t.check(await t.until(func() -> bool: return p.alive, Tuning.WAKE_TIME + 1.0), "and step out")
	t.check(p.global_position.distance_to(f.to_global(lab.out_spot)) < 0.1 and p.cam.position.is_equal_approx(Vector3(0, 1.6, 0)) and not p.busy and p.collision_layer == 2, "in front of it")
	t.check(p.safe > 5.0 and g.monster.tired > 10.0 and p.lidar.charge == Tuning.CLONE_CHARGE and p.has_lidar() and p.has_radar() and p.radar.battery == 0.5, "left alone for a while, with next to nothing in the lidar")
	t.check(p.lidar.kept().size() > kept * 0.9 and g.panels_left == f.panels.size() - 1 and g.run_time > clock + 5.0 and g.fair, "the same dots, panels and clock")
	await t.frames(10)
	var old: Player = null
	for n in g.world.get_children():
		if n is Player and n != p:
			old = n
	t.check(old != null and old.thief.hold == Thief.Hold.LYING and old.global_position.distance_to(at) < 0.3 and not old.is_in_group("radar_contact") and g.players.size() == 1, "your old body lies where you fell")
	t.check(g.world.get_child_count() <= children + 4, "and nothing else is left over")
	t.check(g.record.ends.size() == 1 and g.record.ends[0].back < INF and g.record.breaks.has(1), "the map at the end knows both")
	t.check(g.board.entries().any(func(e: Array) -> bool: return "OPENED FROM INSIDE" in e[1]), "so does the office")
	p.set_physics_process(true)
	Input.action_press("forward")
	await t.frames(30)
	Input.action_release("forward")
	t.check(p.velocity.length() > 0.5, "you can walk")
	p.set_physics_process(false)
	await t.frames(600)
	t.check(lab.door == 1.0 and g.clone_prompt() == "" and g.state == Game.State.PLAY, "the tank stands open, and does no more")
	g.monster.set_physics_process(false)
	caught(t)
	t.check(g.state == Game.State.DEAD, "the second death ends it")
	t.check(g.record.ends.size() == 2 and g.record.ends[1].back == INF, "and is the last position")

## The last panel does not take it away, but it is too late to start then.
static func _way_out(t) -> void:
	var g := begin(t)
	for i in g.facility.panels.size():
		g._panel_down(i, false)
	await t.until(func() -> bool: return g.escaping, 15.0)
	t.check(g.escaping and g.clone_prompt() == "", "with the exit open it is too late to leave one")
	g = begin(t)
	await leave(t)
	await ready(t)
	for i in g.facility.panels.size():
		g._panel_down(i, false)
	await t.until(func() -> bool: return g.escaping, 15.0)
	g.monster.set_physics_process(true)
	caught(t)
	t.check(await t.until(func() -> bool: return g.player.alive, 12.0), "but one that waits still works on the way out")
	t.check(g.escaping and g.state == Game.State.PLAY and g.player.safe > 5.0, "with the alarm still going")
	await t.frames(60 * 10)
	t.check(g.monster.state != Monster.S.WANDER, "and the entity still tearing the place down (%s)" % Monster.S.keys()[g.monster.state])

## Getting out with one still waiting: that is the end, and nobody wakes up in there.
static func _got_out(t) -> void:
	var g := begin(t)
	await leave(t)
	await ready(t)
	t.check(g.second_life(), "one waits")
	for i in g.facility.panels.size():
		g._panel_down(i, false)
	await t.until(func() -> bool: return g.escaping, 15.0)
	g.player.global_position = Vector3(g.facility.cell_pos(g.facility.exit_cell).x, 0, Facility.GH * Facility.CELL + Tuning.WAY_OUT + 0.5)
	t.check(await t.until(func() -> bool: return g.player.escaped, 1.0), "out through the hatch")
	t.check(g.state == Game.State.WON, "which wins the run, unused sample or not")
	await t.frames(60 * 6)
	t.check(g.state == Game.State.WON and g.wake_clock < 0.0 and g.sample == Game.Sample.WAITING and g.player.escaped, "and nobody comes to in the tank after that")

static func _with_others(t) -> void:
	var g: Game = t.g
	g._begin(9, PackedInt32Array([1, 2]), false)
	g.set_physics_process(false)
	g.monster.set_physics_process(false)
	g.players[2].set_physics_process(false)
	g.player.set_physics_process(false)
	await leave(t)
	t.check(g.sample == Game.Sample.NONE and g.in_tank == 0 and g.clone_prompt() == "", "in co-op nobody leaves samples")
	g._clear_remains(2)
	g.players[2].remove_from_play()
	g.players.erase(2)
	t.check(g.clone_prompt() == "", "not even if everybody else has gone")
	g.start_tutorial(true)
	g.player.set_physics_process(false)
	await leave(t)
	t.check(g.sample == Game.Sample.GROWING and g.tank_left <= Tuning.SAMPLE_LESSON, "the advanced tutorial shows it, and takes less time over it")
	g.start_tutorial()
	t.check(g.clone_prompt() == "", "the first tutorial knows nothing of it")
