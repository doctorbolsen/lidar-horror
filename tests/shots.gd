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
	g.player.set_process_unhandled_input(false) # ignore the real mouse
	await wait(0.1)

func stand(from: Vector3, at: Vector3) -> void:
	g.player.global_position = from
	g.player.look_at(Vector3(at.x, 0, at.z))
	await wait(0.1)

func _ready() -> void:
	AudioServer.set_bus_mute(0, true)
	add_child(g)
	await snap("menu")
	await begin()
	var f := g.facility
	var b := f.boards[0]
	b.doors[1].closed = true
	g.open_board(b)
	await snap("board")
	g.board.close()
	b.doors[1].closed = false
	var r := f.rooms[0].rect
	await stand(f.cell_pos(r.position), f.cell_pos(r.end - Vector2i.ONE))
	await snap("office")
	await stand(f.cell_pos(r.position + Vector2i.ONE), f.cell_pos(r.position))
	await snap("office2")
	# The entity as the lidar sees it
	var hall := f.cell_pos(f.exit_cell)
	g.monster.global_position = hall + Vector3(0.3, 0, -5)
	g.monster.look_at(hall)
	g.monster.body.walk(0.4, 0.3, false, false)
	g.monster.body.fit_hulls()
	await stand(hall, g.monster.global_position)
	g.player.lidar.spread = 0.4
	scan(9000)
	await snap("entity_scan")
	g.player.lidar.spread = 0.75
	g.player.lidar.mm.visible_instance_count = 0
	# A hallway blast door, scanned while closed and then lit
	var d: BlastDoor = f.blast_doors[0]
	for o in f.blast_doors:
		if f.room_of[o.cells[0]] < 0 and f.room_of[o.cells[1]] < 0:
			d = o
	f.set_blast_door(d.index, true)
	await stand(f.cell_pos(d.cells[0]) * 1.4 - f.cell_pos(d.cells[1]) * 0.4, f.cell_pos(d.cells[1]))
	await wait(1.0)
	scan(6000)
	await snap("door_scan")
	g.player.lidar.mm.visible_instance_count = 0
	f.set_red_lights(true)
	await wait(0.6)
	await snap("door_lit")
	# A furnished room with the entity in it
	for room in f.rooms:
		if room.kind != Facility.Kind.SECURITY and room.rect.get_area() >= 6:
			r = room.rect
	g.monster.global_position = f.cell_pos(r.position + Vector2i.ONE)
	await stand(f.cell_pos(r.position), f.cell_pos(r.end - Vector2i.ONE))
	await wait(0.6)
	await snap("room")
	# Puddle and smoke in the entrance hall
	var start := f.cell_pos(f.exit_cell)
	f.puddles.append(Vector3(start.x, start.z - 4.0, 1.4))
	f._flat(start + Vector3(0, 0.01, -4.0), 1.8, f.puddle_mat, false)
	f._flat(start + Vector3(0, 2.98, -4.0), 1.7, f.caustic_mat, true)
	await stand(start, start + Vector3(0, 0, -8))
	g.player.cam.rotation.x = -0.25
	await wait(0.6)
	g.monster.global_position = start + Vector3(0.6, 0, -6.5)
	g.monster.look_at(start)
	await snap("puddle")
	g.monster.global_position = Vector3(2, 0, 2)
	await stand(start + Vector3(0, 0, -1), start + Vector3(0, 0, -8))
	g.player.cam.rotation.x = 0.5
	await snap("caustics")
	g.player.cam.rotation.x = 0
	g.break_system("ventilation")
	g.message_left = 0
	for n in f.get_children():
		if n is StaticBody3D and n.collision_layer == 8:
			n.global_position = start + Vector3(0, 1.4, -10)
			break
	await stand(start, start + Vector3(0, 0, -8))
	await wait(0.8)
	await snap("smoke")
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	f.set_red_lights(false)
	await wait(2.2)
	print("fps dark ", Engine.get_frames_per_second())
	# Worst case: all dots, alarm beacons moving, puddle mirror, smoke.
	scan(Tuning.LIDAR_MAX_DOTS)
	f.open_exit()
	g.player.cam.rotation.x = -0.2
	await wait(3.0)
	print("fps alarm ", Engine.get_frames_per_second())
	# Being caught
	f.set_red_lights(false)
	g.player.lidar.mm.visible_instance_count = 0
	await wait(2.5)
	g.monster.global_position = g.player.global_position + Vector3(0.2, 0, -1.2)
	g.monster.set_physics_process(true)
	g.catch_player(g.player)
	await wait(0.4)
	await snap("caught")
	get_tree().quit()
