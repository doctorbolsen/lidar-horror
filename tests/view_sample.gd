extends RefCounted
## Alone: the prompt at the intake, the one that waits in the tank, coming to in there, and
## your old body.
static func run(t: Node) -> void:
	seed(5)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	var lab := f.clone_lab
	var p := g.player
	p.set_physics_process(false)
	var look := func(from: Vector3, to: Vector3, tilt: float) -> void:
		await t.stand(lab.to_global(from) * Vector3(1, 0, 1), lab.to_global(to))
		p.cam.rotation.x = tilt
	await look.call(Vector3(1.5, 0, 1.9), Vector3(1.15, 0, 0.3), -0.45)
	await t.snap("sample_prompt")
	g.request_clone()
	await t.wait(8.0)
	await t.snap("sample_running")
	g.tank_left = 3.0
	lab.left = 3.0
	await t.wait(9.0)
	await look.call(Vector3(0.6, 0, 2.7), Vector3.ZERO, -0.05)
	await t.snap("sample_waiting")
	await look.call(Vector3(2.0, 0, 6.6), Vector3(-0.2, 0, 0), 0.0)
	await t.snap("sample_waiting_far")
	var at := f.cell_pos(f.exit_cell) + Vector3(0, 0, -4)
	p.global_position = at
	g.monster.global_position = at + Vector3(0, 0, -1.2)
	g.monster.set_physics_process(true)
	g.catch_player(p)
	for when: float in [0.7, 1.2, 1.8, 2.5, 3.2, 4.0, 4.7, 5.1]:
		while g.wake_clock < when and not (p.alive and g.sample == Game.Sample.SPENT):
			await t.get_tree().process_frame
		await RenderingServer.frame_post_draw
		t.get_viewport().get_texture().get_image().save_png(t.out.path_join("wake_%02d.png" % int(when * 10)))
	while not p.alive:
		await t.get_tree().process_frame
	g.monster.set_physics_process(false)
	await t.wait(1.0)
	await t.snap("wake_done")
	p.rotate_y(PI)
	await t.snap("wake_behind")
	await t.stand(at + Vector3(0, 0, 2.6), at)
	p.cam.rotation.x = -0.5
	t.scan(5000)
	await t.snap("old_body_dots")
	g.god = true
	g._cheat_key(KEY_F2)
	await t.snap("old_body_white")
