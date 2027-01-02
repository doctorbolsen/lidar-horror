extends RefCounted
## Practice on the screen: the strip, folded and not, markers in a small building and the
## largest, as a controller and a guest see it, and the page behind the pause menu.

static func run(t: Node) -> void:
	seed(4)
	var g: Game = t.g
	g.mode = Game.Mode.PRACTICE
	for lv: int in [Levels.MEDIUM, Levels.COMPLEX]:
		g.level = lv
		await t.begin()
		g.tips.close()
		var f := g.facility
		var hall := f.cell_pos(f.exit_cell)
		await t.stand(hall, hall + Vector3(0, 0, -8))
		t.scan(3000)
		await t.wait(0.3)
		if lv == Levels.MEDIUM:
			await t.snap("off")
		for k: Key in [KEY_F1, KEY_F4, KEY_F5, KEY_F8]:
			g.practice.key(k)
		await t.wait(0.3)
		await t.snap("marks_%d" % lv)
		g.practice.key(KEY_F2)
		for i in 4:
			var at := f.cell_pos(f.cells[i * 61 % f.cells.size()])
			g.monster.state = [Monster.S.STALK, Monster.S.CHASE, Monster.S.INVESTIGATE, Monster.S.WANDER][i]
			await t.stand(at, f.cell_pos(f.lair) if i % 2 else f.panels[i].global_position)
			g.message_left = 0.0
			await t.wait(0.3)
			await t.snap("lit_%d_%d" % [lv, i])
		g.practice.key(KEY_F2)
	g.practice.key(Practice.FOLD)
	await t.wait(0.2)
	await t.snap("folded")
	g.practice.key(Practice.FOLD)
	g.player.global_position = g.facility.crawl.ladders[0].global_position
	await t.wait(0.3)
	await t.snap("below")
	g.set_paused(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.pause.choice = 1
	await t.wait(0.2)
	await t.snap("pause")
	g.practice_page.open()
	g.practice_page.choice = 3
	await t.wait(0.2)
	await t.snap("page")
	Pad.active = true
	await t.wait(0.2)
	await t.snap("page_pad")
	g.set_paused(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await t.wait(0.2)
	await t.snap("pad")
	Pad.active = false
