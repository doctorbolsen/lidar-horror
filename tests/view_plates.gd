extends RefCounted
## Every tool's plate in turn, half used, with all the writing that can be on the screen
## at once: god mode, a message, a prompt, frost, somebody on your back. Then the lesson.

static func run(t: Node) -> void:
	seed(3)
	await t.begin()
	var g: Game = t.g
	var p := g.player
	p.set_physics_process(false)
	t.scan(3000)
	g.god = true
	g.message = "The far door is stuck."
	g.message_left = 99.0
	var b := g.facility.batteries[0]
	p.global_position = b.global_position + b.global_basis.z * 1.3
	p.global_position.y = 0.0
	p.look_at(Vector3(b.global_position.x, 0, b.global_position.z))
	p.lidar.charge = 0.5
	p.lidar.heat = 0.6
	p.radar.battery = 0.5
	p.flash_charge = 0.5
	p.ping_cool = Tuning.PINGER_COOLDOWN * 0.5
	g.tracker_uses = 1
	g.tracker_left = 5.0
	for tool: int in Player.Tool.values():
		p.tool = tool as Player.Tool
		await t.wait(0.6)
		if tool == Player.Tool.RADAR:
			echoes(p)
		await t.snap("plate_" + Gauges.NAMES[tool].to_lower())
	# What only shows now and then: run down, and two on one screen
	p.lidar.charge = 0.0
	p.radar.battery = 0.0
	p.flash_charge = 0.0
	p.radar.echoes.clear()
	p.radar.nearest = {}
	g.carried[p.peer_id] = p.peer_id
	for tool: int in Player.Tool.values():
		p.tool = tool as Player.Tool
		await t.wait(0.6)
		await t.snap("empty_" + Gauges.NAMES[tool].to_lower())
	g.carried.clear()
	g.god = false
	g.start_tutorial()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.player.set_process_unhandled_input(false)
	await t.wait(1.0)
	await t.snap("lesson")

## One that comes closer on the right, one that goes away on the left, one that keeps
## still, and a panel.
static func echoes(p: Player) -> void:
	p.radar.active = true
	p.radar.rake = 0.7
	p.radar.echoes.clear()
	var put := func(x: float, z: float, age: float, kind: int, strength: float) -> void:
		p.radar.echoes.append({"pos": p.global_transform * Vector3(x, 0, z), "age": age, "life": Tuning.RADAR_ECHO_LIFE if kind == Radar.PULSE else Tuning.RADAR_HUM_LIFE, "kind": kind, "strength": strength, "closing": 0.0, "id": 0})
	for i in 4:
		put.call(7.0 - i * 0.9, -22.0 + i * 2.6, 2.4 - i * 0.8, Radar.PULSE, 1.0)
		put.call(-3.5 - i * 0.9, -12.0 - i * 2.6, 2.4 - i * 0.8, Radar.PULSE, 1.0)
	p.radar.nearest = p.radar.echoes[-2]
	put.call(1.0, -25.0, 0.3, Radar.PULSE, Tuning.RADAR_STILL)
	put.call(-0.5, -8.0, 0.3, Radar.PULSE, Tuning.RADAR_STILL)
	put.call(-12.0, -26.0, 1.0, Radar.PANEL, 0.6)
