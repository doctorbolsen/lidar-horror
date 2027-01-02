extends RefCounted
## From the last panel to the alarm: everything stops, and then starts again in order, on
## every level. Nobody can be caught in between, and nothing flashes.

static func run(t: Node) -> void:
	await t.fresh()
	for lv in Levels.ALL.size():
		await _through(t, lv)
	await _harmless(t)
	await _cut_short(t)
	t.g.level = Levels.MEDIUM

static func _all_down(g: Game) -> void:
	for p in g.facility.panels:
		g.report_hack(p.index, true)

static func _through(t: Node, lv: int) -> void:
	var g: Game = t.g
	g.level = lv
	await t.fresh()
	var f := g.facility
	var m := g.monster
	var p := g.player
	var id: String = ["easy", "medium", "hard", "complex"][lv]
	p.set_physics_process(false)
	m.threat_set = -1.0
	g.run_time = 200.0
	var wet := lv > 0
	# Started from a panel, as it will be
	for i in f.panels.size() - 1:
		g.report_hack(i, true)
	await t.frames(60 * 14)
	p.global_position = f.cell_pos(f.cell_of(f.panels[-1].global_position))
	m.global_position = t._cell_at(p.global_position, 32.0)
	m.state = Monster.S.CHASE
	t.check(g.raining == wet and not g.lifted() and f.strips.visible, "%s: one left, %s" % [id, "raining" if wet else "dry"])
	var rain: RainSound = g.world.find_children("*", "RainSound", true, false)[0] if not g.world.find_children("*", "RainSound", true, false).is_empty() else null
	for n in Sfx.get_children(): # the tests outrun the clock: the last level's may still be sounding
		n.free()
	var age := g.rain_age
	var clock := g.run_time
	var took := Time.get_ticks_usec()
	g.report_hack(f.panels.size() - 1, true)
	took = Time.get_ticks_usec() - took
	print("  the entity is %.0f m away" % p.global_position.distance_to(m.global_position))
	t.check(g.hush > 0.0 and g.lifted() and not g.escaping and not f.alarm and g.panels_left == 0, "%s: the last one starts the hush, not the alarm (%.1f ms)" % [id, took / 1000.0])
	var when := {} # what happened -> seconds into it
	var ons := {} # lamp -> how many times it came on
	var was := {}
	var order: Array[float] = []
	var caught := false
	var last_hush := g.hush
	var falls := true
	for i in 60 * 13:
		await t.frames(1)
		var at := g.run_time - clock
		falls = falls and g.hush <= last_hush
		last_hush = g.hush
		if not g.escaping and m.state != Monster.S.STUN and not when.has("up"):
			when["up"] = [at, Monster.S.keys()[m.state]]
		if g.kill_clock >= 0.0 and not when.has("caught"):
			when["caught"] = at
		caught = caught or (not g.escaping and m.state != Monster.S.STUN)
		for n: Node3D in f.beacons.get_children():
			var lit := n.is_visible_in_tree()
			if lit and not was.get(n, false):
				ons[n] = ons.get(n, 0) + 1
				if not g.escaping:
					order.append(p.global_position.distance_to((n.get_child(0) as Node3D).global_position if n.get_child_count() else n.global_position))
			was[n] = lit
		var quiet_now: bool = f.speakers.all(func(s: Speaker) -> bool: return not s.player.playing)
		if at < 4.9 and (f.lights_on or not quiet_now or f.strips.visible):
			when["broken"] = at
		for what: Array in [
			["still", g.room_tone.volume_db < -60.0 and (not wet or (rain and rain.level == 0.0 and f.deluge.water == 0.0))],
			["scream", Sfx.get_children().any(func(n: Node) -> bool: return n is AudioStreamPlayer and n.stream == Sfx.stream("far_screech1") and is_equal_approx(n.pitch_scale, 0.86))], ["lamps", f.lights_on], ["hatch", f.hatch_wheel.rotation.z > 0.01],
			["alarm", g.escaping], ["sirens", not quiet_now], ["marker", g.rush > 0.0],
			["rain", g.escaping and wet and rain and rain.level > 0.9 and f.deluge.water == 1.0], ["havoc", g.escaping and m.state != Monster.S.STUN]]:
			if what[1] and not when.has(what[0]):
				when[what[0]] = at
	print("  ", when, "  lamps before the alarm: ", order.size())
	t.check(not when.has("broken") and when.get("still", 9.0) < 2.2, "%s: dark, and soon without a sound" % id)
	t.check(absf(when.get("scream", 0.0) - Tuning.HUSH_SCREAM) < 0.1, "%s: it calls in the dark" % id)
	t.check(absf(when.get("lamps", 0.0) - Tuning.HUSH_DARK) < 0.1 and absf(when.get("hatch", 0.0) - Tuning.HUSH_HATCH) < 0.15, "%s: lamps, then the hatch" % id)
	t.check(absf(when.get("alarm", 0.0) - Tuning.HUSH_TIME) < 0.1 and when.sirens == when.alarm and when.marker >= when.alarm and g.hush == 0.0 and falls, "%s: then the alarm, and adrenaline with it" % id)
	t.check(wet == when.has("rain") and (not wet or when.rain < when.alarm + 1.2) and g.raining == wet, "%s: %s" % [id, "the water comes back with it, hard" if wet else "no water"])
	t.check(absf(g.rain_age - age - (g.run_time - clock if wet else 0.0)) < 0.05, "%s: the puddles' clock never stops" % id)
	t.check(not caught and when.get("caught", 99.0) > when.alarm + Tuning.ESCAPE_STUN and when.get("havoc", 99.0) >= when.alarm + Tuning.ESCAPE_STUN - 0.1, "%s: it is down until the alarm, and %.1f s more" % [id, when.get("havoc", 99.0) - when.alarm])
	t.check(ons.size() == f.beacons.get_child_count() and ons.values().all(func(n: int) -> bool: return n == 1), "%s: every lamp comes on, and only once" % id)
	var far := order.slice(-10)
	var near := order.slice(0, 10)
	t.check(order.size() > 30 and near.reduce(func(a: float, b: float) -> float: return a + b) < far.reduce(func(a: float, b: float) -> float: return a + b), "%s: the near ones first (%d)" % [id, order.size()])
	t.check(f.strips.visible and f.boards.all(func(b: SecurityBoard) -> bool: return b.powered) and g.room_tone.volume_db > -20.0, "%s: and the rest of the power is back" % id)
	# The swell of the red, as fast as it ever gets: turning points in ten seconds
	f.alarm_for = Tuning.ALARM_BUILD
	var tops := 0
	var a := 0.0
	var b := 0.0
	for i in 600:
		await t.get_tree().process_frame
		var e := f.fills[0].light_energy
		tops += 1 if b > a and b > e else 0
		a = b
		b = e
	t.check(tops > 0 and tops <= 10, "%s: the red swells %d times in ten seconds at its fastest" % [id, tops])
	t.check(f.speakers[0].player.pitch_scale > 1.05, "%s: and the sirens have climbed" % id)

static func _harmless(t: Node) -> void:
	var g: Game = t.g
	g.level = Levels.HARD
	await t.fresh()
	var m := g.monster
	var p := g.player
	p.set_physics_process(false)
	# Right on top of you as it falls
	m.global_position = p.global_position + Vector3(0, 0, -1.0)
	_all_down(g)
	m.hear(p.global_position, 60.0, true)
	g._scanned(p.global_position, 500)
	g.use_flash()
	g.open_board(g.facility.boards[0])
	g.request_speaker(0, true)
	await t.frames(60 * 7)
	t.check(p.alive and g.kill_clock < 0.0 and m.state == Monster.S.STUN and g.hush > 0.0, "next to you, it can do nothing")
	t.check(g.overload_left == 0.0 and not g.board.visible and not g.facility.speakers[0].on, "and nothing else has power")
	# It had been busy with something
	m.state = Monster.S.SEARCH
	await t.frames(3)
	t.check(m.state == Monster.S.STUN, "whatever it was doing")
	p.set_physics_process(true)
	var from := p.global_position
	p.look_at(from + Vector3(0, 0, -1))
	m.global_position = g.facility.cell_pos(g.facility.lair)
	Input.action_press("forward")
	await t.frames(20)
	Input.action_release("forward")
	t.check(p.global_position.distance_to(from) > 0.3, "you can walk")

static func _cut_short(t: Node) -> void:
	var g: Game = t.g
	await t.fresh()
	_all_down(g)
	await t.frames(20)
	# The host's alarm gets here before our own count is done
	g._alarm()
	g._alarm()
	t.check(g.escaping and g.hush == 0.0 and g.facility._roll.is_empty() and g.facility._swung and g.facility.beacons.get_children().all(func(n: Node3D) -> bool: return n.visible), "an early alarm skips what is left")
	await t.fresh()
	_all_down(g)
	await t.frames(20)
	await t.fresh()
	await t.frames(3)
	t.check(g.hush == 0.0 and not g.lifted() and not g.facility.dark and g.facility.strips.visible, "and the next run knows nothing of it")
