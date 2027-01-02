extends RefCounted
## The page with the items: none found, some, all; reading about one; and both ends of the
## list of achievements. At the end the sheet on the map with new ones.

static func _long() -> Array[String]:
	return ItemsUI.fold(ItemsUI.plain((("The first paragraph, “quoted” – with a dash… and naïve café letters. It goes on for a while, so that it has to be folded more than once before it ends. " + "Word after word. ".repeat(20) + "\r\n\r\n").repeat(6) + "THE END").to_utf8_buffer()), 590.0, ItemsUI.TEXT)

static func run(t: Node) -> void:
	var g: Game = t.g
	await t.wait(3.0)
	g.feats.open()
	await t.snap("feats_top")
	g.feats._move_to(4)
	await t.snap("feats_opens")
	g.feats._move_to(Achievements.ALL.size() - 1)
	await t.snap("feats_bottom")
	var from := Time.get_ticks_usec()
	g.feats.turn_to(FeatsUI.Page.ITEMS)
	g.feats._process(0.0)
	print("opening it took %.1f ms" % ((Time.get_ticks_usec() - from) / 1000.0))
	await t.wait(0.5)
	await t.snap("none")
	g.feats.close()
	for id: String in ["blood", "interface", "usb", "collar", "tapes"]:
		Feats.found[id] = 1798800000
	g.feats.open()
	g.feats.turn_to(FeatsUI.Page.ITEMS)
	g.feats.items.choice = 3
	await t.wait(0.5)
	await t.snap("mixed")
	for id: String in Loot.ITEMS:
		Feats.found[id] = 1798800000
	g.feats.close()
	g.feats.open()
	g.feats.turn_to(FeatsUI.Page.ITEMS)
	await t.wait(0.5)
	await t.snap("all")
	await t.wait(3.0)
	await t.snap("all_later")
	g.feats.items.read("interface")
	await t.wait(0.3)
	await t.snap("read_short")
	g.feats.items.put_down()
	g.feats.items.read("collar")
	await t.wait(0.1)
	g.feats.items.lines = _long()
	await t.snap("read_long")
	g.feats.items.scroll(999)
	await t.snap("read_long_end")
	g.feats.items.put_down()
	for s: Vector2i in [Vector2i(1720, 720), Vector2i(1280, 960), Vector2i(1920, 1080)]:
		t.get_window().size = s
		await t.wait(0.5)
		await t.snap("size_%dx%d" % [s.x, s.y])
	g.feats.close()
	t.get_window().size = Vector2i(1280, 720)
	for many: int in [3, 10]:
		Feats.found = {"documents": 1, "pda": 1}
		load("res://tests/view_loot.gd")._begin(g, 9)
		g.monster.set_physics_process(false)
		g.player.set_physics_process(false)
		for id: String in Loot.ITEMS.keys().slice(0, many):
			if not g.loot.lying.has(id):
				g.loot._put(id, Transform3D(Basis(), g.player.global_position))
			g.loot._taken(id, 1)
		t.scan(3000)
		g.escaping = true
		g.player.global_position = g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, 2.5 + Tuning.WAY_OUT)
		g._player_out.rpc()
		await t.wait(0.5)
		g.recap.clock = 60.0
		if not g.recap.visible:
			g.recap.flip()
		g.recap.age = 60.0
		await t.wait(0.5)
		await t.snap("recap_%d" % many)
