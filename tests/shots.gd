extends Node
## Takes screenshots. Run: godot --path . res://tests/shots.tscn -- /output/folder part
## Parts: looks, kill, new, fps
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
	await call("_" + OS.get_cmdline_user_args()[1])
	get_tree().quit()

func _looks() -> void:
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

func _kill() -> void:
	await begin()
	var start := g.facility.cell_pos(g.facility.exit_cell)
	await stand(start, start + Vector3(0, 0, -8))
	g.monster.global_position = start + Vector3(0.6, 0, -4.5)
	g.monster.look_at(start)
	g.monster.state = Monster.S.CHASE
	g.facility.set_red_lights(true)
	for i in 80:
		g.monster.body.walk(0.07, 0.016, true, false)
		await get_tree().process_frame
	await snap("dread")
	g.facility.set_red_lights(false)
	g.monster.global_position = start + Vector3(0.2, 0, -1.2)
	g.monster.set_physics_process(true)
	g.catch_player(g.player)
	for t: float in [0.12, 0.5, 0.95, 1.38, 1.5, 1.62, 1.7, 1.76]:
		while g.kill_clock < t:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("kill_%03d.png" % int(t * 100)))

func _new() -> void:
	await begin()
	while g.facility.airlocks.is_empty():
		await begin()
	var f := g.facility
	var third := f.boards[2]
	f.plates[0].quiet_for = 5.0
	g.break_system("ventilation")
	g.message_left = 0
	g.open_board(third)
	await wait(5.5)
	await snap("board_sensors")
	g.board.close()
	var room := f.cell_pos(f.cell_of(third.global_position))
	g.player.global_position = room
	g.player.look_at(Vector3(third.global_position.x, 0, third.global_position.z))
	await wait(0.2)
	await snap("desk")
	g.god = true
	g._cheat_key(KEY_F2)
	await snap("desk_lit")
	var shaft: Rect2i = f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.SHAFT)[0].rect
	await stand(f.cell_pos(shaft.position), f.cell_pos(shaft.end - Vector2i.ONE))
	g.player.cam.rotation.x = -0.3
	await snap("shaft_lit")
	g.player.cam.rotation.x = 0
	await stand(f.cell_pos(f.lair + Vector2i.ONE), f.cell_pos(f.lair))
	await snap("lair_lit")
	var hall := Vector2i.ZERO
	for c in f.cells:
		if f.room_of[c] < 0 and range(4).all(func(i: int) -> bool: return f.room_of.get(c + Vector2i.UP * i, 0) < 0 and (i == 0 or f.is_open(c + Vector2i.UP * i, c + Vector2i.UP * (i - 1)))) and c.y < Facility.GH - 9:
			hall = c
	await stand(f.cell_pos(hall), f.cell_pos(hall + Vector2i.UP))
	await snap("hall_lit")
	var lock: Array = f.airlocks[0]
	await stand(f.cell_pos(lock[0]), lock[2].global_position)
	await snap("airlock_lit")
	g._cheat_key(KEY_F2)
	g.god = false
	await stand(f.cell_pos(shaft.position), f.cell_pos(shaft.end - Vector2i.ONE))
	g.player.cam.rotation.x = -0.3
	scan(12000)
	await snap("shaft_scan")
	g.player.lidar.mm.visible_instance_count = 0
	f.flash([f.zone_of(shaft.position)])
	await wait(0.25)
	await snap("shaft_flash")

## Frame rates, on their own: run nothing else at the same time.
func _fps() -> void:
	await begin()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var f := g.facility
	var shaft: Rect2i = f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.SHAFT)[0].rect
	var start := f.cell_pos(f.exit_cell)
	for where: Array in [["hall", start, start + Vector3(0, 0, -8)], ["shaft", f.cell_pos(shaft.position), f.cell_pos(shaft.end - Vector2i.ONE)], ["office", f.cell_pos(f.rooms[0].rect.position), f.cell_pos(f.rooms[0].rect.end)]]:
		await stand(where[1], where[2])
		for mode: String in ["dark", "alarm", "god"]:
			f.set_red_lights(mode == "alarm")
			g.god = true
			if g.bright != (mode == "god"):
				g._cheat_key(KEY_F2)
			await wait(1.6)
			print("fps %s %s %d   draws %d" % [where[0], mode, Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
