extends RefCounted
## The hatch from every side, and the equipment up close, in white and red light.

static func run(t: Node) -> void:
	seed(3)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	g.god = true
	g.unseen = true
	var e := f.cell_pos(f.exit_cell)
	for light: String in ["white", "red"]:
		if light == "white":
			g._cheat_key(KEY_F2)
		else:
			g._cheat_key(KEY_F2)
			f.set_red_lights(true)
		g.message_left = 0.0
		f.set_hatch(false)
		await t.stand(e + Vector3(0, 0, -3.5), e + Vector3(0, 0, 2))
		await t.snap("m_hatch_far_" + light)
		await t.stand(e + Vector3(0.5, 0, 0.1), e + Vector3(0.1, 0, 2))
		await t.snap("m_hatch_near_" + light)
		f.set_hatch(true)
		await t.stand(e + Vector3(0.6, 0, -1.5), e + Vector3(-0.3, 0, 3))
		await t.snap("m_hatch_open_" + light)
		f.set_hatch(false)
		f.outside.visible = true
		await t.stand(e + Vector3(0.4, 0, 6.5), e + Vector3(0, 0, 2))
		await t.snap("m_hatch_outside_" + light)
		f.outside.visible = false
		var spots := {"panel": f.panels[0], "horn": f.speakers[0], "board": f.boards[0], "battery": f.batteries[0], "tracker": g.tracker}
		for id: String in spots:
			var n: Node3D = spots[id]
			var way := n.global_basis.z if id != "tracker" else Vector3(0.3, 0, 1).normalized()
			g.player.global_position = n.global_position + way * {"board": 1.5, "tracker": 0.45, "battery": 0.7, "horn": 1.0}.get(id, 1.1) + Vector3.DOWN * 1.6 + Vector3.UP * (0.35 if id != "horn" else -0.1)
			g.player.set_physics_process(false)
			g.player.cam.global_position = g.player.global_position + Vector3.UP * 1.6
			g.player.cam.look_at(n.global_position)
			await t.snap("m_%s_%s" % [id, light])
			g.player.cam.rotation = Vector3.ZERO
			g.player.set_physics_process(true)
		f.set_red_lights(false)
	# Furniture, set out in the hallway
	g._cheat_key(KEY_F2)
	var d := BlastDoor.new()
	g.world.add_child(d)
	d.closed = true
	d.position = e + Vector3(0, Facility.DOOR_H / 2, 0)
	await t.stand(e + Vector3(0.5, 0, -2.4), e)
	await t.snap("m_blast_door")
	d.free()
	for pair: Array in [["bench", "lockers"], ["pump", "rack"], ["trolley", "fusebox"], ["desk", "gas"], ["shelves", "console"], ["gurney", "vessel"]]:
		var out := []
		for i in 2:
			var b := Furniture.make(pair[i])
			g.world.add_child(b)
			b.position = e + Vector3([-0.9, 0.9][i], 0, 0.9 if i == 0 else 0.6)
			b.rotation.y = PI + [-0.5, 0.5][i]
			out.append(b)
		await t.stand(e + Vector3(0, 0, -2.4), e + Vector3(0, 0, 2))
		await t.snap("m_kit_" + pair[0])
		for b: Node in out:
			b.free()
	var intro := Intro.new()
	intro.game = g
	intro._scanner()
	(intro.scanner.get_child(1) as Light3D).light_energy = 0.12
	intro.scanner.visible = true
	intro.scanner.position = Vector3(0.05, -0.03, -0.38)
	intro.scanner.rotation = Vector3(0.1, 0.5, 0)
	await t.snap("m_scanner")
