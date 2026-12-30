extends Node
## Every instrument in several states, at two window sizes.

static func shot(t: Node, id: String) -> void:
	await t.wait(0.5)
	await t.snap(id)

static func run(t: Node) -> void:
	seed(3)
	await t.begin()
	var g: Game = t.g
	var p := g.player
	p.set_physics_process(false)
	t.scan(3000)
	for big: bool in [false, true]:
		if big:
			t.get_window().size = Vector2i(1920, 1080)
			await t.wait(0.3)
		var s := "big_" if big else ""
		for state: Array in [["full", 1.0, 0.1], ["half", 0.5, 0.6], ["empty", 0.0, 0.95]]:
			p.lidar.charge = state[1]
			p.lidar.heat = state[2]
			p.lidar.glitching = state[2] > 0.8
			p.stamina = state[1]
			p.winded = state[1] == 0.0
			p.loudness = 25.0 * state[2]
			p.tool = Player.Tool.LIDAR
			await shot(t, s + "lidar_" + state[0])
			p.radar.battery = state[1]
			p.radar.active = state[1] > 0.0
			p.radar.angle = 1.2
			if state[0] == "half":
				p.radar.mark(p.global_position + Vector3(3, 1, -14), 1e6, Color(1, 0.25, 0.2), "")
				p.radar.mark(p.global_position + Vector3(-5, 1, -22), 1e6, Color(1.0, 0.75, 0.2), "PANEL")
			p.tool = Player.Tool.RADAR
			await shot(t, s + "radar_" + state[0])
			p.radar.contacts.clear()
			p.flash_charge = state[1]
			p.tool = Player.Tool.FLASH
			await shot(t, s + "bypass_" + state[0])
			p.tool = Player.Tool.PINGER
			p.ping_cool = Tuning.PINGER_COOLDOWN * (1.0 - state[1])
			await shot(t, s + "pinger_" + state[0])
			p.tool = Player.Tool.TRACKER
			g.tracker_uses = int(state[1] * 3)
			g.tracker_left = 5.0 if state[0] == "half" else 0.0
			await shot(t, s + "tracker_" + state[0])
		g.tracker_left = 0.0
		p.tool = Player.Tool.LIDAR
		p.lidar.glitching = false
		p.winded = false
	# Coming off the wall, and cold
	t.get_window().size = Vector2i(1280, 720)
	p.lidar.charge = 0.6
	p.lidar.heat = 0.3
	g.facility.panels[0].destroy(false)
	g.facility.panels[1].destroy(true)
	var cold: Gauges = load("res://tests/cold_gauges.gd").new()
	cold.game = g
	g.hud.gauges.queue_free()
	g.hud.gauges = cold
	g.hud.add_child(cold)
	cold.set("cold", 0.45)
	await shot(t, "frost_half")
	cold.set("cold", 1.0)
	await shot(t, "frost_full")
	cold.set("blows", 0.5)
	await shot(t, "frost_smack")
	cold.set("cold", 0.0)
	p.swap_left = Tuning.TOOL_SWAP_TIME * 0.8
	await t.snap("swap")
	p.swap_left = 0.0
	g.escaping = true
	await shot(t, "adrenaline")
	g.escaping = false
	g.message = "The far door is stuck."
	g.message_left = 9.0
	var b := g.facility.batteries[0]
	p.global_position = b.global_position + b.global_basis.z * 1.3
	p.global_position.y = 0.0
	p.look_at(Vector3(b.global_position.x, 0, b.global_position.z))
	await shot(t, "prompt")
