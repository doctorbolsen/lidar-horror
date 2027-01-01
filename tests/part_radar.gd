extends RefCounted
## The radar in your hands: what it is pointed at, how far, which way it is going, and that
## none of it is marked in the world.

static func look(r: Radar, secs: float, each := Callable()) -> void:
	r.battery = 1.0
	for i in int(secs * 60):
		if each.is_valid():
			each.call()
		r.tick(1.0 / 60.0, true)

static func run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var p := g.player
	var r := p.radar
	var m := g.monster
	m.set_physics_process(false)
	p.set_physics_process(false)
	for n: Node in t.get_tree().get_nodes_in_group("radar_contact"):
		if n != m:
			n.remove_from_group("radar_contact")
	var at := func(degrees: float, metres: float) -> Vector3: return p.global_transform * (Vector3.FORWARD.rotated(Vector3.UP, -deg_to_rad(degrees)) * metres)
	var pulses := func() -> Array: return r.echoes.filter(func(e: Dictionary) -> bool: return e.kind == Radar.PULSE)
	# The cone
	var right := true
	var half := Tuning.RADAR_CONE / 2
	for yaw: float in [0.0, 2.0]:
		p.rotation.y = yaw
		for a: float in [-180.0, -90.0, -half - 3, -half + 3, 0.0, half - 3, half + 3, 90.0]:
			r.echoes.clear()
			m.global_position = at.call(a, 15.0)
			look(r, 2.0)
			right = right and pulses.call().is_empty() == (absf(a) > half)
	t.check(right, "it finds what is in front of you, and nothing else, whichever way you face")
	r.echoes.clear()
	m.global_position = at.call(0.0, Tuning.RADAR_RANGE + 1.0)
	look(r, 2.0)
	t.check(pulses.call().is_empty(), "nor anything out of range")
	# Where
	m.global_position = at.call(20.0, 18.0)
	look(r, 1.0)
	var e: Dictionary = pulses.call()[-1]
	t.check(absf(r.distance(e) - 18.0) < 0.8 and absf(rad_to_deg(r.bearing(e.pos)) - 20.0) < 3.0, "distance and bearing are right (%.1f m, %.0f degrees)" % [r.distance(e), rad_to_deg(r.bearing(e.pos))])
	t.check(r.contacts.is_empty(), "and nothing is marked in the world")
	# Still, coming and going
	var still: Dictionary = {}
	var got := {}
	for speed: float in [0.0, 2.0, -2.0]:
		r.echoes.clear()
		r._met.clear()
		m.global_position = at.call(5.0, 16.0)
		var step: Vector3 = (p.global_position - m.global_position).normalized() * speed / 60.0
		look(r, 2.5, func() -> void: m.global_position += step)
		got[speed] = r.nearest
	still = got[0.0]
	t.check(still.strength == Tuning.RADAR_STILL and got[2.0].strength > 0.95 and got[-2.0].strength > 0.95, "what moves comes back strong, what keeps still faint")
	t.check(Radar.tick_pitch(still.closing) == 1.0 and Radar.tick_pitch(got[2.0].closing) > 1.2 and Radar.tick_pitch(got[-2.0].closing) < 0.8, "higher when it comes, lower when it goes (%.2f, %.2f)" % [Radar.tick_pitch(got[2.0].closing), Radar.tick_pitch(got[-2.0].closing)])
	t.check(Radar.tick_gap(2.0) < 0.25 and Radar.tick_gap(10.0) < Radar.tick_gap(20.0) and Radar.tick_gap(30.0) > 0.8, "and faster the closer it is")
	# Waiting, it is no different from a machine
	var box := Machine.new()
	g.world.add_child(box)
	r.echoes.clear()
	r._met.clear()
	m.global_position = at.call(-20.0, 12.0)
	box.global_position = at.call(20.0, 12.0)
	look(r, 3.0)
	var kinds := {}
	for x: Dictionary in pulses.call():
		kinds["%d %.2f %.2f" % [x.kind, x.strength, x.closing]] = true
	t.check(pulses.call().size() > 4 and kinds.size() == 1, "waiting, it looks the same as a machine")
	box.free()
	# Panels hum now and then
	m.global_position = at.call(180.0, 30.0)
	var panel := g.facility.panels[0]
	panel.global_position = at.call(0.0, 9.0)
	var hits := 0
	for i in 200:
		r.echoes.clear()
		look(r, Tuning.RADAR_RAKE_TIME)
		hits += 1 if r.echoes.any(func(x: Dictionary) -> bool: return x.kind == Radar.PANEL and x.pos == panel.global_position) else 0
	t.check(hits > 8 and hits < 50 and r.contacts.is_empty(), "now and then it catches the hum of a panel, on the scope (%d of 200)" % hits)
	# Fooled
	r.echoes.clear()
	r.ping(at.call(10.0, 6.0))
	look(r, 1.0)
	t.check(pulses.call().size() >= 1, "a false echo shows while it lasts")
	look(r, Tuning.RADAR_GHOST_TIME)
	r.echoes.clear()
	look(r, 1.0)
	t.check(pulses.call().is_empty(), "and then does not")
	# Put down, and flat
	r.battery = 0.5
	r.tick(1.0, false)
	t.check(r.battery == 0.5 and not r._hum.playing and r.nearest.is_empty(), "let go, it is quiet and uses nothing")
	r.battery = 0.01
	for i in 120:
		r.tick(1.0 / 60.0, true)
	t.check(r.battery == 0.0 and not r.active, "a flat one finds nothing")
	# A teammate's mark is still one in the world
	r.mark(p.global_position + Vector3.FORWARD, 5.0, Color.BLUE, "Player 2")
	t.check(r.contacts.size() == 1, "the pinger still marks the world")
