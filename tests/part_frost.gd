extends RefCounted
## The coolant bay bursts: the gas, what it does to tools, and how to undo it.

static func run(t: Node) -> void:
	var ok := true
	var sizes := []
	for i in 6: # it reaches something on every map, the same however often you ask
		await t.fresh()
		var z := Frost.reach(t.g.facility)
		sizes.append(z.size())
		var bay: Array = z.keys().filter(func(c: Vector2i) -> bool: return z[c] == 0)
		if z.size() < bay.size() + 4 or z != Frost.reach(t.g.facility) or z.has(t.g.facility.exit_cell) or Frost.vats(t.g.facility).size() < 4:
			ok = false
	print("  cold cells: ", sizes)
	t.check(ok, "six maps: vats to burst, and rooms around them to freeze")
	var g: Game = t.g
	var f := g.facility
	var p := g.player
	var m := g.monster
	var heard := []
	NoiseBus.noise_made.connect(func(_p: Vector3, r: float, _b: bool) -> void: heard.append(r))
	m.set_physics_process(false)
	var all := Frost.vats(f)
	var vat := all[1].position
	var bay := f.cell_pos(f.cell_of(vat + Vector3(1, 0, 1)))
	m.global_position = bay
	p.global_position = f.cell_pos(f.exit_cell)
	t.check(not g.is_cold(bay), "the bay is harmless until then")
	g.burst_coolant()
	t.check(g.frozen and Frost.vats(f).size() == all.size(), "a vat bursts, and its wreck stands there")
	t.check(not is_instance_valid(all[1]), "the old one is gone")
	t.check(m.docile == Tuning.DOCILE_TIME and heard.has(Tuning.NOISE_BURST), "the entity is chilled, and it was heard")
	var kept := g.cold
	g.burst_coolant()
	t.check(g.cold == kept, "only once")
	var last: int = g.cold.zone.values().max() # it may be hemmed in before it gets as far as it can
	var edge: Vector2i = g.cold.zone.find_key(last)
	await t.frames(5)
	t.check(g.is_cold(bay) and not g.is_cold(f.cell_pos(edge)), "the gas starts in the bay")
	await t.frames(60 * 6)
	t.check(g.is_cold(f.cell_pos(edge)) and not g.is_cold(p.global_position), "and rolls out as far as it goes")
	# A tool in your hands freezes
	p.global_position = bay
	await t.frames(int(60 * (Tuning.FREEZE_TIME + 0.3)))
	t.check(p.frost(Player.Tool.LIDAR) == 1.0 and p.frost(Player.Tool.RADAR) == 0.0, "the tool you hold freezes, the others do not")
	p.lidar.charge = 0.0
	Input.action_press("crank")
	await t.frames(60)
	Input.action_release("crank")
	t.check(absf(p.lidar.charge - Tuning.FROZEN_SPEED / Tuning.LIDAR_CRANK_TIME) < 0.02, "cranking it is slow (%.2f in a second)" % p.lidar.charge)
	# Hitting it, half-way, then to the end
	p.global_position = f.cell_pos(f.exit_cell)
	heard.clear()
	Input.action_press("smack")
	await t.frames(120)
	Input.action_release("smack")
	var half := p.smacking
	await t.frames(60)
	t.check(absf(half - 0.4) < 0.02 and p.smacking < half and p.smacking > half - 0.12, "stop hitting it and a little is lost")
	t.check(heard.count(Tuning.NOISE_SMACK) >= 4, "every blow is heard (%d)" % heard.count(Tuning.NOISE_SMACK))
	Input.action_press("smack")
	await t.frames(int(60 * 3.6))
	Input.action_release("smack")
	t.check(p.frost(Player.Tool.LIDAR) == 0.0 and p.smacking == 0.0, "five seconds of it free the tool")
	# Or wait. The radar turns slowly meanwhile
	p.global_position = bay
	p.select(Player.Tool.RADAR)
	await t.frames(int(60 * (Tuning.TOOL_SWAP_TIME + Tuning.FREEZE_TIME + 0.3)))
	p.radar.rake = 0.0
	Input.action_press("use_tool")
	await t.frames(60)
	t.check(absf(p.radar.rake - Tuning.FROZEN_SPEED / Tuning.RADAR_RAKE_TIME) < 0.05, "a frozen radar rakes slowly")
	Input.action_release("use_tool")
	p.global_position = f.cell_pos(f.exit_cell)
	await t.frames(60 * 28)
	t.check(p.frost(Player.Tool.RADAR) == 1.0, "28 seconds out of the cold are not enough")
	await t.frames(60 * 3)
	t.check(p.frost(Player.Tool.RADAR) == 0.0, "thirty are")
	# Freed in the gas, it freezes again
	p.global_position = bay
	await t.frames(170)
	Input.action_press("smack")
	await t.frames(60 * 5 + 5)
	Input.action_release("smack")
	var free := p.frost(Player.Tool.RADAR)
	await t.frames(170)
	t.check(free < 0.2 and p.frost(Player.Tool.RADAR) == 1.0, "beaten free in the gas, it freezes over again")
	# The haze lets the lidar through
	p.lidar.load_dots(PackedVector3Array())
	p.look_at(Vector3(vat.x, 0, vat.z))
	for i in 600:
		p.lidar._fire()
	t.check(g.cold.clouds.is_empty() and p.lidar.count > 500, "lidar works in what is left of it (%d of 600)" % p.lidar.count)
	# During the escape as well, and gone in the next run
	await t.fresh()
	t.check(not g.frozen and g.cold == null and p != g.player and g.player.frost(0) == 0.0, "a new run is warm")
	g.monster.set_physics_process(false)
	for panel in g.facility.panels:
		g.report_hack(panel.index, true)
	g.end_hush()
	g.monster.global_position = g.facility.cell_pos(g.facility.exit_cell)
	g.burst_coolant()
	t.check(g.escaping and g.frozen and g.monster.docile == 0.0, "it can burst during the escape; far away it chills nobody")
	await t.frames(30)
