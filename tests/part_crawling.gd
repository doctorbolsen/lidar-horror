extends RefCounted
## Being in the maintenance tunnels: the climb, crawling and its noise, no tools, the water,
## drowning alone and with others, and what becomes of whatever is left down there.
const Sample := preload("res://tests/part_sample.gd")
const Help := preload("res://tests/clone_help.gd")
const DT := 1.0 / 60.0

static func run(t) -> void:
	await t.fresh()
	await _climbing(t)
	await _interrupted(t)
	await _along(t)
	await _no_tools(t)
	await _water(t)
	await _drowning(t)
	await _second_life(t)
	await _mates(t)
	await _leaving_things(t)
	await _the_end(t)
	t.g.to_menu()

static func begin(t, ids := [1]) -> Game:
	var g: Game = t.g
	for a: String in ["forward", "back", "crouch", "breath", "use_tool", "crank", "sprint"]:
		Input.action_release(a)
	g.level = Levels.MEDIUM
	g._begin(9, PackedInt32Array(ids), false)
	g.tips.close()
	g.events.timer = 1e9
	g.monster.set_physics_process(false)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	for p: Player in g.players.values():
		if not p.local:
			p.set_physics_process(false)
	return g

## In the bore, a cell from the first ladder, looking along it.
static func put_in(g: Game, p: Player) -> void:
	var way := g.facility.crawl.path(g.facility.crawl.ladders[0].global_position, g.facility.crawl.ladders[1].global_position)
	p.global_position = way[1]
	p.net_pos = way[1]
	p.look_at(way[2])
	p._fold(true)

static func water(g: Game, share: float) -> void:
	g.raining = true
	g.dry = 0.0
	g.rain_age = Tuning.CRAWL_FILL * share
	g.facility.crawl.fill(g.rain_age)

static func _climbing(t) -> void:
	var g := begin(t)
	var p := g.player
	var w := g.facility.crawl
	Player.told_tools = false
	var tips := Settings.tips
	Settings.tips = true
	p.global_position = w.hatches[0].global_position + Vector3(0.2, 0, 1.3)
	p.look_at(w.hatches[0].global_position)
	await t.frames(3)
	t.check(Player.told_tools and g.message != "", "the first time at a lid, you are told once: " + g.message)
	g.message_left = 0.0
	Settings.tips = tips
	t.check(p.find_interactable() == w.hatches[0], "the lid can be reached: " + w.hatches[0].prompt())
	var heard := []
	var listen := func(at: Vector3, r: float, _b: bool) -> void: heard.append([at, r])
	NoiseBus.noise_made.connect(listen)
	t.press(KEY_E)
	t.check(p.climbing > 0.0 and p.find_interactable() == null, "E climbs in, and there is nothing else to press meanwhile")
	var lid := w.hatches[0].lid
	var widest := 0.0
	var darkest := 0.0
	var at_swap := 0.0
	var off := 0.0
	var clock := g.run_time
	var was := false
	while p.climbing > 0.0:
		await t.get_tree().physics_frame
		darkest = maxf(darkest, p.blind())
		widest = maxf(widest, lid.rotation.z)
		if p.crawling() != was:
			was = true
			at_swap = p.blind()
		var y := p.cam.global_position.y - (Crawlways.FLOOR if p.crawling() else 0.0)
		if y < 0.1 and not p.crawling() or y > Crawlways.HEIGHT - 0.1 and p.crawling():
			off = maxf(off, ((p.cam.global_position - w.hatches[0].global_position) * Vector3(1, 0, 1)).length())
	t.check(absf(g.run_time - clock - Tuning.CRAWL_TIME) < 0.1 and darkest == 1.0 and at_swap == 1.0, "%.1f s, and you change places in the dark" % Tuning.CRAWL_TIME)
	t.check(off < 0.3, "your eyes go down the shaft, not through the floor beside it (%.2f m off)" % off)
	t.check(widest > CrawlHatch.OPEN - 0.01, "the lid swings open for you")
	t.check(p.crawling() and w.bore.has(g.facility.cell_of(p.global_position)) and w.bore[g.facility.cell_of(p.global_position)].any(func(d: Vector2i) -> bool: return (-p.global_basis.z).dot(Vector3(d.x, 0, d.y)) > 0.99), "looking along the bore")
	t.check(heard.size() == 2 and heard[0][1] == Tuning.NOISE_HATCH and heard[0][0].y == 0.0 and heard[1][0].y == Crawlways.FLOOR, "the hatch is heard at both ends, where you are")
	NoiseBus.noise_made.disconnect(listen)
	await t.frames(20)
	t.check(absf(p.cam.position.y - 0.55) < 0.03 and p.shape.shape.height < 0.8, "eyes at %.2f m" % p.cam.position.y)
	t.check(p.find_interactable() == w.ladders[0], "and back: " + w.ladders[0].prompt())
	t.check(t.get_tree().get_nodes_in_group("interactable").all(func(n: Node3D) -> bool: return Crawlways.inside(n.global_position) == (n is CrawlHatch and n.below)), "nothing else is down there")
	for n: Node3D in [g.facility.panels[0], g.facility.boards[0], w.hatches[1]]:
		p.global_position = n.global_position * Vector3(1, 0, 1) + Vector3(0, Crawlways.FLOOR, 1.0)
		p.look_at(n.global_position * Vector3(1, 0, 1) + Vector3(0, Crawlways.FLOOR, 0))
		var found := p.find_interactable()
		t.check(found == null or found is CrawlHatch and found.below, "nothing overhead can be used")
	p.global_position = w.ladders[0].global_position
	p.climb(w.hatches[0])
	t.check(p.climbing == 0.0, "nor can the lid be climbed from below the ladder's floor")
	p.climb(w.ladders[0])
	await t.until(func() -> bool: return p.climbing <= 0.0, 3.0)
	await t.frames(30)
	t.check(not p.crawling() and p.global_position.y == 0.0 and absf(p.cam.position.y - 1.6) < 0.05 and p.shape.shape.height > 1.6, "up again, on your feet")

static func _interrupted(t) -> void:
	for late: bool in [false, true]:
		var g := begin(t)
		var p := g.player
		var w := g.facility.crawl
		p.global_position = w.hatches[0].global_position
		p.climb(w.hatches[0])
		await t.until(func() -> bool: return p.through() > (0.7 if late else 0.3), 2.0)
		g.monster.global_position = p.global_position + Vector3(0, 0, -1.2)
		g.god = true
		g.catch_player(p)
		t.check(p.climbing == 0.0 and g.kill_clock >= 0.0, "caught %s the hatch: the climb is over" % ("below" if late else "above"))
		await t.until(func() -> bool: return g.kill_clock < 0.0, 5.0)
		g.god = false
		t.check(p.crawling() == late and not p.busy and is_equal_approx(p.shape.shape.height, 0.75 if late else 1.7) and absf(p.cam.position.y - p.eyes()) < 0.05, "and let go, you are as you were")
		p.climb(w.ladders[0] if late else w.hatches[0])
		await t.frames(10)
		g.catch_player(p)
		t.check(g.state == Game.State.DEAD and p.climbing == 0.0, "for real, it ends the run")
		await t.frames(30)
		g = begin(t)
		t.check(g.player.climbing == 0.0 and not g.player.crawling() and g.player.air == 1.0, "and the next begins on its feet")
	var g := begin(t)
	g.player.global_position = g.facility.crawl.hatches[0].global_position
	g.player.climb(g.facility.crawl.hatches[0])
	await t.frames(10)
	g.set_paused(true)
	var left := g.player.climbing
	await t.frames(30)
	t.check(g.player.climbing == left, "the menu stops it half-way")
	g.set_paused(false)
	await t.frames(5)
	t.check(g.player.climbing < left, "and it goes on")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.to_menu()
	await t.frames(5)
	t.check(g.state == Game.State.MENU, "and leaving in the middle of it is fine")

static func _along(t) -> void:
	var g := begin(t)
	var p := g.player
	var w := g.facility.crawl
	var heard := []
	var listen := func(at: Vector3, r: float, _b: bool) -> void: heard.append([at, r])
	NoiseBus.noise_made.connect(listen)
	put_in(g, p)
	var from := p.global_position
	p.stamina = 1.0
	Input.action_press("forward")
	Input.action_press("sprint")
	var low := INF
	var high := 0.0
	var side := 0.0
	for i in 60:
		await t.frames(1)
		if i > 20:
			low = minf(low, p.cam.position.y)
			high = maxf(high, p.cam.position.y)
			side = maxf(side, absf(p.cam.position.x))
	Input.action_release("sprint")
	var gone := p.global_position.distance_to(from)
	t.check(gone > Tuning.CRAWL_SPEED * 0.8 and gone < Tuning.CRAWL_SPEED * 1.1 and p.stamina == 1.0, "no sprinting in here, nor tiring of it (%.1f m in a second)" % gone)
	t.check(high < 0.62 and high - low > 0.02 and side > 0.02, "the head dips and sways with every hand (%.2f to %.2f m)" % [low, high])
	t.check(heard.size() >= 2 and heard.size() <= 5 and heard.all(func(n: Array) -> bool: return n[1] == Tuning.NOISE_CRAWL and n[0].y == Crawlways.FLOOR), "%d hands, each heard from %d m" % [heard.size(), Tuning.NOISE_CRAWL])
	heard.clear()
	put_in(g, p)
	p.velocity = Vector3.ZERO
	from = p.global_position
	Input.action_press("crouch")
	await t.frames(90)
	t.check(heard.size() >= 2 and heard.all(func(n: Array) -> bool: return n[1] == Tuning.NOISE_CRAWL_QUIET) and absf(p.cam.position.y - 0.55) < 0.07, "easing along is quiet and no lower")
	t.check(p.global_position.distance_to(from) < Tuning.CRAWL_QUIET * 1.6, "and slow")
	Input.action_release("crouch")
	heard.clear()
	var turn := p.rotation.y
	p.rotation.y += PI / 2 # into the wall
	await t.frames(40)
	Input.action_release("forward")
	t.check(heard.any(func(n: Array) -> bool: return n[1] > Tuning.NOISE_CRAWL_QUIET and n[1] <= Tuning.NOISE_CRAWL_BUMP), "a shoulder against the wall is heard")
	p.rotation.y = turn
	# Looking about
	var mouse := InputEventMouseMotion.new()
	mouse.relative = Vector2(0, -9000)
	p._unhandled_input(mouse)
	var up := p.cam.rotation.x
	mouse.relative = Vector2(0, 9000)
	p._unhandled_input(mouse)
	t.check(is_equal_approx(up, Tuning.CRAWL_LOOK.y) and is_equal_approx(p.cam.rotation.x, -Tuning.CRAWL_LOOK.x), "there is no room to look straight up or down")
	# Holding your breath
	p.velocity = Vector3.ZERO
	await t.frames(20)
	Input.action_press("breath")
	await t.frames(10)
	t.check(p.holding, "you can hold your breath")
	Input.action_release("breath")
	await t.frames(5)
	# It is overhead, or in here with you
	g.monster.global_position = p.global_position * Vector3(1, 0, 1)
	g.heartbeat = 0.0
	await t.frames(20)
	t.check(g.heartbeat < 0.0 and g.dread == 0.0, "no heart beats for what is in the room overhead")
	g.monster.global_position = p.global_position + (-p.global_basis.z) * 4.0
	await t.frames(20)
	t.check(g.heartbeat > 0.0 and g.dread > 0.0, "but it does for what is in here")
	NoiseBus.noise_made.disconnect(listen)
	# A blast door overhead does not wait for somebody down here
	var door := g.facility.blast_doors.filter(func(d: BlastDoor) -> bool: return not d.closed and not d.broken)[0] as BlastDoor
	p.set_physics_process(false)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	p.global_position = door.global_position * Vector3(1, 0, 1) + Vector3.UP * Crawlways.FLOOR
	t.check(g.move_door(door.index, true), "a door overhead does not wait for you")

static func _no_tools(t) -> void:
	var g := begin(t)
	var p := g.player
	g.tracker_holder = 1
	put_in(g, p)
	p._ice[Player.Tool.LIDAR] = 1.0
	p.flash_charge = 1.0
	p.radar.battery = 0.5
	await t.frames(40)
	for k: Key in [KEY_2, KEY_3, KEY_4, KEY_Q]:
		t.press(k)
	t.check(p.tool == Player.Tool.LIDAR, "no other tool comes out")
	for a: String in ["use_tool", "crank", "smack"]:
		Input.action_press(a)
	var charge := p.lidar.charge
	await t.frames(60)
	t.check(p.lidar.count == 0 and p.lidar.charge <= charge and not p.firing and not p.cranking and p.smacking == 0.0, "nothing scans, cranks or beats the ice off")
	for tool in [Player.Tool.RADAR, Player.Tool.FLASH, Player.Tool.TRACKER]:
		p.tool = tool
		await t.frames(20)
	for a: String in ["use_tool", "crank", "smack"]:
		Input.action_release(a)
	t.check(p.radar.battery == 0.5 and p.flash_charge == 1.0 and g.overload_left == 0.0 and g.tracker_uses == Tuning.TRACKER_USES, "nor does the radar, the bypass or the tracker")
	t.check(not g.hud.gauges.tool_plate.visible and g.hud.gauges.body_plate.visible, "its plate is stowed, and yours stays")
	t.check(p.has_tracker(), "but it is still on you")
	await t.until(func() -> bool: return p.frost(Player.Tool.LIDAR) == 0.0, Tuning.THAW_TIME + 2.0)
	t.check(p.frost(Player.Tool.LIDAR) == 0.0, "and out of the cold, the ice melts")
	p.tool = Player.Tool.LIDAR
	p.global_position = g.facility.crawl.ladders[0].global_position
	p.climb(g.facility.crawl.ladders[0])
	await t.until(func() -> bool: return p.climbing <= 0.0, 3.0)
	await t.frames(40)
	Input.action_press("use_tool")
	await t.frames(30)
	Input.action_release("use_tool")
	t.check(p.lidar.count > 10 and g.hud.gauges.tool_plate.visible, "up again, it is back in your hands")
	# A docked lidar goes on without you
	g.request_dock(true)
	p.set_physics_process(false)
	p.global_position = g.facility.ranging.to_global(Vector3(0, 0, 2.2)) * Vector3(1, 0, 1)
	g.request_dock(true)
	p.set_physics_process(true)
	put_in(g, p)
	await t.frames(30)
	t.check(g.dock_holder == 1 and not p.has_lidar(), "a docked lidar stays docked")
	g.request_dock(false)
	t.check(g.dock_holder == 0 and p.tool == Player.Tool.LIDAR, "and comes back to you")

static func _water(t) -> void:
	var g := begin(t)
	var p := g.player
	var w := g.facility.crawl
	var heard := []
	var listen := func(_at: Vector3, r: float, _b: bool) -> void: heard.append(r)
	NoiseBus.noise_made.connect(listen)
	put_in(g, p)
	water(g, 0.3)
	Input.action_press("forward")
	await t.frames(60)
	t.check(heard.size() > 1 and heard[-1] > Tuning.NOISE_CRAWL * 1.3, "in water every hand is louder (%.0f m)" % heard[-1])
	put_in(g, p)
	water(g, 0.9)
	await t.frames(20)
	var from := p.global_position
	await t.frames(60)
	Input.action_release("forward")
	t.check(p.global_position.distance_to(from) < Tuning.CRAWL_SPEED * 0.75, "deep water slows you (%.1f m in a second)" % p.global_position.distance_to(from))
	t.check(p.cam.global_position.y > w.surface() - 0.12 and p.cam.position.y < Crawlways.HEIGHT - 0.05 and p.air == 1.0, "your face is at the roof, and you still have air")
	t.check(p.tight() > 0.7 and g.breathing.playing and g.fear.visible, "but you know that it will not last")
	t.check(p.strain() == 0.0, "nobody holds their breath for you")
	# The pipes run dry in the hush
	g.hush = 3.0
	g.monster.state = Monster.S.STUN
	var level := w.level
	await t.frames(60)
	t.check(absf(w.level - level) < 0.002, "in the hush the water stands still")
	g.hush = 0.0
	await t.frames(60)
	t.check(w.level > level + 0.003, "and goes on after it")
	# Full
	water(g, 1.0)
	await t.frames(5)
	t.check(p.under() and p.air < 1.0, "full: now there is none")
	t.check("E" not in w.hatches[0].prompt(), "no lid opens from above: " + w.hatches[0].prompt())
	await t.frames(60 * 6)
	t.check(absf(p.air - (1.0 - 6.1 / Tuning.CRAWL_AIR)) < 0.03 and g.hud.gauges.reading("breath") < 0.75, "%d s of it, on your own plate" % Tuning.CRAWL_AIR)
	t.check(g.fear.material.get_shader_parameter("dread") > 0.5 and g.heartbeat > 0.0 and not g.breathing.playing, "sight closes in, the heart races, and nobody breathes")
	Input.action_press("breath")
	await t.frames(5)
	t.check(not p.holding, "there is no breath to hold")
	Input.action_release("breath")
	heard.clear()
	p.air = 0.02
	p.global_position = w.ladders[0].global_position
	t.check(w.ladders[0].prompt().begins_with("["), "from below it opens")
	p.climb(w.ladders[0])
	await t.until(func() -> bool: return p.climbing <= 0.0, 3.0)
	t.check(g.state == Game.State.PLAY and p.alive and not p.crawling(), "at the last moment, a ladder saves you")
	t.check(heard.has(Tuning.NOISE_GASP), "gasping, out loud")
	await t.frames(int(60 * Tuning.CRAWL_AIR_BACK) + 10)
	t.check(p.air == 1.0, "and you get your breath back")
	w.hatches[0].interact(g)
	t.check(p.climbing == 0.0, "there is no way back in")
	NoiseBus.noise_made.disconnect(listen)

static func _drowning(t) -> void:
	var g := begin(t)
	var p := g.player
	g.god = true
	put_in(g, p)
	water(g, 1.0)
	p.air = 0.01
	await t.frames(60)
	t.check(p.alive and p.air == 1.0, "god mode: you breathe water")
	g.god = false
	p.air = 0.01
	var clock := [0.0]
	t.check(await t.until(func() -> bool:
		clock[0] += DT
		return not p.alive, 2.0), "with none left, you drown")
	t.check(g.kill_clock < 0.0 and g.drown_clock >= 0.0 and g.monster.state != Monster.S.KILL and g.state == Game.State.DEAD, "it has nothing to do with that, and the run is over")
	await t.frames(60)
	t.check(g.drowned() < 0.2 and p.cam.global_position.y < Crawlways.FLOOR + 1.0 and p.cam.global_position.y > Crawlways.FLOOR, "down you go")
	await t.frames(int(60 * Tuning.DROWN_TIME))
	t.check(g.drowned() == 1.0, "and it is dark")
	t.check(g.recap.clock >= 0.0 and g.record.ends[0].drowned and not g.recap.stats.any(func(s: Array) -> bool: return s[1] == "0 m"), "the map does not blame the entity")
	g.recap.clock = 60.0
	g.recap.flip()
	g.recap.age = 60.0
	await t.frames(5)
	t.check(g.recap.visible and g.recap.radius < 200.0, "and can be looked at")
	g = begin(t)
	t.check(g.drown_clock < 0.0 and g.drowned() == 0.0 and g.facility.crawl.level == 0.0 and g.player.air == 1.0, "the next run is dry")

static func _second_life(t) -> void:
	var g: Game = Sample.begin(t)
	g.player.set_physics_process(false)
	g.sample = Game.Sample.WAITING
	var p := g.player
	put_in(g, p)
	water(g, 1.0)
	g.monster.global_position = p.global_position + Vector3(0, 0, 3)
	g.tracker.queue_free()
	g.tracker = null
	g.tracker_holder = 1
	g.report_drowned()
	t.check(not p.alive and g.state == Game.State.PLAY, "with a copy waiting, drowning is not the end")
	t.check(await t.until(func() -> bool: return g.wake_clock >= 0.0, Tuning.DROWN_TIME + 1.0) and g.drown_clock < 0.0, "you come to in the tank")
	t.check(not Crawlways.inside(g.monster.global_position), "and it is not in the tunnels any more")
	t.check(g.tracker != null and g.tracker.global_position.y > -0.1 and _by_a_lid(g, g.tracker.global_position), "what you carried has come up by a hatch")
	var bodies := g.world.get_children().filter(func(n: Node) -> bool: return n is Player and n != p)
	t.check(bodies.size() == 1 and bodies[0].global_position.y == 0.0 and _by_a_lid(g, bodies[0].global_position), "and so has your old body")
	t.check(await t.until(func() -> bool: return p.alive, Tuning.WAKE_TIME + 1.0), "alive")
	p.set_physics_process(true)
	await t.frames(20)
	t.check(not p.crawling() and p.shape.shape.height > 1.6 and p.air == 1.0 and not p.busy and absf(p.cam.position.y - 1.6) < 0.1, "on your feet, with dry lungs")

static func _by_a_lid(g: Game, at: Vector3) -> bool:
	return g.facility.crawl.hatches.any(func(h: CrawlHatch) -> bool: return h.global_position.distance_to(at) < 1.6)

static func _mates(t) -> void:
	var g := begin(t, [1, 2, 3])
	var w := g.facility.crawl
	var a: Player = g.players[2]
	var b: Player = g.players[3]
	var p := g.player
	# How a teammate looks from outside
	a.set_physics_process(true)
	a.global_position = w.hatches[0].global_position
	a.net_pos = a.global_position
	a.set_hands(Thief.CLIMBING)
	t.check(a.climbing > 0.0, "a teammate climbs")
	await t.frames(30)
	t.check(a.body_mesh.position.y < -0.5 and a.thief.tool_shown == Thief.EMPTY, "down into the floor, with empty hands (%.1f m)" % a.body_mesh.position.y)
	a.net_pos = w.ladders[0].global_position
	var between := 0
	for i in 60:
		await t.frames(1)
		between += 1 if a.global_position.y < -0.01 and a.global_position.y > Crawlways.FLOOR + 0.01 else 0
	t.check(between == 0 and a.crawling(), "and is on the other side at once, not in the concrete")
	a.set_hands(0)
	await t.frames(40)
	t.check(a.climbing == 0.0 and absf(a.body_mesh.position.y) < 0.01 and absf(a.cam.position.y - a.eyes()) < 0.01, "on hands and knees")
	var way := w.path(w.ladders[0].global_position, w.ladders[1].global_position)
	a.net_yaw = atan2(way[0].x - way[1].x, way[0].z - way[1].z)
	var tall := 0.0
	var deep := 9.0
	for i in 90:
		a.net_pos = way[0].lerp(way[1], i / 90.0)
		await t.frames(1)
		for h: Array in a.thief._hulls:
			var c: CollisionShape3D = h[1]
			for v: Vector3 in (c.shape as ConvexPolygonShape3D).points:
				var y := (c.global_transform * v).y - Crawlways.FLOOR
				tall = maxf(tall, y)
				deep = minf(deep, y)
	t.check(a.thief.crawl == 1.0 and a.thief.moving > 0.8, "moving as they go")
	t.check(tall < Crawlways.HEIGHT and deep > -0.12, "and all of them fits in (%.2f to %.2f m)" % [deep, tall])
	t.check(a.hands() & Thief.CROUCHING == 0, "with nothing in the way of the network")
	p.climbing = 0.5
	t.check(p.hands() & Thief.CLIMBING != 0 and (p.hands() % Thief.HOLDING) / Thief.TOOL == p.tool, "which also knows that you climb, and your tool")
	p.climbing = 0.0
	a.set_physics_process(false)
	# Carrying somebody through
	b.alive = false
	g.carried = {1: 3}
	put_in(g, p)
	await t.frames(10)
	t.check(g.carried.get(1) == 3 and g.hud.gauges.load_plate.visible, "remains can be dragged through")
	# Somebody drowns with them
	put_in(g, a)
	g.carried = {2: 3}
	water(g, 0.5)
	g._drowned_wanted()
	t.check(p.alive, "nobody drowns in half-full tunnels, whatever they say")
	p.global_position = g.facility.cell_pos(g.facility.exit_cell)
	p._fold(false)
	water(g, 1.0)
	g.report_drowned()
	t.check(p.alive, "nor up here")
	g.watched = null
	g.drown_player(a)
	await t.frames(5)
	t.check(not a.alive and g.remains.has(2) and g.remains.has(3) and g.state == Game.State.PLAY, "a teammate drowns, and the run goes on")
	t.check(a.thief.hold == Thief.Hold.LYING and g.monster.body.kill < 0.0, "without the entity")
	for id: int in [2, 3]:
		t.check(g.remains[id].global_position.y > 0.0 and _by_a_lid(g, g.remains[id].global_position) and g.remains[id].can_go(), "what is left of %d has come up by a hatch" % id)
	p.set_physics_process(false)
	await t.face(g.remains[2], g.remains[2].global_position * Vector3(1, 0, 1) + Vector3(0, 0, 0.7))
	g.request_remains(2)
	t.check(g.carried.get(1) == 2, "and can be carried to the tank")
	g.player.global_position = Help.at_control(g)
	g.request_clone()
	g.tank_left = 0.02
	await t.frames(6)
	t.check(a.alive and not a.crawling() and a.air == 1.0 and a.thief.hold == Thief.Hold.FREE, "where they are made again")
	# Your turn, and then their eyes
	p.set_physics_process(true)
	put_in(g, p)
	p.air = 0.01
	t.check(await t.until(func() -> bool: return not p.alive, 2.0) and g.state == Game.State.PLAY and g.drown_clock >= 0.0, "you drown as well")
	t.check(await t.until(func() -> bool: return g.watched != null, Tuning.DROWN_TIME + 2.0) and g.drown_clock < 0.0, "and see through somebody else's eyes")
	a.global_position = w.hatches[1].global_position
	await t.frames(3)
	a.global_position = w.ladders[1].global_position
	a.cam.position.y = a.eyes()
	await t.frames(2)
	t.check(p.cam.global_position.distance_to(a.cam.global_position) < 0.3, "also when they go down a hatch")

static func _leaving_things(t) -> void:
	var g := begin(t, [1, 2, 3])
	var a: Player = g.players[2]
	g.tracker.queue_free()
	g.tracker = null
	g.tracker_holder = 2
	put_in(g, a)
	g.monster.global_position = a.global_position + Vector3(0, 0, -1.2)
	g.catch_player(a)
	t.check(g.remains[2].global_position.y < Crawlways.FLOOR + 1.0 and g.tracker.global_position.y < Crawlways.FLOOR + 1.0, "caught in there, they and the tracker lie in there")
	await t.until(func() -> bool: return a.thief.hold == Thief.Hold.LYING, 6.0)
	t.check(absf(a.thief.global_position.y - Crawlways.FLOOR) < 0.05, "on its floor")
	var p := g.player
	p.set_physics_process(false)
	p.global_position = a.global_position * Vector3(1, 0, 1)
	g.request_remains(2)
	t.check(g.remains.has(2), "out of reach from the room overhead")
	put_in(g, p)
	p.global_position = a.global_position + Vector3(0.3, 0, 0)
	g.request_remains(2)
	t.check(g.carried.get(1) == 2, "but not from in there")
	g.carried.erase(1)
	g._lay_remains(2, a.global_position, true)
	p.global_position = g.facility.cell_pos(g.facility.exit_cell)
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	water(g, 1.0)
	await t.frames(5)
	t.check(_by_a_lid(g, g.remains[2].global_position) and _by_a_lid(g, g.tracker.global_position), "once it is full, the water brings up both")
	g.tracker_uses = 2
	t.check(g.remains[2].prompt() != "", "and both can be taken")

## With the way out open, and the map afterwards.
static func _the_end(t) -> void:
	var g := begin(t)
	await t.frames(2) # the last entity is gone by then
	var p := g.player
	var w := g.facility.crawl
	put_in(g, p)
	for i in g.facility.panels.size():
		g.report_hack(i, true)
	t.check(g.hush > 0.0 and p.alive, "the last panel goes while you are in there")
	g.end_hush()
	t.check(w.level < 0.1 and g.escaping, "and the alarm finds you with time to get out")
	p.global_position = w.ladders[0].global_position
	p.climb(w.ladders[0])
	t.check(await t.until(func() -> bool: return p.climbing <= 0.0, 3.0) and not p.crawling(), "the way up is open")
	g.record.step(1, w.hatches[0].global_position, 1.0)
	var way := w.path(w.ladders[0].global_position, w.ladders[1].global_position)
	for i in way.size():
		g.record.step(1, way[i], 10.0 + i)
	g.record.step(1, w.hatches[1].global_position, 12.0 + way.size())
	g.monster.global_position = p.global_position + Vector3(0, 0, -1.2)
	g.catch_player(p)
	t.check(g.recap.clock >= 0.0 and g.recap.radius < 200.0, "the map takes a route through the tunnels")
	var under := Recap.shown(way[1])
	t.check(under.y == 0.0 and under.x == way[1].x, "and draws it right under the floor")
	g.recap.clock = 60.0
	g.recap.flip()
	g.recap.age = 20.0
	await t.frames(5)
