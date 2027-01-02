extends RefCounted
## All eight thieves in a row in plain light: from the front, from behind, and close up. And
## what you see of your own sleeve in the opening scene is in view_hand.gd.
static func run(t: Node) -> void:
	var g: Game = t.g
	g._begin(9, PackedInt32Array([1, 2, 3, 4, 5, 6, 7, 8, 9]), false)
	g.tips.close()
	g.set_physics_process(false)
	g.monster.set_physics_process(false)
	g.hud.visible = false
	g.grain.material.set_shader_parameter("strength", 0.0)
	g.player.set_process_unhandled_input(false)
	g.player.set_physics_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.god = true
	g._cheat_key(KEY_F2)
	var at := Vector3(0, 60, 0) # clear of the building
	g.player.global_position = at + Vector3(0, 0, 4.6)
	g.player.rotation = Vector3.ZERO
	for id in range(2, 10):
		var p: Player = g.players[id]
		p.set_physics_process(false)
		p.number = id - 1
		p.thief.free()
		p.thief = null
		p.remove_child(p.body_mesh)
		p._show_body()
		p.global_position = at + Vector3((id - 5.5) * 0.85, 0, 0)
		p.rotation.y = PI
	await t.wait(0.6)
	await t.snap("crew_front")
	for id in range(2, 10):
		g.players[id].rotation.y = 0.0
	await t.wait(0.4)
	await t.snap("crew_back")
	for half in 2:
		for id in range(2, 10):
			g.players[id].rotation.y = PI + 0.3
		g.player.global_position = at + Vector3((-1.7 if half == 0 else 1.7), 0.05, 1.75)
		await t.wait(0.3)
		await t.snap("crew_close_%d" % half)
	# The map at the end, with everybody on it
	var f := g.facility
	g.hud.visible = true
	g._cheat_key(KEY_F2)
	g.god = false
	g.record.tracks.clear()
	for id in 9: # it, and eight of us
		var feet := PackedVector3Array()
		var when := PackedFloat32Array()
		for c in f.route(f.cell_pos(f.exit_cell), f.cell_pos(f.random_cell())):
			feet.append(f.cell_pos(Vector2i(c)) + Vector3(id * 0.12 - 0.5, 0, 0))
			when.append(when.size())
			g.record.add(feet[-1] + Vector3(0.9, 1, 0), RunLog.WALL, when.size())
		g.record.tracks[id] = [feet, when]
	g.run_time = 60.0
	g.recap.prepare(g.record, true)
	g.state = Game.State.WON
	g.recap.clock = 60.0
	g.recap.flip()
	g.recap.age = 30.0
	await t.wait(1.0)
	await t.snap("crew_recap")
