extends RefCounted
## Holding your breath, what it costs, walls when crouched, and that the entity is always
## heard before it finds anybody.

static func run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var p := g.player
	var m := g.monster
	m.set_physics_process(false)
	var heard := []
	NoiseBus.noise_made.connect(func(_p: Vector3, r: float, _b: bool) -> void: heard.append(r))
	# Your lungs
	t.check(Settings.DEFAULTS.breath == [KEY_SPACE], "it is on the space bar")
	Input.action_press("breath")
	Input.action_press("forward")
	var from := p.global_position
	await t.frames(30)
	t.check(p.holding and p.global_position.distance_to(from) < 0.1, "holding your breath keeps you where you are")
	t.check(p.hands() & Thief.HOLDING != 0, "and the others are told")
	var how := p.hands()
	p.set_hands(how)
	t.check(p.holding and p.tool == Player.Tool.LIDAR, "in a way that they can read")
	Input.action_release("forward")
	var secs := 0.5
	while p.holding and secs < 20.0:
		await t.get_tree().physics_frame
		secs += 1.0 / 60.0
	t.check(absf(secs - Tuning.BREATH_TIME) < 0.7 and p.winded, "for %.1f seconds" % secs)
	t.check(heard.has(Tuning.NOISE_GASP), "then you gasp for air, and that is loud")
	await t.frames(20)
	t.check(not p.holding, "and the key does nothing until you let go of it")
	Input.action_release("breath")
	await t.frames(5)
	Input.action_press("breath")
	await t.frames(10)
	t.check(not p.holding, "nor while you are out of breath")
	Input.action_release("breath")
	p.stamina = 1.0
	p.winded = false
	await t.frames(5)
	heard.clear()
	Input.action_press("breath")
	await t.frames(90)
	Input.action_release("breath")
	await t.frames(5)
	t.check(heard == [Tuning.NOISE_BREATH], "let go in time, it is next to nothing")
	# What it is good for
	var f := g.facility
	var at := f.cell_pos(f.exit_cell) + Vector3(1.4, 0, 0)
	p.set_physics_process(false)
	p.global_position = at
	m.threat_set = 1.0
	m.aggression = 1.0
	m.global_position = f.cell_pos(f.exit_cell) + Vector3(0, 0, -0.3)
	await t.frames(3)
	t.check(m.can_see(p), "right beside you, it finds you")
	p.holding = true
	t.check(not m.can_see(p), "but not by a wall with your breath held")
	m.global_position = at + Vector3(-0.6, 0, 0)
	m.state = Monster.S.INVESTIGATE
	t.check(m.can_see(p), "unless it was coming to where you are")
	m.global_position = f.cell_pos(f.exit_cell) + Vector3(0, 0, -1.5)
	m.state = Monster.S.CHASE
	m.prey = p
	m.unseen = 0.0
	t.check(m.can_see(p), "nor does it help once it has you")
	m.unseen = 1.5
	t.check(not m.can_see(p), "though it does when it has lost you")
	p.holding = false
	# It walks past, on its way from one end of the hall to the other
	for held: bool in [true, false]:
		m._told.clear()
		m.state = Monster.S.INVESTIGATE
		m.stalk_rest = 999.0
		m.leap_wait = 999.0
		m.surface_time = 999.0
		m.aggression = 0.6
		m.global_position = f.cell_pos(f.exit_cell + Vector2i(0, -4))
		m.target = f.cell_pos(f.exit_cell)
		p.global_position = f.cell_pos(f.exit_cell + Vector2i(0, -1)) + Vector3(1.45, 0, 0)
		m.set_physics_process(true)
		var chased := false
		var told := -1.0
		var clock := 0.0
		var closest := INF
		while clock < 9.0 and not chased:
			await t.get_tree().physics_frame
			clock += 1.0 / 60.0
			closest = minf(closest, m.global_position.distance_to(p.global_position))
			p.holding = held and closest < 8.0
			p.stamina = 1.0
			if told < 0.0 and m._told.has(p):
				told = clock
			chased = m.state == Monster.S.CHASE
			if m.state != Monster.S.INVESTIGATE:
				break
		if held:
			t.check(not chased and closest < 2.0, "it walks right past you (%.1f m)" % closest)
		else:
			t.check(chased and told >= 0.0 and clock - told >= Tuning.TELL_REACT - 0.1, "otherwise it finds you, %.1f s after you first heard it" % (clock - told))
		m.set_physics_process(false)
	p.holding = false
	# Stalking it is silent until the last moment
	m._told.clear()
	m.state = Monster.S.STALK
	m.timer = 30.0
	m.global_position = p.global_position + Vector3(-1.45, 0, -7.0)
	m.nearest = INF
	m._look_wait = 0.0
	m._tell(0.01)
	t.check(m._told.is_empty(), "stalking, it keeps quiet")
	m.global_position.z += 2.0
	m._look_wait = 0.0
	m._tell(0.01)
	t.check(m._told.has(p) and m.timer <= Tuning.STALK_TOLD, "until it is almost upon you")
	t.check(not m._fair(p), "and then you have a moment")
	Input.action_release("forward")

## Pressed hard it leaves; left alone it comes their way. Part of its own: part_pacing.
static func pacing(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var f := g.facility
	var p := g.player
	var m := g.monster
	m.threat_set = 0.5
	m.woken = true
	p.set_physics_process(false)
	m.set_physics_process(false)
	m.global_position = t._cell_at(p.global_position, 60.0)
	m.nearest = 60.0
	m.state = Monster.S.WANDER
	m.quiet_for = g.rules.quiet - 1.0
	m._pace(0.5)
	t.check(not m.drifting(), "for a while it goes where it likes")
	m._pace(1.0)
	t.check(m.drifting(), "left alone for %d s, it drifts" % g.rules.quiet)
	m._new_wander()
	var goal := f.cell_of(m.target)
	var here := f.cell_of(p.global_position)
	t.check(goal != here and maxi(absi(goal.x - here.x), absi(goal.y - here.y)) <= Tuning.DRIFT_ASTRAY, "somebody's way, but not to where they are")
	m.nearest = 8.0
	m._pace(0.1)
	t.check(not m.drifting(), "until it has been close by")
	m.pressure = 0.79
	m.nearest = 5.0
	for i in 200:
		m._pace(0.016)
	t.check(m.leaving > 0.0 and m.pressure < 0.6, "after pressing them hard it takes itself off")
	t.check(m._people_by(m.target) >= Tuning.AWAY_FROM - Facility.CELL, "to somewhere well away (%d m)" % m._people_by(m.target))
	m.stalk_rest = 0.0
	t.check(not m._start_stalk(), "and does not stalk")
	m.leaving = 0.0
	m._passing = false
	m.pressure = 0.0
	m.nearest = 6.0
	m.state = Monster.S.WANDER
	m._pace(0.016)
	m.nearest = 16.0
	m._pace(0.016)
	t.check(m.leaving > Tuning.PASSED_BY - 1.0, "having passed somebody by, it does not turn straight round")
	t.check(Levels.ALL[0].quiet > Levels.ALL[1].quiet and Levels.ALL[1].quiet > Levels.ALL[2].quiet and Levels.ALL[0].away > Levels.ALL[2].away, "all of it more gently on easy")
