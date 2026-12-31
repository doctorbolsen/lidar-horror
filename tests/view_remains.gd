extends RefCounted
## A caught teammate: the body, what is left once it has been picked up, the sack on the
## floor and on somebody's back, what your own screen shows, and waiting in the tank.
const Help := preload("res://tests/clone_help.gd")

static func run(t: Node) -> void:
	seed(5)
	var g: Game = t.g
	g._begin(9, PackedInt32Array([1, 2, 3, 4]), false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.tips.close()
	g.events.timer = 1e9
	g.set_physics_process(false)
	g.monster.set_physics_process(false)
	g.player.set_process_unhandled_input(false)
	for p: Player in g.players.values():
		p.set_physics_process(false)
	Help.machine(g)
	var f := g.facility
	var home := f.cell_pos(f.exit_cell)
	var a: Player = g.players[2]
	var b: Player = g.players[3]
	a.global_position = home + Vector3(0.2, 0, -4.0)
	b.global_position = home + Vector3(-0.8, 0, -6.5)
	g.players[4].global_position = f.cell_pos(f.lair)
	await t.stand(home + Vector3(0, 0, -2.2), a.global_position)
	g.monster.global_position = a.global_position + Vector3(0, 0, -1.2)
	g.catch_player(a)
	await t.wait(3.5)
	g.monster.global_position = f.cell_pos(f.lair)
	g.player.cam.rotation.x = -0.6
	g.message_left = 0.0
	await _each(t, "body")
	g.take_remains(g.player, 2)
	g.player.lidar.load_dots(PackedVector3Array())
	await t.wait(0.5)
	await _each(t, "carrying")
	g.carried = {3: 2}
	b.global_position = home + Vector3(0.1, 0, -4.2)
	g.player.lidar.load_dots(PackedVector3Array())
	g.player.cam.rotation.x = -0.15
	for v: Array in [["behind", 0.0], ["side", 1.3], ["front", 2.7]]:
		b.rotation.y = v[1]
		await t.wait(0.4)
		await _lit(t, "worn_" + v[0])
	b.crouching = true
	b.rotation.y = 0.5
	await t.wait(0.6)
	await _lit(t, "worn_crouched")
	b.crouching = false
	b.global_position = a.global_position + Vector3(0.0, 0, 0.6)
	g._drop_remains(b)
	b.global_position = home + Vector3(-0.8, 0, -9.0)
	await t.stand(g.remains[2].global_position + Vector3(0.2, 0, 1.3), g.remains[2].global_position)
	g.player.cam.rotation.x = -0.85
	g.player.cam.position.y = 1.4
	await t.wait(0.2)
	await _each(t, "sack")
	g.player.lidar.load_dots(PackedVector3Array())
	g.player.cam.fov = 30.0
	g.player.cam.look_at(g.remains[2].global_position)
	g.set_process(false)
	g.player.cam.fov = 30.0
	await _lit(t, "sack_near")
	g.set_process(true)
	# In the tank yourself
	await t.stand(home, home + Vector3(0, 0, -8))
	g.catch_player(g.player)
	await t.wait(4.0)
	b.global_position = home + Vector3(0, 0, -3)
	b.rotation.y = 0.0
	g.watch(b)
	t.scan(9000)
	g.message_left = 0.0
	g.remains[1].queue_free()
	g.remains.erase(1)
	g.carried[3] = 1
	b.global_position = Help.at_control(g)
	g.feed_tank(b)
	b.global_position = home + Vector3(0, 0, -3)
	await t.wait(0.5)
	g.player.lidar.load_dots(g._own_dots)
	for left: float in [43.0, 8.0]:
		g.tank_left = left
		await t.snap("tank_%d" % left)
	g.tank_left = 0.01
	await t.wait(0.5)
	await t.snap("back")
	# And the map of it
	g.run_time = 90.0
	g.record.ends[-1].back = 60.0
	for i in 60:
		g.player.global_position = home + Vector3(0, 0, -0.4 * i)
		g.record.step(1, g.player.global_position, 60.0 + i * 0.5)
	for p: Player in g.living():
		g.catch_player(p)
	g.recap.clock = 60.0
	g.recap.flip()
	g.recap.age = 60.0
	await t.wait(0.5)
	await t.snap("map")

static func _lit(t: Node, id: String) -> void:
	var g: Game = t.g
	g.god = true
	g._cheat_key(KEY_F2)
	g.hud.visible = false
	await t.snap(id)
	g.hud.visible = true
	g._cheat_key(KEY_F2)
	g.god = false

## By plain light, by the alarm, and by lidar, which is how it is met.
static func _each(t: Node, id: String) -> void:
	var g: Game = t.g
	await _lit(t, id + "_lit")
	g.facility.set_red_lights(true)
	await t.wait(0.7)
	await t.snap(id + "_red")
	g.facility.set_red_lights(false)
	await t.wait(0.7)
	g.player.lidar.spread = 0.6
	t.scan(6000)
	await t.snap(id + "_dots")
