extends Node
## Takes screenshots. Run: godot --path . res://tests/shots.tscn -- /output/folder part
## Parts: looks, kill, fear, new, tour, building, depths, locks, fps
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
	Reach.online = false # talk to nobody outside
	AudioServer.set_bus_mute(0, true)
	g.skip_intro = true
	add_child(g)
	var part := OS.get_cmdline_user_args()[1]
	if has_method("_" + part):
		await call("_" + part)
	else: # tests/view_<name>.gd, with a static func run(t) that uses t.g, t.snap, t.stand...
		await load("res://tests/view_%s.gd" % part).run(self)
	get_tree().quit()

func office(f: Facility) -> Rect2i:
	return f.rooms.filter(func(room: Facility.Room) -> bool: return room.kind == Facility.Kind.SECURITY)[0].rect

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
	var r := office(f)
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
	f._flat(start + Vector3(0, 0.01, -4.0), 1.8, f.puddle_mat)
	await stand(start, start + Vector3(0, 0, -8))
	g.player.cam.rotation.x = -0.25
	await wait(0.6)
	g.monster.global_position = start + Vector3(0.6, 0, -6.5)
	g.monster.look_at(start)
	await snap("puddle")
	g.monster.global_position = Vector3(2, 0, 2)
	await stand(start + Vector3(0, 0, -1), start + Vector3(0, 0, -8))
	g.player.cam.rotation.x = 0.5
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
	# Each way it can go, quick and slow. Run with --fixed-fps 60 for the exact moments.
	g.god = true
	for way in 3:
		for slow: bool in [false, true]:
			await stand(start, start + Vector3(0, 0, -8))
			g.monster.set_physics_process(true)
			g.monster.global_position = start + Vector3(0.2, 0, -1.2)
			g.hunted = 0.0 if slow else 9.0
			g.catch_player(g.player)
			g.kill_way = way
			g.monster.body.seize(g._lying_at(Tuning.KILL_TIME) * Vector3(1, 0, 1), slow, g.kill_side)
			var hit := KillScene.strike(slow)
			var times := [0.05, 0.12, 0.18, 0.24, 0.28, 0.34, 0.42, 0.5, 0.62, 0.78, hit - 0.02, hit + 0.04, hit + 0.08, hit + 0.115, hit + 0.14]
			if slow:
				times.append_array([1.1, 1.3, 1.6])
				times.sort()
			for i in times.size():
				while g.kill_clock < times[i] - 0.001:
					await get_tree().process_frame
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_png(out.path_join("kill_%d%s_%02d_%03d.png" % [way, "s" if slow else "q", i, int(g.kill_clock * 1000)]))
			while g.kill_clock >= 0.0:
				await get_tree().process_frame

## Fear at several strengths, over a lit hall and in the dark, with the grain.
func _fear() -> void:
	await begin()
	var start := g.facility.cell_pos(g.facility.exit_cell)
	await stand(start, start + Vector3(0, 0, -8))
	g.monster.global_position = g.facility.cell_pos(g.facility.lair)
	await wait(0.3)
	await snap("fear_dark")
	scan(5000)
	await snap("fear_dots")
	g.facility.set_red_lights(true)
	g.message_left = 0.0
	g.set_process(false)
	for d: float in [0.0, 0.3, 0.6, 1.0]:
		g.fear.visible = d > 0.0
		(g.fear.material as ShaderMaterial).set_shader_parameter("dread", d)
		g.player.cam.fov = 75.0 - Tuning.DREAD_ZOOM * d
		await snap("fear_%03d" % int(d * 100))

func _new() -> void:
	await begin()
	while g.facility.airlocks.is_empty():
		await begin()
	var f := g.facility
	var third := f.boards[-1]
	g.break_system("ventilation")
	g.message_left = 0
	g.open_board(third)
	await wait(5.5)
	await snap("board_third")
	g.board.close()
	var room := f.cell_pos(f.cell_of(third.global_position))
	g.player.global_position = room
	g.player.look_at(Vector3(third.global_position.x, 0, third.global_position.z))
	await wait(0.2)
	await snap("desk")
	g.god = true
	g._cheat_key(KEY_F2)
	await snap("desk_lit")
	var shaft: Array[Vector2i] = f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.SHAFT)[0].walk
	await stand(f.cell_pos(shaft[0]), f.cell_pos(shaft[-1]))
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
	await stand(f.cell_pos(shaft[0]), f.cell_pos(shaft[-1]))
	g.player.cam.rotation.x = -0.3
	scan(12000)
	await snap("shaft_scan")
	g.player.lidar.mm.visible_instance_count = 0
	f.overload(1.0)
	await wait(0.25)
	await snap("shaft_flash")

## The building with the debug lights on, then the same places as you would meet them.
func _tour() -> void:
	seed(5)
	await begin()
	var f := g.facility
	g.god = true
	g._cheat_key(KEY_F2)
	g.message_left = 0.0
	for kind: int in [Facility.Kind.GENERATOR, Facility.Kind.SHAFT, Facility.Kind.COOLANT, Facility.Kind.LOBBY, Facility.Kind.LAB, Facility.Kind.SERVERS, Facility.Kind.STORAGE, Facility.Kind.PLANT, Facility.Kind.SECURITY]:
		var found := f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == kind)
		if found.is_empty():
			continue
		var room: Facility.Room = found[0]
		var a: Vector2i = room.walk[0] if room.walk else room.rect.position
		var b: Vector2i = room.walk[2] if room.walk else room.rect.end - Vector2i.ONE
		var id := Facility.KIND_NAMES[kind].to_lower()
		await stand(f.cell_pos(a), f.cell_pos(b))
		await snap("t_" + id)
		if kind == Facility.Kind.COOLANT:
			g._cheat_key(KEY_F2)
			await wait(1.0)
			await snap("t_coolant_dark")
			g._cheat_key(KEY_F2)
	var n := 0
	for c in f.cells: # straight pieces of hallway
		if n >= 5 or f.room_of[c] >= 0 or f.tunnels.has(c) or c.y > Facility.GH - 9:
			continue
		for d: Vector2i in Facility.DIRS:
			if range(1, 4).all(func(i: int) -> bool: return f.room_of.get(c + d * i, 0) < 0 and f.is_open(c + d * (i - 1), c + d * i)):
				await stand(f.cell_pos(c), f.cell_pos(c + d))
				await snap("t_hall%d" % n)
				n += 1
				break
	var t: Vector2i = f.tunnels.keys()[0]
	var way: Vector2i = f.tunnels[t]
	await stand(f.cell_pos(t - way), f.cell_pos(t))
	await snap("t_tunnel_mouth")
	await stand(f.cell_pos(t) - Vector3(way.x, 0, way.y) * 1.5, f.cell_pos(t + way))
	await snap("t_tunnel")
	var e := f.cell_pos(f.exit_cell)
	# The entity on each surface of the entrance hall, by lidar and by light
	var m := g.monster
	m.global_position = e + Vector3(0, 0, -5.5)
	m.rotation.y = PI
	for v: Array in [["floor", 0.0, 0.0], ["ceiling", PI, 0.0], ["wall", PI / 2, 1.72]]:
		m.body.climb = v[1]
		m.body.wall_gap = v[2]
		for i in 30:
			m.body.walk(0.03, 0.016, false, v[0] == "ceiling")
		await stand(e, m.global_position)
		g.player.cam.rotation.x = 0.12 if v[0] == "ceiling" else -0.05
		await snap("t_on_" + v[0])
		g._cheat_key(KEY_F2)
		m.body.fit_hulls()
		await wait(0.1)
		g.player.lidar.spread = 0.5
		scan(9000)
		await snap("t_on_%s_scan" % v[0])
		g.player.lidar.mm.visible_instance_count = 0
		g._cheat_key(KEY_F2)
	g.player.cam.rotation.x = 0.0
	m.global_position = f.cell_pos(f.lair)
	await stand(e + Vector3(0, 0, -2.5), e)
	await snap("t_exit")
	f.open_exit()
	await wait(3.2)
	await snap("t_exit_open")

## Frame rates, on their own: run nothing else at the same time.
func _fps() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await wait(3.0)
	print("fps title ", Engine.get_frames_per_second())
	g.skip_intro = false
	seed(5)
	g.start()
	for t: float in [2.6, 16.0]:
		while g.intro.clock < t:
			await get_tree().process_frame
		print("fps opening at %d s  %d" % [t, Engine.get_frames_per_second()])
	g.skip_intro = true
	seed(5)
	await begin()
	var cold: Rect2i = g.facility.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.COOLANT)[0].rect
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var f := g.facility
	var shaft: Array[Vector2i] = f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.SHAFT)[0].walk
	var start := f.cell_pos(f.exit_cell)
	for where: Array in [["hall", start, start + Vector3(0, 0, -8)], ["shaft", f.cell_pos(shaft[0]), f.cell_pos(shaft[-1])], ["office", f.cell_pos(office(f).position), f.cell_pos(office(f).end)], ["generator", f.cell_pos(f.generator_room().walk[0]), f.cell_pos(f.generator_room().walk[2])], ["coolant", f.cell_pos(cold.position), f.cell_pos(cold.end - Vector2i.ONE)]]:
		await stand(where[1], where[2])
		for mode: String in ["dark", "alarm", "god"]:
			f.set_red_lights(mode == "alarm")
			g.god = true
			if g.bright != (mode == "god"):
				g._cheat_key(KEY_F2)
			await wait(1.6)
			print("fps %s %s %d   draws %d" % [where[0], mode, Engine.get_frames_per_second(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	f.open_exit()
	await stand(start, start + Vector3(0, 0, 8))
	await wait(4.5)
	print("fps way out, alarm  ", Engine.get_frames_per_second())
	await stand(start + Vector3(0, 0, 7), start + Vector3(0, 0, 18))
	await wait(1.6)
	print("fps outside  ", Engine.get_frames_per_second())

## Offices from inside and from next door, the coolant room, a tunnel, the entity's
## chamber, all as you would meet them and then by lidar.
func _building() -> void:
	seed(5)
	await begin()
	var f := g.facility
	var lit := f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind in [Facility.Kind.SECURITY, Facility.Kind.COOLANT])
	for i in lit.size():
		var r: Rect2i = lit[i].rect
		await stand(f.cell_pos(r.position), f.cell_pos(r.end - Vector2i.ONE))
		g.player.cam.rotation.x = -0.25
		await snap("b_lit%d" % i)
		g.player.cam.rotation.x = 0.0
		var n := 0
		for c in f.cells: # the other side of every wall
			if r.has_point(c) or n >= 4:
				continue
			for d: Vector2i in Facility.DIRS:
				if r.has_point(c + d) and not f.is_open(c, c + d) and not f.tunnels.has(c):
					var way := Vector3(d.x, 0, d.y)
					await stand(f.cell_pos(c) - way * 0.8 + way.cross(Vector3.UP) * 1.2, f.cell_pos(c) + way * 1.5)
					await wait(0.3)
					await snap("b_lit%d_outside%d" % [i, n])
					n += 1
					break
		for c in f.cells: # and through its doorway
			for d: Vector2i in Facility.DIRS:
				if r.has_point(c + d) and not r.has_point(c) and f.is_open(c, c + d):
					var way := Vector3(d.x, 0, d.y)
					await stand(f.cell_pos(c) - way * 0.8 + way.cross(Vector3.UP) * 1.4, f.cell_pos(c) + way * 2.0)
					await wait(0.3)
					await snap("b_lit%d_door" % i)
	g.monster.global_position = f.cell_pos(f.exit_cell) # out of the picture
	var views := {}
	var t: Vector2i = f.tunnels.keys()[0]
	var along := Vector3(f.tunnels[t].x, 0, f.tunnels[t].y)
	views["tunnel"] = [f.cell_pos(t) - along * 1.5, f.cell_pos(t) + along * 4.0]
	views["mouth"] = [f.cell_pos(t) - along * 4.5, f.cell_pos(t)]
	var lair := f.cell_pos(f.lair)
	for i in 4:
		var a := i * PI / 2
		views["lair%d" % i] = [lair + Vector3(cos(a), 0, sin(a)) * 4.4, lair + Vector3(cos(a + 0.5), 0, sin(a + 0.5)) * -3.0]
	var out := Vector3(f.deck_way.x, 0, f.deck_way.y)
	views["deck_in"] = [lair + out * 8.4, lair]
	views["deck_along"] = [lair + out * 8.4 + out.cross(Vector3.UP) * 4.5, lair + out * 7.4]
	views["deck_from_chamber"] = [lair + out * 1.0, lair + out * 8.0]
	views["breach"] = [lair + (f.cell_pos(f.breach) - lair) * Vector3(1, 0, 0.1), f.cell_pos(f.breach)]
	views["tracker"] = [lair + Vector3(0.6, 0, 0.6), f.tracker_spot]
	for id: String in views:
		await stand(views[id][0], views[id][1])
		g.player.cam.rotation.x = 0.35 if id == "breach" else 0.0
		g.god = true
		g._cheat_key(KEY_F2)
		await wait(0.2)
		await snap("b_%s_seen" % id)
		scan(12000)
		await snap("b_%s_dots" % id)
		g._cheat_key(KEY_F2)
		await snap("b_%s_dark" % id)
		g.player.lidar.mm.visible_instance_count = 0
		g.player.lidar.count = 0
		g.player.lidar.next = 0

## Every kind of panel lock, part way through.
func _locks() -> void:
	await begin()
	for kind: int in HackUI.Kind.values():
		var p := g.facility.panels[0]
		p.puzzle = kind as HackUI.Kind
		g.open_hack(p)
		await wait(0.65 if kind == HackUI.Kind.MEMORY else 1.0)
		if kind == HackUI.Kind.TUMBLER: # one wheel down, the next one near
			g.hack.dial = g.hack.gate
			g.hack.press()
			g.hack.dial = g.hack.gate - 11.0
			Input.action_press("right")
			await wait(0.7)
		await snap("lock_%d" % kind)
		Input.action_release("right")
		g.hack.close()

## The title screen, the opening scene, and what is outside.
func _story() -> void:
	await wait(4.0)
	await snap("y_title")
	g.title.age = Title.CYCLE - 1.9 + 0.6
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join("y_title_guest.png"))
	g.skip_intro = false
	seed(3)
	g.start()
	for t: float in [1.5, 3.4, 6.0, 9.4, 10.5, 11.3, 12.5, 13.3, 14.4, 15.6, 17.2, 18.1, 18.35, 18.6, 19.4, 20.6, 22.1, 25.9, 26.2, 26.7]:
		while g.intro and g.intro.clock < t:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("y_intro_%04d.png" % int(t * 100)))
	while g.intro:
		await get_tree().process_frame
	await snap("y_start")
	g.monster.set_physics_process(false)
	g.player.set_process_unhandled_input(false)
	g.player.set_physics_process(false)
	var f := g.facility
	var e := f.cell_pos(f.exit_cell)
	f.open_exit()
	g.player.lidar.mm.visible_instance_count = 0
	await stand(e + Vector3(0, 0, -3), e + Vector3(0, 0, 9))
	await wait(3.2)
	await snap("y_way_out")
	await stand(e + Vector3(0, 0, 5.0), e + Vector3(0, 0, 9))
	await snap("y_mouth")
	g.escaping = true
	g.player.global_position = e + Vector3(0, 0, 2 + Tuning.WAY_OUT + 0.1)
	await wait(1.0)
	await snap("y_won1")
	await wait(5.0)
	await snap("y_won2")

## The echo test chamber, and the building's lights overloaded.
func _depths() -> void:
	seed(5)
	await begin()
	var f := g.facility
	g.god = true
	g._cheat_key(KEY_F2)
	g.message_left = 0.0
	var still: Rect2i = f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.ANECHOIC)[0].rect
	var views := {"echo": [still.position, still.end - Vector2i.ONE]}
	for id: String in views:
		await stand(f.cell_pos(views[id][0]), f.cell_pos(views[id][1]))
		await snap("d_" + id + "_seen")
		g._cheat_key(KEY_F2)
		g.player.lidar.mm.visible_instance_count = 0
		g.player.lidar.count = 0
		g.player.lidar.next = 0
		scan(9000)
		await snap("d_" + id + "_dots")
		g.player.lidar.mm.visible_instance_count = 0
		f.set_red_lights(true)
		await wait(0.2)
		await snap("d_" + id + "_red")
		f.set_red_lights(false)
		g._cheat_key(KEY_F2)
		g.player.cam.rotation.x = 0.0
	# The entity, stunned
	g._cheat_key(KEY_F2)
	var hall := f.exit_cell + Vector2i.UP * 2
	await stand(f.cell_pos(hall), f.cell_pos(hall + Vector2i.UP))
	g.monster.global_position = f.cell_pos(hall + Vector2i.UP)
	g.monster.rotation.y = PI
	g.player.cam.rotation.x = -0.25
	g.monster.stun(5.0)
	f.set_red_lights(true)
	await wait(1.2)
	await snap("d_stunned")
