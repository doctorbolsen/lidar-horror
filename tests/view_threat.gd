extends RefCounted
## What adrenaline looks like, beside the same view without it.
static func run(t: Node) -> void:
	await t.begin()
	var f: Facility = t.g.facility
	var e := f.cell_pos(f.exit_cell)
	await t.stand(e, e + Vector3(0, 0, -8))
	f.set_red_lights(true)
	await t.snap("threat_before")
	for p in f.panels:
		t.g.report_hack(p.index, true)
	t.g.message_left = 0.0
	await t.wait(3.0)
	await t.snap("threat_adrenaline")
