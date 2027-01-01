## The sound of the sprinklers: it fades in and settles, lies over the world without
## touching a slider, and is gone when the run is.
static func run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	g.monster.set_physics_process(false)
	g.player.set_physics_process(false)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	var r := _add(g)
	var world := AudioServer.get_bus_index("World")
	var own := AudioServer.get_bus_index(Sfx.RAIN)
	var heard := func() -> float: return AudioServer.get_bus_volume_db(own)
	t.check(AudioServer.get_bus_send(own) == &"facility", "it answers to the facility's slider")
	for id: String in ["rain_wash", "rain_floor", "rain_drip"]:
		var s: AudioStreamWAV = Sfx.stream(id, true)
		t.check(s.loop_end == roundi(s.get_length() * s.mix_rate) and s.mix_rate == 22050 and s.loop_end % 22050 == 0, "%s goes round after a whole number of seconds (%d)" % [id, s.loop_end / 22050])
	await t.frames(30)
	t.check(not r._wash.playing and Sfx.masked() == 0.0 and heard.call() < -60.0, "before they come on there is nothing")
	# Coming on
	g.raining = true
	var last := -100.0
	var step := 0.0
	var rising := true
	for i in 60 * 10:
		await t.get_tree().process_frame
		var now: float = db_to_linear(heard.call())
		if last >= 0.0:
			step = maxf(step, absf(now - last))
			rising = rising and now >= last - 0.0001
		last = now
		if i == 60:
			t.check(heard.call() < -20.0, "a second in there is hardly any (%.1f dB)" % heard.call())
	t.check(rising and step < 0.01 and heard.call() > -0.1, "the pipes fill slowly, and without a step")
	t.check(absf(Sfx.masked() - RainSound.MASK) < 0.01 and AudioServer.is_bus_effect_enabled(world, 0), "the rest of the world is quieter by %.1f dB" % -Sfx.masked())
	t.check(AudioServer.get_bus_volume_db(world) == 0.0 and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("entity@")) == linear_to_db(Settings.volumes.entity) and AudioServer.get_bus_volume_db(AudioServer.get_bus_index("facility")) == linear_to_db(Settings.volumes.facility), "and nobody's sliders have moved")
	t.check(Sfx.bus("jumpscare") == "entity" and AudioServer.get_bus_send(AudioServer.get_bus_index("entity")) == &"Master" and AudioServer.get_bus_send(AudioServer.get_bus_index("tools")) == &"Master", "what is in your ears or your hands is not")
	g.rain_age = 200.0
	await t.frames(3)
	t.check(absf(heard.call() - RainSound.SETTLED) < 0.1, "later it settles (%.1f dB)" % heard.call())
	# Drips near by, and never more than a few
	g.player.global_position = g.facility.cell_pos(g.facility.exit_cell + Vector2i(0, -2))
	var near := 0
	for i in 400:
		await t.get_tree().process_frame
		var playing := r._drips.filter(func(d: AudioStreamPlayer3D) -> bool: return d.playing and d.volume_db > -40.0)
		near = maxi(near, playing.size())
		for d: AudioStreamPlayer3D in playing:
			if d.global_position.distance_to(g.player.global_position) > RainSound.DRIP_FAR + 2.0:
				near = 99
	t.check(near > 0 and near <= RainSound.DRIPS and r.get_child_count() == 2 + RainSound.DRIPS, "a few heads drip near by (%d)" % near)
	# At a lock, and in its claws
	g.player.busy = true
	await t.frames(40)
	t.check(absf(heard.call() - RainSound.SETTLED - RainSound.BUSY) < 0.1, "it makes room while you listen to a lock")
	g.player.busy = false
	await t.frames(40)
	t.check(absf(heard.call() - RainSound.SETTLED) < 0.1, "and comes back")
	var lair := g.monster.global_position
	g.monster.state = Monster.S.CHASE
	g.monster.global_position = g.player.global_position + Vector3(0, 0, -8)
	await t.frames(40)
	t.check(absf(heard.call() - RainSound.SETTLED - RainSound.HUNTED) < 0.1, "you can hear it coming after you")
	g.monster.state = Monster.S.WANDER
	g.monster.global_position = lair
	await t.frames(40)
	g.kill_clock = 0.0
	for i in 12:
		r._process(1.0 / 60.0)
	t.check(heard.call() < RainSound.SETTLED + RainSound.KILLED + 0.1, "when it has you there is little of it left")
	g.kill_clock = -1.0
	# The echo test chamber
	var quiet: Array = g.facility.cells.filter(func(c: Vector2i) -> bool: return g.facility.kind_at(c) == Facility.Kind.ANECHOIC)
	g.player.global_position = g.facility.cell_pos(quiet[0])
	await t.frames(80)
	t.check(heard.call() < -60.0 and AudioServer.get_bus_volume_db(world) < -60.0, "in the echo test chamber it is gone, with the rest of the world")
	g.player.global_position = g.facility.cell_pos(g.facility.exit_cell)
	await t.frames(120)
	t.check(absf(heard.call() - RainSound.SETTLED) < 0.2 and AudioServer.get_bus_volume_db(world) > -1.0, "and back outside that")
	# Out through the hatch
	g.player.global_position = Vector3(g.facility.cell_pos(g.facility.exit_cell).x, 0, Facility.GH * Facility.CELL + RainSound.OUTSIDE / 2)
	t.check(absf(r.wanted() - 0.5) < 0.15, "it is left behind on the way out (%.2f)" % r.wanted())
	g.player.global_position = g.facility.cell_pos(g.facility.exit_cell)
	# A run that ends
	g.state = Game.State.DEAD
	await t.frames(150)
	t.check(not r._wash.playing and not r._floor.playing and Sfx.masked() == 0.0 and not AudioServer.is_bus_effect_enabled(world, 0), "it dies away when the run is over")
	# And one that is broken off, all at once
	for way: String in ["restart", "menu"]:
		g.state = Game.State.PLAY
		g.raining = true
		g.rain_age = 200.0
		if not is_instance_valid(r) or not r.is_inside_tree():
			r = _add(g)
		await t.frames(150)
		t.check(r._wash.playing and Sfx.masked() < -3.0, "raining again")
		if way == "restart":
			await t.fresh()
		else:
			g.to_menu()
		t.check(Sfx.masked() == 0.0 and heard.call() < -60.0 and not AudioServer.is_bus_effect_enabled(world, 0), "nothing of it is left after a %s" % way)
	g.raining = false
	g.rain_age = 0.0

## The one in the world, or one of our own if nothing has put it there.
static func _add(g: Game) -> RainSound:
	for n in g.world.get_children():
		if n is RainSound:
			return n
	var r := RainSound.new()
	r.game = g
	g.world.add_child(r)
	return r
