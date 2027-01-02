extends RefCounted
## On edge: what the sprinklers do to the entity; and the inkling its rounds lean towards.

static func run(t: Node) -> void:
	await _rain(t)
	await _inkling(t)

static func _rain(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var f := g.facility
	var m := g.monster
	var p := g.player
	p.set_physics_process(false)
	g.unseen = true
	var dry := m.hearing()
	var far := m.global_position
	for c in f.cells:
		if f.path_distance(f.cell_pos(c), p.global_position) > 20.0 and not f.dead_air(f.cell_pos(c)) and not f.in_puddle(f.cell_pos(c)):
			far = f.cell_pos(c)
			break
	m.global_position = far
	m.target = far
	m.tired = 0.0
	m.aggression = 0.0
	await t.frames(5)
	t.check(m.aggression < Tuning.MENACE_AGGRESSION + 0.01, "dry, it calms down to %.2f" % m.aggression)
	g.raining = true
	await t.frames(60 * 3)
	t.check(m.aggression >= Tuning.RAIN_AGGRESSION, "with the sprinklers on it is on edge all the time (%.2f)" % m.aggression)
	t.check(Tuning.RAIN_AGGRESSION > Tuning.MENACE_AGGRESSION + 0.1 and Tuning.RAIN_AGGRESSION < Tuning.ANGER_TOP.y - 0.1, "less than a chase or a rage makes it, and more than it was")
	m.aggression = 1.0
	m._give_up()
	await t.frames(3)
	t.check(m.aggression >= Tuning.RAIN_AGGRESSION, "even when it has given up on you")
	t.check(absf(m.hearing() - dry * Tuning.RAIN_HEARING) < 0.001, "and the water drowns some of what it hears")
	m.chill(20.0)
	await t.frames(60)
	t.check(m.state == Monster.S.DOCILE and m.aggression == 0.0, "but the cold still takes all of that out of it")
	m.docile = 0.0
	g.escaping = true
	t.check(m.calmest() < Tuning.RAIN_AGGRESSION, "and the escape is as it was")
	g.escaping = false
	# It wades about, but one splash at a time
	m.set_physics_process(false)
	var at := m.global_position
	f.puddles.append(Vector3(at.x, at.z, 3.0))
	m.state = Monster.S.WANDER
	var heard := {false: 0, true: 0}
	for wet: bool in [false, true]:
		g.raining = wet
		for i in 20: # ten steps a second, for two seconds
			var before := _splashes(m)
			m._stomp()
			heard[wet] += 1 if _splashes(m) > before else 0
			g.run_time += 0.1
	t.check(heard[false] == 20 and heard[true] in [1, 2], "its feet splash in a puddle, but not at every step once there is water everywhere (%s)" % [heard])
	g.raining = false
	g.unseen = false

static func _splashes(m: Monster) -> int:
	return m.get_children().filter(func(n: Node) -> bool: return n is AudioStreamPlayer3D and n.stream == Sfx.stream("splash")).size()

static func _inkling(t: Node) -> void:
	var g: Game = t.g
	g.level = Levels.HARD
	await t.fresh()
	var m := g.monster
	var f := g.facility
	m.set_physics_process(false)
	g.player.set_physics_process(false)
	m.woken = true
	m.state = Monster.S.WANDER
	m.threat_set = 0.5
	var at := g.player.global_position
	var apart := {}
	var furthest := 0.0
	for i in 60:
		m._think_where()
		apart[m.inkling] = true
		furthest = maxf(furthest, maxf(absf(m.inkling.x - at.x), absf(m.inkling.z - at.z)))
	# Sixty guesses come by most of the cells around, however many of those this building has
	var r := roundi(Tuning.INKLING_ASTRAY / g.rules.scent)
	var c := f.cell_of(at)
	var near := f.cells.filter(func(o: Vector2i) -> bool: return absi(o.x - c.x) <= r and absi(o.y - c.y) <= r).size()
	t.check(near > 4 and apart.size() > near * 0.7 and furthest > 7.0 and furthest <= (Tuning.INKLING_ASTRAY / g.rules.scent + 1.0) * Facility.CELL, "it only has an idea of which part of the building you are in (%d guesses in %d cells, up to %.0f m off)" % [apart.size(), near, furthest])
	# Where its rounds take it from the same place, with an idea and without
	var mean := {}
	for lean: bool in [false, true]:
		seed(5)
		mean[lean] = 0.0
		for i in 40:
			m.searched.clear()
			m._at_panel = i % 2 == 0
			m.inkling = at if lean else Vector3.INF
			m._patrol()
			mean[lean] += f.path_distance(m.target, at) / 40.0
	t.check(mean[true] < mean[false] - 4.0, "its rounds lean that way: %.0f m from you instead of %.0f" % [mean[true], mean[false]])
	g.unseen = true
	m._think_where()
	t.check(m.inkling == Vector3.INF, "but it has no idea of somebody it is not meant to find")
	g.unseen = false
	m.threat_set = -1.0
	m.woken = false
	m._think_where()
	t.check(m.grace() and m.inkling == Vector3.INF, "nor at the start, while it keeps away")
	g.level = Levels.MEDIUM
	await t.fresh()
	m = g.monster
	m._think_where()
	t.check(m.inkling == Vector3.INF, "only on hard")
