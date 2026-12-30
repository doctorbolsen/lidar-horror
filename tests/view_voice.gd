extends RefCounted
## The sign by the hatch, a panel counting down, and the reworded screens.

static func run(t: Node) -> void:
	seed(3)
	await t.begin()
	var g: Game = t.g
	var f := g.facility
	g.god = true
	g.unseen = true
	var e := f.cell_pos(f.exit_cell)
	await t.snap("v_start")
	g.report_hack(1, true)
	await t.wait(1.0)
	await t.stand(e + Vector3(0, 0, -2.6), e + Vector3(0, 0, 2))
	g.player.cam.look_at(g.lock_sign.global_position)
	await t.snap("v_sign_dark")
	g._cheat_key(KEY_F2)
	await t.snap("v_sign_lit")
	await t.stand(e + Vector3(0, 0, -6), e + Vector3(0, 0, 2))
	await t.snap("v_sign_far")
	g._cheat_key(KEY_F2)
	var p := f.panels[0]
	g.report_hack(0, false)
	g.player.set_physics_process(false)
	g.player.global_position = p.global_position + p.global_basis.z * 1.2 + Vector3.DOWN * 1.3
	g.player.cam.global_position = p.global_position + p.global_basis.z * 1.2 + Vector3.UP * 0.2
	g.player.cam.look_at(p.global_position)
	await t.snap("v_count")
	p.cooldown = 0.0
	for k in 6:
		p.puzzle = k
		g.hack.open(p)
		await t.snap("v_hack%d" % k)
		g.hack.close()
