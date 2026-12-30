extends RefCounted
## The four thieves: from every side, close up, and in every pose. The first part is in
## plain white light on a bare floor; then in the building, in god light, under the
## alarm, and as the lidar sees them. Name a part after the folder to take only that:
## studio, faces, poses, dark, opening.
const NAMES := ["skull", "punk", "parka", "mask"]

static func run(t: Node) -> void:
	var args := OS.get_cmdline_user_args()
	var only := args[2] if args.size() > 2 else ""
	await t.wait(0.3)
	if only in ["", "opening"]:
		await _opening(t)
	t.g._begin(9, PackedInt32Array([1, 2, 3, 4, 5]), false)
	t.g.tips.close()
	t.g.set_physics_process(false)
	t.g.player.set_process_unhandled_input(false) # ignore the real mouse
	t.g.monster.set_physics_process(false)
	t.g.hud.visible = false
	t.g.grain.material.set_shader_parameter("strength", 0.0)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var mates := cast(t.g)
	if only in ["", "studio", "faces", "poses"]:
		await _studio(t, mates, only)
	if only in ["", "dark"]:
		await _building(t, mates)

## Player 1 is behind the camera, so number the other four 1 to 4.
static func cast(g: Game) -> Array[Player]:
	var out: Array[Player] = []
	for id in [2, 3, 4, 5]:
		var p: Player = g.players[id]
		p.set_physics_process(false)
		p.number = id - 1
		p.thief.free()
		p.thief = null
		p.remove_child(p.body_mesh)
		p._show_body()
		out.append(p)
	return out

static func _studio(t: Node, mates: Array[Player], only: String) -> void:
	var g: Game = t.g
	var room := Node3D.new()
	g.world.add_child(room)
	room.position = Vector3(0, -60, 0)
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.30, 0.30, 0.31)
	Props.mesh(room, Vector3(0, -0.05, 0), Vector3(30, 0.1, 30), grey)
	Props.mesh(room, Vector3(0, 5, 6), Vector3(30, 12, 0.1), grey)
	Props.mesh(room, Vector3(0, 5, -9), Vector3(30, 12, 0.1), grey)
	g.look_env.volumetric_fog_enabled = false
	g.look_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	g.look_env.ambient_light_color = Color(0.85, 0.92, 1.0)
	g.look_env.ambient_light_energy = 0.45
	var key := SpotLight3D.new()
	key.light_energy = 14.0
	key.light_color = Color(1.0, 0.95, 0.88)
	key.spot_range = 14.0
	key.spot_angle = 50.0
	key.shadow_enabled = true
	room.add_child(key)
	key.look_at_from_position(room.position + Vector3(-3.0, 4.2, -5.0), room.position + Vector3(0, 0.9, 0))
	var back := OmniLight3D.new()
	back.light_energy = 4.0
	back.light_color = Color(0.6, 0.75, 1.0)
	back.omni_range = 9.0
	room.add_child(back)
	back.position = Vector3(3.5, 2.6, 3.0)
	var cam := Camera3D.new()
	room.add_child(cam)
	cam.make_current()
	for i in 4:
		mates[i].global_position = room.position + Vector3((1.5 - i) * 0.95, 0, 0)
	if only in ["", "studio"]:
		for view: Array in [["front", 0.0], ["side", PI / 2], ["back", PI], ["three", 0.6]]:
			for p in mates:
				p.rotation.y = view[1]
			await t.wait(0.7)
			cam.fov = 24.0
			cam.look_at_from_position(room.position + Vector3(0, 1.1, -5.6), room.position + Vector3(0, 0.90, 0))
			await t.snap("thieves_" + view[0])
	if only in ["", "faces"]:
		for i in 4:
			for side: float in [0.35, 2.6]:
				mates[i].rotation.y = side
				mates[i].thief.clock = 0.0
				var at := mates[i].global_position + Vector3(0, 1.45, 0)
				cam.fov = 26.0
				cam.look_at_from_position(at + Vector3(0, 0.05, -2.1), at)
				await t.wait(0.5)
				await t.snap("thief_%s_%s" % [NAMES[i], "near" if side < 1.0 else "behind"])
	if only in ["", "poses"]:
		await _poses(t, mates, cam, room.position)

static func _poses(t: Node, mates: Array[Player], cam: Camera3D, o: Vector3) -> void:
	cam.fov = 24.0
	cam.look_at_from_position(o + Vector3(0, 1.3, -5.6), o + Vector3(0, 0.92, 0))
	# [name, metres per second ahead, to the side, crouching, tool, using, cranking, pitch]
	for pose: Array in [["idle", 0.0, 0.0, false, 0, false, false, 0.0], ["scan", 0.0, 0.0, false, 0, true, false, 0.3], ["crank", 0.0, 0.0, false, 0, false, true, 0.0],
			["walk", 2.8, 0.0, false, 0, false, false, 0.0], ["back", -2.8, 0.0, false, 1, false, false, 0.0], ["strafe", 0.0, 2.8, false, 4, false, false, 0.0],
			["sprint", 5.0, 0.0, false, 0, false, false, 0.0], 
			["crouch", 0.0, 0.0, true, 0, false, false, 0.0], ["creep", 1.4, 0.0, true, 0, true, false, -0.2],
			["radar", 0.0, 0.0, false, 1, true, false, -0.4], ["bypass", 0.0, 0.0, false, 2, false, true, 0.0], ["tracker", 0.0, 0.0, false, 3, false, false, 0.0],
			["pinger", 0.0, 0.0, false, 4, true, false, 0.0], ["up", 0.0, 0.0, false, 0, true, false, 1.2], ["down", 0.0, 0.0, false, 0, true, false, -1.2], ["panel", 0.0, 0.0, false, -1, false, false, 0.0]]:
		for i in 4:
			var p := mates[i]
			p.crouching = pose[3]
			p.busy = pose[4] == -1
			if pose[4] == Thief.EMPTY:
				p.thief._carry(Thief.EMPTY)
				p.thief._swap = 0.0
			if pose[4] in [0, 1, 2, 3, 4]:
				p.tool = pose[4]
			p.firing = pose[5]
			p.cranking = pose[6]
			p.cam.rotation.x = pose[7]
			p.rotation.y = [0.5, 1.3, -1.3, 2.7][i]
		var spent := 0.0
		while spent < 1.3:
			await t.get_tree().process_frame
			var dt: float = t.get_process_delta_time()
			spent += dt
			for i in 4: # they walk on the spot: the ground goes by instead
				mates[i].thief._was -= mates[i].global_basis * Vector3(pose[2], 0, -pose[1]) * dt
		await RenderingServer.frame_post_draw
		t.get_viewport().get_texture().get_image().save_png(t.out.path_join("pose_%s.png" % pose[0]))

static func _building(t: Node, mates: Array[Player]) -> void:
	var g: Game = t.g
	var f := g.facility
	var home := f.cell_pos(f.exit_cell)
	g.god = true
	g._cheat_key(KEY_F2)
	g.player.set_physics_process(false)
	g.player.cam.rotation = Vector3.ZERO
	g.player.cam.make_current()
	var spots := [Vector3(-0.9, 0, -2.6), Vector3(0.55, 0, -3.0), Vector3(-0.45, 0, -5.2), Vector3(0.95, 0, -5.6)]
	for i in 4:
		mates[i].global_position = home + spots[i]
		mates[i].rotation.y = [2.6, 0.4, -2.4, 3.4][i]
		mates[i].tool = i as Player.Tool
		mates[i].busy = i == 3 # at a panel
		mates[i].cam.rotation.x = 0.0
	var m := g.monster
	m.global_position = home + Vector3(0.1, 0, -9.0)
	m.look_at(home)
	await t.stand(home, home + Vector3(0, 0, -8))
	await t.wait(0.8)
	await t.snap("hall_god")
	g._cheat_key(KEY_F2)
	f.set_red_lights(true)
	await t.wait(0.7)
	await t.snap("hall_alarm")
	f.set_red_lights(false)
	m.global_position = f.cell_pos(f.lair)
	# In the dark, there is only what the lidar finds
	for i in 4:
		mates[i].global_position = home + [Vector3(-0.8, 0, -3.0), Vector3(0.7, 0, -4.2), Vector3(-0.7, 0, -7.0), Vector3(0.6, 0, -9.5)][i]
	await t.wait(1.2)
	g.player.lidar.spread = 0.6
	t.scan(16000)
	await t.snap("hall_lidar")
	g.player.lidar.load_dots(PackedVector3Array())
	mates[0].global_position = home + Vector3(-0.8, 0, -2.6)
	mates[1].global_position = home + Vector3(0.7, 0, -2.6)
	mates[1].crouching = true
	mates[0].rotation.y = PI
	mates[1].rotation.y = PI - 0.4
	await t.wait(1.2)
	t.scan(16000)
	await t.snap("near_lidar")
	mates[1].crouching = false
	g.player.lidar.load_dots(PackedVector3Array())
	await _frame_time(t, mates, home)
	# Somebody is caught
	g._cheat_key(KEY_F2)
	var p := mates[1]
	p.global_position = home + Vector3(0, 0, -3.5)
	mates[0].global_position = home + Vector3(-1.2, 0, -6.5)
	mates[2].global_position = home + Vector3(1.2, 0, -7.5)
	mates[3].global_position = home + Vector3(-1.2, 0, -9.5)
	m.global_position = home + Vector3(1.1, 0, -4.0)
	m.rotation.y = 1.15
	await t.stand(home + Vector3(-1.0, 0, -0.2), home + Vector3(0.4, 0, -3.8))
	g.player.cam.rotation.x = 0.08
	m.set_physics_process(true)
	m.state = Monster.S.KILL
	m.timer = Tuning.KILL_TIME
	g.catch_player(p)
	for i in 9:
		await RenderingServer.frame_post_draw
		t.get_viewport().get_texture().get_image().save_png(t.out.path_join("kill_%d.png" % i))
		await t.wait(0.34)
	m.set_physics_process(false)
	m.global_position = f.cell_pos(f.lair)
	await t.wait(0.5)
	await t.stand(p.global_position + Vector3(-1.0, 0, 1.9), p.global_position)
	g.player.cam.rotation.x = -0.6
	await t.snap("left_lying")
	g._cheat_key(KEY_F2)
	g.player.cam.rotation.x = -0.35
	g.player.lidar.spread = 0.6
	t.scan(14000)
	await t.snap("left_lying_lidar")
	# And the rest are out
	f.open_exit()
	for i in [0, 2, 3]:
		mates[i].escaped = true
		mates[i].remove_from_play()
	g.player.lidar.load_dots(PackedVector3Array())
	g.player.cam.rotation.x = 0.0
	var gate := f.outside.global_position
	await t.stand(gate + Vector3(0, 0, Outside.TUNNEL + 0.5), gate + Vector3(0, 0, 30))
	await t.wait(1.5)
	await t.snap("outside")
	await t.stand(gate + Vector3(0.6, 0, Outside.TUNNEL + 4.4), gate + Vector3(1.2, 0, 30))
	await t.snap("outside_near")

## Three of them in view and moving, against none.
static func _frame_time(t: Node, mates: Array[Player], home: Vector3) -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var g: Game = t.g
	g.facility.set_red_lights(true)
	await t.wait(0.5)
	for round_no in 4:
		var there := round_no % 2 == 1
		for i in 4:
			mates[i].body_mesh.visible = there and i > 0
			mates[i].thief.process_mode = Node.PROCESS_MODE_INHERIT if there and i > 0 else Node.PROCESS_MODE_DISABLED
			mates[i].global_position = home + Vector3([0.0, -0.9, 0.0, 0.9][i], 0, -2.2)
		await t.wait(0.3)
		var start := Time.get_ticks_usec()
		var count := 0
		var script := 0.0
		while Time.get_ticks_usec() - start < 2000000:
			for p in mates:
				p.thief._was.z += 0.02
			await t.get_tree().process_frame
			script += Performance.get_monitor(Performance.TIME_PROCESS)
			count += 1
		print("frame %s: %.2f ms, of it scripts %.2f ms, %d draw calls" % ["with three" if there else "with nobody", (Time.get_ticks_usec() - start) / 1000.0 / count, script / count * 1000.0, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	for p in mates:
		p.body_mesh.visible = true
		p.thief.process_mode = Node.PROCESS_MODE_INHERIT
	g.facility.set_red_lights(false)

## The opening scene in company: at the benches, running for the door, and shut in.
static func _opening(t: Node) -> void:
	var g: Game = t.g
	g._begin(9, PackedInt32Array([1, 2, 3, 4]), true)
	g.grain.material.set_shader_parameter("strength", 0.0)
	for when: float in [1.6, 4.2, 5.6, 8.0, 9.9, 13.6, 14.3, 15.2, 16.6, 19.0, 20.8]:
		while g.intro.clock < when:
			await t.get_tree().process_frame
		await RenderingServer.frame_post_draw
		t.get_viewport().get_texture().get_image().save_png(t.out.path_join("together_%04d.png" % int(when * 100)))
	g.to_menu()
	await t.wait(0.1)
