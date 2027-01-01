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
	for at: Array in [["pulse", 4, 5, 3, 4], ["airlock", 5, 5, 7, 5], ["wind", 11, 5, 12, 4], ["scope", 17, 5, 19, 4], ["lift", 22, 6, 22, 8], ["clones", 23, 9, 25, 9], ["hatch", 13, 16, 13, 18], ["tracker", 23, 13, 23, 12], ["vat", 21, 15, 18, 15], ["ice", 13, 15, 13, 17], ["panel", 19, 22, 20, 21], ["run", 18, 22, 18, 30]]:
		for i in l.steps().size():
			if l.steps()[i][0] == at[0]:
				l._enter(i)
		l.since = 1.0
		await t.stand(f.cell_pos(Vector2i(at[1], at[2])), f.cell_pos(Vector2i(at[3], at[4])))
		await t.wait(0.5)
		await t.snap("a_" + at[0])
	await _tunnel(t)
	g.to_menu()
	g.level = Levels.MEDIUM
	g.skip_intro = true
	g.start()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	await t.wait(0.3)
	g.open_board(g.facility.boards[0])
	await t.wait(1.0)
	await t.snap("a_plan")

## As it really looks down there.
static func _tunnel(t: Node) -> void:
	var g: Game = t.g
	var f := g.facility
	var l := g.lesson
	var p := g.player
	var w := f.crawl
	g.sun.visible = false
	g.look_env.ambient_light_energy = 0.0
	var go := func(id: String) -> void:
		for i in l.steps().size():
			if l.steps()[i][0] == id:
				l._enter(i)
		l.since = 1.0
	var recess: Vector3 = l._recess() * Vector3(1, 0, 1) + Vector3.UP * Crawlways.FLOOR
	p.global_position = w.ladders[0].global_position
	p.look_at(Vector3(recess.x, p.global_position.y, recess.z))
	go.call("recess")
	await t.wait(1.0)
	await t.snap("a_tunnel_0_recess")
	p.global_position = Crawlways.foot(f.cell_of(recess)) + Vector3(0, 0, -3.0)
	await t.wait(0.5)
	await t.snap("a_tunnel_1_near")
	p.global_position = recess
	p.look_at(Crawlways.foot(f.cell_of(recess)) + Vector3(0, 0, 1.2))
	l.set_physics_process(true)
	g.monster.set_physics_process(true)
	go.call("still")
	await t.wait(1.0)
	await t.snap("a_tunnel_2_still")
	for i in 900:
		await t.get_tree().physics_frame
		if g.monster.burrow.stage == Burrow.INSIDE and p.global_position.distance_to(g.monster.global_position) < 2.2:
			break
	await t.snap("a_tunnel_3_past")
	for i in 900:
		await t.get_tree().physics_frame
		if l.now() == "water":
			break
	p.global_position = Crawlways.foot(AdvancedMap.UP + Vector2i(-2, 0))
	p.look_at(w.ladders[1].global_position)
	await t.wait(6.0)
	await t.snap("a_tunnel_4_water")
	l.set_physics_process(false)
	g.monster.set_physics_process(false)
