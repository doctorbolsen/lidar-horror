extends RefCounted
## The cloning chamber: the failures round its walls, and the machine idle, at work and
## open, by white light, by lidar, and as it looks in play.

static func run(t: Node) -> void:
	seed(5)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	var lab := f.clone_lab
	g.god = true
	g.unseen = true
	g.player.set_physics_process(false)
	var look := func(from: Vector3, to: Vector3, tilt: float) -> void:
		await t.stand(lab.to_global(from) * Vector3(1, 0, 1), lab.to_global(to))
		g.player.cam.rotation.x = tilt
	var views := {"front": [Vector3(0.6, 0, 2.7), Vector3(0, 0, 0), -0.05], "far": [Vector3(2.0, 0, 6.6), Vector3(-0.2, 0, 0), 0.0], "pump": [Vector3(-2.4, 0, 1.5), Vector3(-0.9, 0, -0.1), -0.2],
		"intake": [Vector3(1.6, 0, 1.9), Vector3(1.05, 0, 0.3), -0.45], "back": [Vector3(1.9, 0, -2.4), Vector3(-0.1, 0, 0), 0.0]}
	var walls := {} # each of the things along the walls, from in front of it
	for kind: String in ["cln_bank", "cln_jars", "cln_board", "cln_bench"]:
		for v in 3:
			for n in f.get_children():
				if n is StaticBody3D and n.get_child_count() and Furniture._made.has("%s %d" % [kind, v]) and (n.get_child(0) as MeshInstance3D) and n.get_child(0).mesh == Furniture._made["%s %d" % [kind, v]][0]:
					walls["%s%d" % [kind, v]] = n
	g._cheat_key(KEY_F2)
	for id: String in views:
		await look.callv(views[id])
		await t.snap("white_" + id)
	for id: String in walls:
		var n: Node3D = walls[id]
		await t.stand(n.to_global(Vector3(0.3, 0, 3.1 if "bank" in id else 2.2)) * Vector3(1, 0, 1), n.global_position)
		g.player.cam.rotation.x = -0.05
		await t.snap("white_" + id)
		if "bank" in id:
			await t.stand(n.to_global(Vector3(0.9, 0, 2.2)) * Vector3(1, 0, 1), n.to_global(Vector3(1.0, 0, 0)))
			await t.snap("white_%s_close" % id)
	g._cheat_key(KEY_F2)
	for id: String in ["far", "back"]: # nothing but what is still lit
		await look.callv(views[id])
		await t.snap("dark_" + id)
	f.set_red_lights(true)
	await look.callv(views.far)
	await t.snap("red_far")
	f.set_red_lights(false)
	await look.callv(views.front)
	t.scan(5000)
	await look.callv(views.far)
	t.scan(5000)
	await t.snap("dots_far")
	for id: String in walls:
		if "bank" in id:
			await t.stand(walls[id].to_global(Vector3(0.3, 0, 3.1)) * Vector3(1, 0, 1), walls[id].global_position)
			t.scan(5000)
			await t.snap("dots_" + id)
	g.player.lidar.mm.visible_instance_count = 0
	g.player.lidar.beam.visible = false
	lab.begin(2, 45.0)
	await t.wait(3.5)
	await look.callv(views.front)
	await t.snap("run_filling")
	for share: float in [0.2, 0.35, 0.5, 0.7, 0.88]:
		lab.left = 45.0 * (1.0 - share)
		lab.level = 1.0
		await t.wait(0.3)
		await t.snap("run_%02d" % int(share * 100))
	lab.left = 20.0
	for id: String in views:
		await look.callv(views[id])
		await t.snap("run_" + id)
	for c in f.cells: # and from outside its doors
		if f.kind_at(c) == Facility.Kind.CLONING:
			for n in f.ways(c):
				if f.kind_at(n) != Facility.Kind.CLONING:
					for b in f.blast_doors:
						f.set_blast_door(b.index, false)
					await t.wait(1.2)
					var out := f.cell_pos(n) - f.cell_pos(c)
					await t.stand(f.cell_pos(n) + out * 0.1, f.cell_pos(c))
					g.player.cam.rotation.x = 0.0
					await t.snap("run_door_%d_%d" % [n.x, n.y])
	g._cheat_key(KEY_F2)
	for share: float in [0.3, 0.55, 0.85]:
		lab.left = 45.0 * (1.0 - share)
		await look.callv(views.front)
		await t.snap("white_run_%02d" % int(share * 100))
	g._cheat_key(KEY_F2)
	await look.callv(views.front)
	lab.left = 2.0
	await t.wait(0.4)
	await t.snap("run_draining")
	await t.wait(1.4)
	lab.done()
	for i in 4:
		await t.wait(0.5)
		await t.snap("done_%d" % i)
	g._cheat_key(KEY_F2)
	await t.wait(3.0)
	await t.snap("white_done")
