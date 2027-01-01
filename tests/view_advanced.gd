extends RefCounted
## Pictures of the title with both tutorials, and of the advanced one, lit up.

static func run(t: Node) -> void:
	var g: Game = t.g
	g.title.open(Title.Sheet.TUTORIAL)
	g.title.choice = 1
	await t.wait(3.0)
	await t.snap("a_title")
	g.start_tutorial(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.player.set_process_unhandled_input(false)
	await t.wait(0.5)
	var f := g.facility
	var l := g.lesson
	l.set_physics_process(false)
	g.monster.set_physics_process(false)
	g.sun.visible = true
	g.look_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	g.look_env.ambient_light_color = Color.WHITE
	g.look_env.ambient_light_energy = 0.55
	g.look_env.volumetric_fog_enabled = false
	for at: Array in [["pulse", 4, 5, 3, 4], ["airlock", 5, 5, 7, 5], ["wind", 11, 5, 12, 4], ["scope", 17, 5, 19, 4], ["lift", 22, 6, 22, 8], ["clones", 23, 9, 25, 9], ["tracker", 23, 13, 23, 12], ["vat", 21, 15, 18, 15], ["ice", 13, 15, 13, 17], ["panel", 19, 22, 20, 21], ["run", 18, 22, 18, 30]]:
		for i in l.steps().size():
			if l.steps()[i][0] == at[0]:
				l._enter(i)
		l.since = 1.0
		await t.stand(f.cell_pos(Vector2i(at[1], at[2])), f.cell_pos(Vector2i(at[3], at[4])))
		await t.wait(0.5)
		await t.snap("a_" + at[0])
	g.to_menu()
	g.level = Levels.MEDIUM
	g.skip_intro = true
	g.start()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await t.wait(0.3)
	g.open_board(g.facility.boards[0])
	await t.wait(1.0)
	await t.snap("a_plan")
