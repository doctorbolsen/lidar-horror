extends RefCounted
## The achievements: the plate on the title, the list, and the note in a run, at the end and
## on the title.
static func run(t: Node) -> void:
	var g: Game = t.g
	var ids: Array = Achievements.ALL.map(func(a: Array) -> String: return a[0])
	await t.wait(3.0)
	g.title.choice = Title.ITEMS.find("ACHIEVEMENTS")
	await t.snap("f_title")
	g.feats.open()
	await t.snap("f_none")
	for i in ids.size():
		if i % 3 != 1:
			Feats.done[ids[i]] = 1798800000 + i * 86400
	g.feats._move_to(3)
	await t.snap("f_list")
	g.feats._move_to(ids.size() - 1)
	await t.snap("f_list_end")
	for id: String in ids:
		Feats.done[id] = 1798800000
	g.feats._move_to(10)
	await t.snap("f_all")
	t.get_window().size = Vector2i(1720, 720)
	await t.wait(0.2)
	await t.snap("f_wide")
	g.feats.close()
	await t.snap("f_title_wide")
	await _sheet(t)
	t.get_window().size = Vector2i(1280, 720)
	await t.wait(0.2)
	Feats.waiting.append("mawson")
	await t.wait(0.6)
	await t.snap("f_note_title")
	for id: String in ["itsme", "alone", "radaro", "tundra"]: # those that open something
		g.feat_note.id = ""
		Feats.waiting.append(id)
		if id == "itsme":
			g.customise.open()
		await t.wait(0.6)
		await t.snap("f_note_" + id)
		g.customise.close()
	g.feat_note.id = ""
	await t.begin()
	g.god = true
	g._cheat_key(KEY_F2)
	g.god = false
	Feats.waiting.append("love")
	await t.wait(0.6)
	await t.snap("f_note_run")
	g.feat_note.id = ""
	g.player.escaped = true
	g._finish(true)
	g.recap.clock = 60.0
	g.recap.flip()
	Feats.waiting.append("keep")
	await t.wait(1.5)
	await t.snap("f_note_end")

## The last eight pictures, earned and not, as big as in the list and much bigger.
static func _sheet(t: Node) -> void:
	var layer := CanvasLayer.new()
	var page := Control.new()
	layer.layer = 50
	t.add_child(layer)
	layer.add_child(page)
	page.draw.connect(func() -> void:
		page.draw_rect(Rect2(0, 0, 1720, 720), Color(0.1, 0.1, 0.1))
		for i in 8:
			var id: String = Achievements.ALL[22 + i][0]
			FeatIcons.well(page, Rect2(20 + i * 155, 20, 145, 145), id, true)
			FeatIcons.well(page, Rect2(20 + i * 155, 190, 48, 48), id, true)
			FeatIcons.well(page, Rect2(90 + i * 155, 190, 48, 48), id, false)
		for i in 22:
			FeatIcons.well(page, Rect2(20 + i % 11 * 80, 300 + i / 11 * 80, 70, 70), Achievements.ALL[i][0], true))
	page.queue_redraw()
	await t.snap("f_icons")
	layer.queue_free()
