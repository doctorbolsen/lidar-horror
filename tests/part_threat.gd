extends RefCounted
## The entity starts out timid and gets worse; and what happens once the last panel falls.

static func run(t: Node) -> void:
	await _slope(t)
	await _grace(t)
	await _timid(t)
	await _lessons(t)
	await _escape(t)

## Threat follows the panels that are gone, and time only nudges it.
static func _slope(t: Node) -> void:
	var seen := {}
	var ok := true
	await t.fresh()
	for go in 3:
		t.g.level = go
		await t.fresh()
		var m: Monster = t.g.monster
		m.set_physics_process(false)
		m.threat_set = -1.0
		var n: int = t.g.facility.panels.size()
		var top: float = t.g.rules.threat
		var steps: Array[float] = []
		for left in range(n, 0, -1):
			t.g.panels_left = left
			t.g.run_time = 0.0
			steps.append(m.threat())
			t.g.run_time = 1e6
			if absf(m.threat() - minf(top, steps[-1] + Tuning.THREAT_TIME * top)) > 0.001:
				ok = false
		seen[n] = steps
		if steps[0] != 0.0 or absf(steps[-1] - top) > 0.001 or t.g.rules.steps.size() != n:
			ok = false
		for i in range(1, n):
			if steps[i] < steps[i - 1] + 0.05:
				ok = false
	t.g.level = Levels.MEDIUM
	t.check(ok and seen.size() == 3, "threat goes from 0 to its worst with 3, 4 or 5 panels: %s" % [seen])
	t.check(range(1, 4).all(func(i: int) -> bool: return seen[5][i] >= seen[4][i] - 0.11 and (i == 3 or seen[5][i] > seen[4][i])) and seen[4][1] > seen[3][1], "and the same panels lost count for no less in a bigger building")
	t.check(Tuning.THREAT_TIME < Tuning.THREAT_POUNCE, "waiting alone teaches it nothing")

static func _grace(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var m := g.monster
	var f := g.facility
	g.player.set_physics_process(false)
	m.threat_set = -1.0
	m.aggression = 0.0
	NoiseBus.emit_noise(m.global_position + Vector3(4, 0, 0), Tuning.NOISE_HACK_FAIL)
	m.feel_scan(g.player.global_position, 500)
	t.check(m.grace() and m.state == Monster.S.WANDER and m.aggression == 0.0, "at first it ignores noise and lidar")
	var near := 0
	for i in 60:
		m._new_wander()
		if f.path_distance(m.target, g.player.global_position) < Tuning.GRACE_DISTANCE:
			near += 1
	t.check(near < 3, "and keeps far away (%d of 60 trips came near)" % near)
	m.passive = true
	m.global_position = g.player.global_position + Vector3(0, 0, -1.5)
	m.target = m.global_position
	await t.frames(120)
	t.check(m.state == Monster.S.WANDER and g.player.alive and m.global_position.distance_to(g.player.global_position) < 1.7, "passive, it stands beside you and does nothing")
	m.passive = false
	m._told[g.player] = [9.0, 0.0] # they have heard it
	await t.frames(3)
	t.check(m.state == Monster.S.CHASE and m.warning > 1.0, "but touching it is never safe")
	m.set_physics_process(false)
	m.stun(1.0)
	t.check(not m.grace(), "provoking it ends the peace")
	m.woken = false
	g.run_time = Tuning.GRACE_TIME + 1.0
	t.check(not m.grace(), "so does time")
	g.run_time = 0.0
	g.report_hack(0, true)
	t.check(not m.grace(), "and so does the first panel")

static func _timid(t: Node) -> void:
	# A chase at the start: a warning, slower than a sprint, and it gives up
	await t.fresh()
	var g: Game = t.g
	var m := g.monster
	var f := g.facility
	g.player.set_physics_process(false)
	m.threat_set = 0.0
	var start := f.cell_pos(f.exit_cell)
	g.player.global_position = start
	m.global_position = start + Vector3(0, 0, -Tuning.KILL_RANGE)
	m._told[g.player] = [9.0, 0.0]
	await t.until(func() -> bool: return m.state == Monster.S.CHASE, 3.0)
	var at := m.global_position
	await t.frames(80)
	t.check(g.player.alive and m.global_position.distance_to(at) < 0.01, "it screams at you for over a second before it does anything")
	t.check(await t.until(func() -> bool: return g.kill_clock >= 0.0, 1.0), "and then it means it")
	await t.fresh()
	m = g.monster
	f = g.facility
	g.player.set_physics_process(false)
	m.threat_set = 0.0
	m.chasing = 100.0
	t.check(m.chase_speed() < Tuning.SPRINT_SPEED - 1.0 and m.chase_speed() > Tuning.WALK_SPEED, "early on you can always outrun it, though not by walking")
	m.threat_set = 1.0
	t.check(m.chase_speed() > Tuning.SPRINT_SPEED, "late on you cannot")
	m.threat_set = 0.0
	m.state = Monster.S.CHASE
	m.prey = g.player
	m.last_seen = m.global_position + Vector3(0, 0, 3)
	await t.frames(2)
	t.check(m.state == Monster.S.WANDER and m.tired > 5.0, "it tires of a chase")
	m.global_position = g.player.global_position + Vector3(0, 0, -1.2)
	m.target = m.global_position
	await t.frames(60)
	t.check(g.player.alive and m.state != Monster.S.CHASE, "and then lets you be for a while")
	# Which tricks it knows
	m.tired = 0.0
	m.global_position = t._cell_at(g.player.global_position, 28.0)
	var knows: Array[Array] = []
	var d := f.blast_doors[0]
	f.set_blast_door(0, true)
	for v: float in [0.0, 0.5, 0.75]:
		m.threat_set = v
		m.state = Monster.S.WANDER
		m.stalk_rest = 0.0
		var stalks := m._start_stalk()
		m.state = Monster.S.INVESTIGATE
		m.global_position = f.cell_pos(d.cells[0])
		var turns := m.move_to(f.cell_pos(d.cells[1]), 0.0, 0.0) if f.route(m.global_position, f.cell_pos(d.cells[1])).size() == 2 else v < Tuning.THREAT_DOORS
		knows.append([stalks, turns])
		m.global_position = t._cell_at(g.player.global_position, 28.0)
	t.check(knows == [[false, true], [true, true], [true, false]], "it learns to stalk, and then to break doors down %s" % [knows])
	for v: float in [0.0, 1.0]:
		await t.fresh()
		m = g.monster
		m.threat_set = v
		var from := g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, -4)
		g.player.set_physics_process(false)
		g.player.global_position = from
		m.global_position = from + Vector3(0, 0, -4.8)
		m.state = Monster.S.CHASE
		m.prey = g.player
		m.last_seen = from
		m.chasing = 1.0
		m.leap_wait = 0.0
		m._try_pounce()
		t.check((m.leap >= 0.0) == (v == 1.0), "%s at threat %.0f" % ["it pounces" if v == 1.0 else "no pouncing", v])
	# Reach
	var reach: Array[float] = []
	for v: float in [0.0, 0.5, 1.0]:
		m.threat_set = v
		m.state = Monster.S.WANDER
		m.aggression = 0.0
		m._stood.clear()
		reach.append(m.echo_reach(g.player))
	t.check(reach[0] < reach[1] and reach[1] < reach[2] and reach[0] <= 3.0, "its echo finds you from further and further off %s" % [reach])

## Each time it gets worse it is heard once, after the panel itself, and never said.
static func _lessons(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	g.monster.set_physics_process(false)
	g.player.set_physics_process(false)
	g.monster.threat_set = -1.0
	g.message = ""
	var levels: Array[int] = []
	for p in g.facility.panels.slice(1):
		g.cues.rest = 0.0
		var before := g.learned
		g.report_hack(p.index, true)
		t.check(g.cues.rest > 0.0, "the panel is heard first")
		await t.frames(3)
		t.check(g.learned == before, "and the entity waits for it")
		g.cues.rest = 0.0
		await t.frames(3)
		if g.learned > before:
			levels.append(g.learned)
			t.check(["far_screech1", "far_screech2", "far_screech3"].any(func(id: String) -> bool: return t._playing(id)), "then it screeches")
	t.check(not levels.is_empty() and levels[-1] == 3, "up to everything it can learn %s" % [levels])
	t.check(g.message == "", "and nobody says a word about it")

static func _escape(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var m := g.monster
	var p := g.player
	m.threat_set = -1.0
	p.stamina = 0.0
	p.winded = true
	m.state = Monster.S.CHASE
	m.rage = 10.0
	for panel in g.facility.panels:
		g.report_hack(panel.index, true)
	g.end_hush()
	var at := m.global_position
	t.check(m.state == Monster.S.STUN and absf(m.timer - Tuning.ESCAPE_STUN) < 0.1, "the last panel stuns it, whatever it was doing")
	Input.action_press("forward")
	Input.action_press("sprint")
	await t.frames(60 * 3)
	t.check(m.state == Monster.S.STUN and m.global_position.distance_to(at) < 0.01, "for a few seconds")
	var least := 1.0
	for i in 60 * 6:
		await t.frames(1)
		least = minf(least, p.stamina)
	Input.action_release("forward")
	Input.action_release("sprint")
	t.check(least > 0.9 and not p.winded, "adrenaline: you never tire")
	t.check(m.state in [Monster.S.HAVOC, Monster.S.FRENZY, Monster.S.CHASE, Monster.S.INVESTIGATE, Monster.S.SEARCH] and m.rage == 0.0, "then it runs wild")
	m.set_physics_process(false)
	m.global_position = g.facility.cell_pos(g.facility.lair)
	m.state = Monster.S.HAVOC
	await t.get_tree().create_timer(3.5).timeout
	var sight: float = g.fear.material.get_shader_parameter("dread")
	t.check(g.rush == 1.0 and g.dread == 0.0 and g.fear.visible and is_equal_approx(sight, Tuning.ADRENALINE_SIGHT) and sight < 0.5, "a touch of tunnel vision, without fear")
	g.start()
	await t.frames(3)
	t.check(g.rush == 0.0 and not g.fear.visible, "gone in the next run")
	# While it is killing somebody, or already stunned
	await t.fresh()
	m = g.monster
	p = g.player
	p.set_physics_process(false)
	m.state = Monster.S.KILL
	m.timer = 0.5
	m.start_escape()
	g.escaping = true
	t.check(m.state == Monster.S.KILL, "a kill is not interrupted")
	t.check(await t.until(func() -> bool: return m.state == Monster.S.STUN, 1.0) and m.timer > Tuning.ESCAPE_STUN - 0.2, "but it is stunned straight after")
	m.timer = 1.0
	m.start_escape()
	t.check(m.timer == Tuning.ESCAPE_STUN, "stunned already: for the full time")
	m.timer = 9.0
	m.start_escape()
	t.check(m.timer == 9.0, "and never for less")
