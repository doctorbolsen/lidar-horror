extends RefCounted
## From the last panel to the run, as it looks from that panel, and the hatch. Pictures
## are named after the seconds since the panel fell.
static func run(t: Node) -> void:
	seed(5)
	t.g.level = Levels.MEDIUM
	await t.begin()
	var g: Game = t.g
	var f: Facility = g.facility
	g.god = true
	g.unseen = true
	for i in f.panels.size() - 1:
		g._panel_down(i, false)
	g.player.set_physics_process(false)
	# Down the longest stretch of hall there is, towards the way out
	var best: Array = []
	for c in f.cells:
		for d: Vector2i in Facility.DIRS:
			var n := c
			while f.room_of.get(n + d, 0) < 0 and f.is_open(n, n + d) and not f.tunnels.has(n + d):
				n += d
			var long := maxi(absi(n.x - c.x), absi(n.y - c.y))
			if best.is_empty() or long > best[0]:
				best = [long, c, n]
	await t.stand(f.cell_pos(best[1]), f.cell_pos(best[2]))
	await t.wait(3.0)
	g.break_system("sprinklers")
	g.rain_age = 200.0
	await t.wait(4.0)
	f.panels[-1].global_position = f.cell_pos(best[1])
	await _series(t, "hall", [-1.0, 2.0, 5.1, 5.5, 6.0, 7.0, 7.55, 8.3, 12.0])
	# And again at the way out
	await t.begin()
	g.player.set_physics_process(false)
	await t.stand(g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, -7), g.facility.cell_pos(g.facility.exit_cell))
	await _series(t, "hatch", [7.0, 9.5])

static func _series(t: Node, id: String, at: Array) -> void:
	var g: Game = t.g
	var start := g.run_time
	if at[0] < 0.0:
		await t.snap("%s_before" % id)
	for p in g.facility.panels:
		g._panel_down(p.index, false)
	start = g.run_time
	for s: float in at:
		if s < 0.0:
			continue
		while g.run_time - start < s:
			await t.get_tree().process_frame
		await t.snap("%s_%03d" % [id, roundi(s * 100)])
