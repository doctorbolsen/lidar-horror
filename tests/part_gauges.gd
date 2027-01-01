extends RefCounted
## The instruments say what the gear is doing, and cost next to nothing.

static func run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var p := g.player
	var dials := g.hud.gauges
	g.monster.set_physics_process(false)
	await t.frames(5)
	t.check(dials.visible and dials.shown == p.tool, "the instruments are out in a run")
	# Weight in the needles
	p.set_physics_process(false)
	p.lidar.charge = 1.0
	await t.frames(90)
	p.lidar.charge = 0.25
	await t.frames(3)
	var early := dials.reading("charge")
	await t.frames(90)
	t.check(early > 0.5 and absf(dials.reading("charge") - 0.25) < 0.01, "a needle takes a moment, then reads true")
	var ok := true
	for v: float in [0.0, 0.25, 0.5, 1.0]:
		p.lidar.heat = v
		p.stamina = v
		p.radar.battery = v
		p.flash_charge = v
		await t.frames(100)
		for id: String in ["heat", "breath", "cells", "flash"]:
			ok = ok and absf(dials.reading(id) - v) < 0.02
	t.check(ok, "every one of them, from end to end")
	p.set_physics_process(true)
	# Swapping
	p.select(Player.Tool.RADAR)
	await t.frames(4)
	t.check(dials.shown == Player.Tool.LIDAR, "the old plate goes away first")
	await t.frames(int(Tuning.TOOL_SWAP_TIME * 60) + 4)
	t.check(dials.shown == Player.Tool.RADAR and is_equal_approx(dials.tool_plate.position.y, dials.size.y - Gauges.EDGE - Gauges.TOOL_SIZE.y), "and the new one is up when the tool is ready")
	# One plate for all of them: the same size, in the same place, steel and light and frost as well
	var same := true
	var place := Rect2(Vector2(Gauges.EDGE, dials.size.y - Gauges.EDGE - Gauges.TOOL_SIZE.y), Gauges.TOOL_SIZE)
	for tool: int in Player.Tool.values():
		p.select(tool as Player.Tool)
		await t.frames(int(Tuning.TOOL_SWAP_TIME * 60) + 4)
		same = same and dials.shown == tool and dials.tool_plate.get_rect().is_equal_approx(place)
		for part: Control in [dials.tool_plate.get_node("Steel"), dials.tool_plate.get_node("Light"), dials.rime]:
			same = same and part.position == Vector2.ZERO and part.size.is_equal_approx(Gauges.TOOL_SIZE)
	t.check(same, "every tool has the same plate in the same place")
	t.check(is_equal_approx(dials.body_plate.size.y, Gauges.TOOL_SIZE.y) and is_equal_approx(dials.body_plate.get_rect().end.y, place.end.y), "and yours is as tall, at the other side")
	for tool: int in Player.Tool.values(): # draw each of them, in every state that has its own look
		dials.shown = tool as Player.Tool
		p.tool = tool as Player.Tool
		for state in 4:
			p.lidar.charge = 0.0
			p.ping_cool = state
			g.tracker_uses = state
			g.tracker_left = 1.0 if state == 1 else 0.0
			g.overload_left = 1.0 if state == 2 else 0.0
			g.escaping = state == 3
			await t.frames(2)
	g.escaping = false
	g.overload_left = 0.0
	# What it costs
	dials.shown = Player.Tool.FLASH
	p.tool = Player.Tool.FLASH
	dials._process(0.016)
	var began := Time.get_ticks_usec()
	for i in 500:
		dials._process(1.0 / 60.0)
	var per := (Time.get_ticks_usec() - began) / 500.0
	t.check(per < 400.0, "working them out takes %d microseconds a frame" % per)
	# Out of the way when they should be
	g.set_paused(true)
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	t.check(not dials.visible, "put away while paused")
	g.set_paused(false)
	g.facility.panels[0].destroy(true)
	g.facility.panels[1].destroy(false)
	await t.frames(3)
	t.check(dials.visible and dials.strip.size.x == Gauges.strip_wide(g.facility.panels.size()), "a lamp for every panel")
	t.check(Gauges.cap_width("Backspace") > Gauges.cap_width("E"), "a long key gets a wide cap")
