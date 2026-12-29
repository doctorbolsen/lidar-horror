extends Node
## Takes screenshots. Run: godot --path . res://tests/shots.tscn -- /output/folder
var g: Game
var out := OS.get_cmdline_user_args()[0]

func snap(id: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out.path_join(id + ".png"))

func wait(s: float) -> void:
	await get_tree().create_timer(s).timeout

func scan(n: int) -> void:
	for i in n:
		g.player.lidar._fire()

func _ready() -> void:
	seed(4)
	AudioServer.set_bus_mute(0, true)
	g = Game.new()
	add_child(g)
	await wait(0.5)
	await snap("1_menu")
	g.start()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.monster.set_physics_process(false)
	var f := g.facility
	g.player.lidar.spread = 0.75
	var path := f.path_cells(g.player.position, g.monster.position)
	var ahead := f.cell_pos(Vector2i(path[1]))
	g.player.look_at(ahead)
	g.monster.global_position = ahead
	g.monster.look_at(g.player.position)
	await wait(0.1)
	scan(1500)
	await wait(0.1)
	await snap("2_lidar_early")
	scan(9000)
	g.player.radar.ping(ahead)
	await wait(0.1)
	await snap("3_lidar_dense_entity")
	var b := f.boards[0]
	g.player.global_position = f.cell_pos(f.cell_of(b.global_position))
	g.player.look_at(Vector3(b.global_position.x, 0, b.global_position.z))
	g.player.rotate_y(0.7)
	await wait(0.4)
	await snap("4_office")
	g.open_board(b)
	await wait(0.1)
	await snap("5_board")
	g.board.close()
	g.open_hack(f.panels[0])
	await wait(0.2)
	await snap("6_hack")
	g.hack.close()
	for p in f.panels:
		p.destroy()
	g.player.position = f.cell_pos(f.exit_cell)
	g.player.look_at(ahead)
	await wait(0.4)
	await snap("7_escape")
	# Worst case: every dot in use, all red lights on.
	scan(Tuning.LIDAR_MAX_DOTS)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await wait(3.0)
	print("dots ", g.player.lidar.count, "  fps ", Engine.get_frames_per_second())
	get_tree().quit()
