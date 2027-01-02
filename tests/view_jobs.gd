extends RefCounted
## The objectives: the list during a run, beside the pause menu, at the end and over the map.

static func go(t: Node, contract: Dictionary, challenge: Dictionary) -> void:
	var g: Game = t.g
	g.mode = Game.Mode.CONTRACTED
	g._begin(11, PackedInt32Array([1]), false, Levels.MEDIUM, {mode = Game.Mode.CONTRACTED, goals = {valuables = {}, contract = contract, challenge = challenge}})
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.monster.set_physics_process(false)
	g.message_left = 0.0
	g.player.lidar.spread = 0.75
	g.player.set_process_unhandled_input(false)
	await t.wait(0.6)

static func run(t: Node) -> void:
	var g: Game = t.g
	await go(t, {id = "scan", room = Facility.Kind.CONTAINMENT, share = 60}, {id = "chamber"})
	t.scan(3000)
	await t.snap("list")
	g.job.now = 43
	g.job_ui.first = 0.0
	await t.wait(0.5)
	await t.snap("progress")
	g.job.challenge = Job.State.FAILED
	g.job.contract = Job.State.DONE
	g.job.now = 60
	await t.wait(0.5)
	await t.snap("changed")
	g.set_paused(true)
	await t.wait(0.4)
	await t.snap("pause")
	g.set_paused(false)
	for i in g.facility.panels.size():
		g.report_hack(i, true)
	g.end_hush()
	await t.wait(0.5)
	g._player_out.rpc()
	await t.wait(5.05)
	await t.snap("end_first")
	await t.wait(3.0)
	await t.snap("end")
	g.recap.flip()
	await t.wait(3.0)
	await t.snap("recap")
	# Every combination of stars, and the longest words there are
	await go(t, {id = "hack", count = 4}, {id = "alive", alone = true})
	g.job.goals.valuables = {any = 2}
	g.end_hush()
	g._player_out.rpc()
	g.job.challenge = Job.State.FAILED
	await t.wait(8.0)
	await t.snap("end_none")
