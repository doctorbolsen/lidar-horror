extends Node
## Takes screenshots. Run: godot --path . res://tests/shots.tscn -- /output/folder
var g := Game.new()
var out := OS.get_cmdline_user_args()[0]

func snap(id: String) -> void:
	await wait(0.1)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(id + ".png"))

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func scan(n: int) -> void:
	for i in n:
		g.player.lidar._fire()

func begin() -> void:
	g.start()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.monster.set_physics_process(false)
	g.message_left = 0.0
	g.player.lidar.spread = 0.75
	await wait(0.1)

func stand(from: Vector3, at: Vector3) -> void:
	g.player.global_position = from
	g.player.look_at(Vector3(at.x, 0, at.z))
	await wait(0.1)

func _ready() -> void:
	AudioServer.set_bus_mute(0, true)
	add_child(g)
	await snap("menu")
	for i in 4: # four different buildings, as seen on an office board
		await begin()
		g.open_board(g.facility.boards[0])
		await snap("plan%d" % i)
		g.board.close()
	var f := g.facility
	# Office
	var r := f.rooms[0].rect
	await stand(f.cell_pos(r.position), f.cell_pos(r.end - Vector2i.ONE))
	await snap("office")
	# A furnished room, scanned then lit
	for room in f.rooms:
		if room.kind != Facility.Kind.SECURITY and room.rect.get_area() >= 6:
			r = room.rect
	await stand(f.cell_pos(r.position), f.cell_pos(r.end - Vector2i.ONE))
	g.monster.global_position = f.cell_pos(r.end - Vector2i.ONE)
	scan(9000)
	for p in f.panels:
		g.player.radar.mark(p.global_position, 20, Color(1.0, 0.75, 0.2), "PANEL")
	await snap("room_dark")
	f.set_red_lights(true)
	await snap("room_flicker")
	f.set_red_lights(false)
	# Smoke and puddles down the entrance hall
	var start := f.cell_pos(f.exit_cell)
	g.break_system("ventilation")
	g.message_left = 0
	f.puddles.append(Vector3(start.x, start.z - 3.5, 1.2))
	for n in f.get_children():
		if n is StaticBody3D and n.collision_layer == 8:
			n.global_position = start + Vector3(0, 1.4, -9)
			break
	await stand(start, start + Vector3(0, 0, -8))
	scan(9000)
	await snap("smoke_puddle")
	# Worst case for the graphics card: all dots, all lights, all smoke.
	scan(Tuning.LIDAR_MAX_DOTS)
	f.open_exit()
	await snap("smoke_alarm")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await wait(2.5)
	print("fps ", Engine.get_frames_per_second())
	get_tree().quit()
