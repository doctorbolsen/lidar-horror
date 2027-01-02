extends RefCounted
## The CUSTOMISE page, the names on the screen, and the map at the end with eight players.
## The trail effect and the locked entries in some of them are made up: there are none yet.

const WHO := [["Ada", "red"], ["Żółw", "white"], ["WWWWWWWWWWWWWWWW", "blue"], ["", "orange"], ["Mara", "pink"], ["mara", "pink"], ["a name this long", "green"], ["Ünal", "cyan"]]

static func run(t: Node) -> void:
	var g: Game = t.g
	var c := g.customise
	await t.wait(2.0)
	c.open()
	await t.snap("c_empty")
	Settings.called = "Mara"
	Settings.hue = "pink"
	c._write()
	await t.snap("c_typing")
	c._done(true)
	c._go(CustomiseUI.Part.HUE)
	await t.snap("c_hue")
	Pad.active = true
	c._write()
	await t.snap("c_pad")
	Pad.active = false
	c.close()
	_make_up(c.glass.material)
	c.open()
	c._go(CustomiseUI.Part.HUE)
	c._look_at(9)
	await t.snap("c_locked")
	c._go(CustomiseUI.Part.TRAIL)
	c._look_at(1)
	await t.wait(1.0)
	await t.snap("c_trail")
	t.get_window().size = Vector2i(1920, 1080)
	await t.wait(0.4)
	await t.snap("c_big")
	t.get_window().size = Vector2i(1280, 720)
	await t.wait(0.4)
	c.close()
	Feats.done["cecil"] = 1
	seed(5)
	# In a run
	Settings.called = WHO[0][0]
	Settings.hue = WHO[0][1]
	g._begin(9, PackedInt32Array([1, 2, 3, 4, 5, 6, 7, 8]), false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	g.tips.close()
	g.events.timer = 1e9
	g.set_physics_process(false)
	g.monster.set_physics_process(false)
	g.player.set_process_unhandled_input(false)
	for i in range(1, 8):
		g.profiles._who[i + 1] = Profiles.checked([WHO[i][0], WHO[i][1], "test" if i == 6 else ""])
	var f := g.facility
	var home := f.cell_pos(f.exit_cell)
	for p: Player in g.players.values():
		p.set_physics_process(false)
		if p != g.player:
			p.global_position = home + Vector3((p.number - 5) * 1.1, 0, -4.0 - p.number * 1.3)
	await t.stand(home + Vector3(0, 0, 1.5), home + Vector3(0, 0, -8))
	for id in [3, 7]:
		g.catch_player(g.players[id])
	g.ping_team()
	await t.snap("r_ping")
	g.watch(g.players[5])
	g.player.alive = false
	g.dead_for = 60.0
	g.message_left = 0.0
	await t.wait(0.3)
	await t.snap("r_watching")
	g.player.alive = true
	g.watched = null
	await _map(t)

static func _map(t: Node) -> void:
	var g: Game = t.g
	var f := g.facility
	g.record = RunLog.new()
	for cell in f.cells:
		if randf() < 0.8:
			for i in 60:
				g.record.add(f.cell_pos(cell) + Vector3(randf_range(-1.9, 1.9), randf_range(0, 2.5), [-1.9, 1.9].pick_random()), RunLog.WALL, randf_range(0, 300))
	g.run_time = 300.0
	for id: int in g.players.keys() + [RunLog.IT]:
		var at := f.cell_pos(f.exit_cell if id else f.lair)
		var time := 0.0
		var off := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1))
		while time < 300.0:
			for q in f.route(at, f.cell_pos(f.random_cell())):
				var to := f.cell_pos(Vector2i(q)) + off
				for k in 4:
					at = at.lerp(to, (k + 1) / 4.0) if k else at.lerp(to, 0.25)
					g.record.step(id, at, minf(time, 300.0))
					time += 0.9
		if id:
			g.players[id].global_position = at
		else:
			g.monster.global_position = at
	g.player.alive = true
	for id in [1, 3, 5, 6]:
		g.record.gone(g.players[id], false, 250.0 + id * 5)
	g._player_gone(8)
	g._finish(false)
	_make_up(null, g.recap)
	g.recap.clock = 60.0
	g.recap.flip()
	g.recap.age = 3.0
	await t.wait(0.2)
	await t.snap("e_early")
	g.recap.age = 10.0
	await t.wait(0.2)
	await t.snap("e_half")
	g.recap.age = 20.0
	await t.wait(0.2)
	await t.snap("e_full")
	# Alone
	Settings.called = ""
	g.start()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for i in 40:
		g.record.step(1, g.facility.cell_pos(g.facility.exit_cell) + Vector3(0, 0, -i * 0.5), i)
	g.run_time = 40.0
	g._finish(false)
	g.recap.clock = 60.0
	g.recap.flip()
	g.recap.age = 20.0
	await t.wait(0.2)
	await t.snap("e_alone")

## An effect as somebody would add one: a line in the list, and a line in the shader.
static func _make_up(mat: ShaderMaterial, map: Recap = null) -> void:
	const LINE := "if (effect == 1) { float s = step(0.5, fract(along * 0.35 - now * 0.4)); return vec4(mix(ink, vec3(1.0), 0.4), s * 0.8 * (1.0 - abs(across))); }\n\treturn vec4(0.0);"
	var look: String = load("res://shaders/trail_effects.gdshaderinc").code.replace("return vec4(0.0);", LINE)
	for m: ShaderMaterial in ([mat] if mat else map.trail_mats as Array):
		var s := Shader.new()
		s.code = m.shader.code.replace('#include "res://shaders/trail_effects.gdshaderinc"', look)
		m.shader = s
	if mat:
		Profiles.hues.append(["test", "TEST", Color(0.5, 0.2, 0.9), ""])
		Profiles.hues.append(["test2", "TEST", Color(0.5, 0.9, 0.9), "ratman"])
		Profiles.trails.append(["test", "TEST", "cecil"])
