## What a big map costs to draw, and pictures to compare before and after a change.
##   godot --path . --resolution 1920x1080 res://tests/shots.tscn -- FOLDER bench
## prints GPU and CPU milliseconds, draw calls and triangles at the same places each time.
## With `--fixed-fps 60` and a third word, `still`, it takes pictures instead, always the
## same ones: then any difference is the change's doing. A fourth word picks LOW (0) to HIGH (2).
const SEED := 5

static func places(g: Game) -> Array:
	var f := g.facility
	var out := []
	var halls: Array = f.cells.filter(func(c: Vector2i) -> bool: return f.room_of[c] < 0 and not f.tunnels.has(c) and c.y < f.exit_cell.y - 8)
	var mid := halls[halls.size() / 2] as Vector2i
	out.append(["hall", f.cell_pos(mid), _down(f, mid), false])
	out.append(["hall_red", f.cell_pos(mid), _down(f, mid), true])
	var crossing: Vector2i = halls.filter(func(c: Vector2i) -> bool: return f.ways(c).size() >= 4)[0] if halls.any(func(c: Vector2i) -> bool: return f.ways(c).size() >= 4) else mid
	out.append(["crossing_red", f.cell_pos(crossing), _down(f, crossing), true])
	for s: Array in [["office", Facility.Kind.SECURITY], ["generator", Facility.Kind.GENERATOR], ["coolant", Facility.Kind.COOLANT], ["plant", Facility.Kind.PLANT], ["shaft", Facility.Kind.SHAFT]]:
		var found := f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == s[1])
		if found.is_empty():
			continue
		var at: Array = f.cells.filter(func(c: Vector2i) -> bool: return f.rooms.find(found[0]) == f.room_of[c])
		var to := Vector2(found[0].rect.get_center()) - Vector2(at[0])
		for red: bool in [false, true]:
			out.append([s[0] + ("_red" if red else ""), f.cell_pos(at[0]), atan2(-to.x, -to.y), red])
	if f.clone_lab:
		for red: bool in [false, true]:
			out.append(["cloning" + ("_red" if red else ""), f.to_global(f.clone_lab.out_spot), 2.4, red])
	out.append(["vault_red", f.cell_pos(f.lair + f.deck_way), atan2(f.deck_way.x, f.deck_way.y), true])
	out.append(["exit_red", f.cell_pos(f.exit_cell + Vector2i.UP * 2), PI, true])
	out.append(["forest", f.cell_pos(f.exit_cell) + Vector3(0, 0, 9.0), PI, true])
	return out

## The way with the longest view.
static func _down(f: Facility, c: Vector2i) -> float:
	var best := Vector2i.UP
	var most := -1
	for d: Vector2i in Facility.DIRS:
		var n := 0
		while f.room_of.has(c + d * (n + 1)) and f.is_open(c + d * n, c + d * (n + 1)):
			n += 1
		if n > most:
			most = n
			best = d
	return atan2(-best.x, -best.y)

static func run(t: Node) -> void:
	var g: Game = t.g
	var args := OS.get_cmdline_user_args()
	var still := args.has("still")
	var view := g.get_viewport()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(), true)
	g.warning.visible = false
	seed(SEED)
	var from := Time.get_ticks_usec()
	g._begin(SEED, PackedInt32Array([1]), false, Levels.HARD)
	print("map built in %.0f ms" % ((Time.get_ticks_usec() - from) / 1000.0))
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var f := g.facility
	g.monster.set_physics_process(false)
	g.monster.global_position = f.cell_pos(f.lair)
	g.player.set_process_unhandled_input(false)
	g.player.set_physics_process(false)
	g.events.process_mode = Node.PROCESS_MODE_DISABLED
	g.run_time = 100.0
	g.grain.visible = false
	g.tips.close()
	# Dots all over, as after some minutes of play
	g.player.lidar.spread = 0.75
	seed(SEED)
	while g.player.lidar.count < Tuning.LIDAR_MAX_DOTS:
		g.player.global_position = f.cell_pos(f.random_cell())
		g.player.rotation.y = randf() * TAU
		for i in 400:
			g.player.lidar._fire()
	g.player.lidar.beam.visible = false
	for which: int in ([int(args[3])] if args.size() > 3 else [0, 2]):
		Settings.gfx = Graphics.PRESETS[which].duplicate()
		Settings.changed.emit()
		for p: Array in places(g):
			if still: # the same dice for anything that rolls them
				seed(SEED)
			f.outside.visible = p[0] in ["exit_red", "forest"]
			f.set_red_lights(p[3])
			if f.outside.visible:
				f.door.rotation.y = Facility.HATCH_OPEN
			g.message_left = 0.0
			g.player.global_position = p[1]
			g.player.rotation.y = p[2]
			g.player.cam.rotation.x = -0.06
			f.sight.again()
			if still:
				for n: GPUParticles3D in g.find_children("*", "GPUParticles3D", true, false):
					n.use_fixed_seed = true
					n.seed = SEED
					n.restart()
				for i in 40:
					await t.get_tree().process_frame
				await RenderingServer.frame_post_draw
				view.get_texture().get_image().save_png(args[0].path_join("b%d_%s.png" % [which, p[0]]))
				continue
			for i in 30:
				await t.get_tree().process_frame
			var gpu := []
			var cpu := []
			var all := []
			for i in 90:
				var was := Time.get_ticks_usec()
				await t.get_tree().process_frame
				all.append((Time.get_ticks_usec() - was) / 1000.0)
				gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid()))
				cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(view.get_viewport_rid()))
			for a: Array in [gpu, cpu, all]:
				a.sort()
			var of := func(type: int, what: int) -> int: return RenderingServer.viewport_get_render_info(view.get_viewport_rid(), type, what)
			print("%-4s %-14s gpu %5.2f  cpu %5.2f  frame %5.2f  calls %5d + %5d  tris %7d + %7d" % [Graphics.NAMES[which], p[0], gpu[45], cpu[45], all[45],
				of.call(0, 2), of.call(1, 2), of.call(0, 1), of.call(1, 1)])
	print("video memory %.0f MB, buffers %.0f MB, textures %.0f MB" % [Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6,
		Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1e6, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1e6])
