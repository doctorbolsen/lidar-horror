## The graphics options, what is left out by itself, the warning, and the best times.
static func run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var o := g.options
	var view := g.get_viewport()
	var env := g.look_env
	var lamp: Light3D = g.facility.lamps[0]
	g.to_menu()
	# The page
	o.open(OptionsUI.Page.OPTIONS)
	o.choice = 1
	t.press(KEY_ENTER)
	t.check(o.page == OptionsUI.Page.GRAPHICS and Graphics.preset(Settings.gfx) == 2, "GRAPHICS opens, on HIGH")
	t.press(KEY_LEFT)
	t.check(Graphics.preset(Settings.gfx) == 1 and view.scaling_3d_scale < 0.9, "MEDIUM draws fewer pixels")
	t.press(KEY_LEFT)
	t.press(KEY_LEFT)
	t.check(Graphics.preset(Settings.gfx) == 0 and not env.volumetric_fog_enabled and env.fog_enabled, "LOW has no haze, and it still gets darker with distance")
	t.check(Graphics.PRESETS[2].scale == 1.0 and Graphics.HIGH.haze, "and the presets themselves stay as they are")
	for i in o.rows():
		var id := o._line(i)
		if id.begins_with("gfx:"):
			o.choice = i
			var was := OptionsUI.is_on(id)
			t.press(KEY_ENTER)
			t.check(OptionsUI.is_on(id) != was, "%s switches" % id)
	t.check(Graphics.preset(Settings.gfx) == -1, "that is none of the three")
	o.choice = 0
	t.press(KEY_ENTER)
	t.press(KEY_RIGHT)
	t.press(KEY_RIGHT)
	t.check(Graphics.preset(Settings.gfx) == 2 and view.scaling_3d_scale == 1.0 and env.volumetric_fog_enabled and not env.fog_enabled, "back to HIGH")
	t.press(KEY_ESCAPE)
	t.check(o.page == OptionsUI.Page.OPTIONS and o.choice == 1, "Esc goes back to its row")
	o.close()
	# Kept, and nonsense thrown out
	var file := OS.get_temp_dir().path_join("detection-gfx-%d.cfg" % OS.get_process_id())
	Settings.gfx = Graphics.PRESETS[0].duplicate()
	Settings.best = {0: 100.5, 101: 250.0}
	Settings.save(file)
	Settings.gfx = Graphics.HIGH.duplicate()
	Settings.best = {}
	Settings.load_file(file)
	t.check(Graphics.preset(Settings.gfx) == 0 and Settings.best_time(0, false) == 100.5 and Settings.best_time(1, true) == 250.0, "saved and loaded again")
	var bad := ConfigFile.new()
	bad.set_value("settings", "gfx", {"scale": 0.0, "haze": "no", "other": 3})
	bad.set_value("settings", "best", {9: 3.0, "x": 1.0, 1: -4.0, 2: 77.0, 4: 88.0})
	bad.save(file)
	Settings.load_file(file)
	t.check(Settings.gfx.scale == Graphics.LEAST and Settings.gfx.haze == true and Settings.gfx.size() == Graphics.HIGH.size() and Settings.best == {2: 77.0, 101: 88.0}, "nonsense in the file is ignored, and co-op times from before COMPLEX are kept")
	DirAccess.remove_absolute(file)
	Settings.gfx = Graphics.HIGH.duplicate()
	Settings.best = {}
	Settings.save()
	# What is left out in the dark
	g.choose_level(Levels.MEDIUM)
	await t.fresh()
	var f := g.facility
	g.monster.set_physics_process(false)
	g.player.set_physics_process(false)
	var dark: Array = f.cells.filter(func(c: Vector2i) -> bool: return f.room_of[c] < 0 and not f.lit_near(f.cell_pos(c)) and f.cell_pos(c).distance_to(f.cell_pos(f.exit_cell)) > 40.0)
	var left := 0
	for i in range(0, dark.size(), maxi(1, dark.size() / 12)):
		g.player.global_position = f.cell_pos(dark[i])
		await t.frames(12)
		left += 0 if env.ssao_enabled else 1
	t.check(left > 0, "no shading where no lamp is lit (%d places)" % left)
	f.set_red_lights(true)
	await t.frames(12)
	t.check(env.ssao_enabled, "and there it is once the lamps come on")
	lamp = f.lamps[0]
	for l: Light3D in f.lamps:
		var d := l.global_position.distance_to(g.player.cam.global_position)
		if d < Graphics.SOFT_NEAR and l.light_size < 0.2 or d > Graphics.SOFT_FAR and l.light_size > 0.0:
			t.check(false, "a lamp at %.1f m has soft edges of %.2f" % [d, l.light_size])
	t.check(f.lamps.any(func(l: Light3D) -> bool: return l.light_size == 0.0), "far lamps have sharp shadows")
	# Its shadow
	var m := g.monster
	var hidden := 0
	var wrong := 0
	for i in range(0, f.cells.size(), 5):
		m.global_position = f.cell_pos(f.cells[i])
		var by := f.sight.shadow_seen(m.global_position)
		hidden += 0 if by else 1
		if not by: # nothing in view may be in a straight, open line with it
			for id: int in f.sight.seen:
				var c := Vector2i(id % 1000 - 50, id / 1000 - 50)
				var to := f.cell_pos(c) + Vector3.UP
				if to.distance_to(m.global_position) < 11.0 and f.cells.has(c) and g.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(m.global_position + Vector3.UP, to, 1)).is_empty():
					wrong += 1
	t.check(hidden > 10 and wrong == 0, "no shadow from the entity where none could be seen (%d places, %d wrong)" % [hidden, wrong])
	m.global_position = g.player.global_position + Vector3(0, 0, -2)
	await t.frames(12)
	t.check(m.find_children("*", "GeometryInstance3D", true, false).any(func(n: GeometryInstance3D) -> bool: return n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON), "but near you it has one")
	Settings.gfx.soft = false
	Settings.save()
	t.check(f.lamps.all(func(l: Light3D) -> bool: return l.light_size == 0.0 and l.shadow_enabled), "without soft shadows they still have shadows")
	Settings.gfx.soft = true
	Settings.save()
	# Best times
	g.run_time = 300.0
	await _out(t, g)
	t.check(g.new_best and Settings.best_time(Levels.MEDIUM, false) == 300.0, "the first way out is the best")
	t.check(Settings.best_time(Levels.MEDIUM, true) == 0.0 and Settings.best_time(Levels.EASY, false) == 0.0, "for that difficulty, alone")
	await t.fresh()
	t.check(not g.new_best, "a new run has yet to earn it")
	g.run_time = 400.0
	await _out(t, g)
	t.check(not g.new_best and Settings.best_time(Levels.MEDIUM, false) == 300.0, "a slower one is not")
	await t.fresh()
	g.run_time = 200.0
	g._finish(false)
	t.check(Settings.best_time(Levels.MEDIUM, false) == 300.0, "nor is dying quickly")
	await t.fresh()
	g.to_menu()
	g.mode = Game.Mode.PRACTICE
	await t.fresh()
	g.run_time = 100.0
	await _out(t, g)
	g.mode = Game.Mode.ESCAPE
	t.check(not g.god and Settings.best_time(Levels.MEDIUM, false) == 300.0, "practice does not count, even with nothing switched on")
	await t.fresh()
	g.together = true
	g.run_time = 150.0
	await _out(t, g)
	t.check(Settings.best_time(Levels.MEDIUM, true) == 150.0 and Settings.best_time(Levels.MEDIUM, false) == 300.0, "co-op has its own")
	g.to_menu()
	g.title.open(Title.Sheet.LEVEL)
	t.check("best 5:00" in g.title.notes()[Levels.MEDIUM] and not "best" in g.title.notes()[Levels.EASY], "it is on the note by the difficulty")
	g.title.back()
	g.title.back()
	Settings.best = {}
	# The warning
	g.title.choice = 0
	t.check(not g.warning.visible, "no warning in the tests")
	g.warning.open()
	t.press(KEY_ENTER)
	t.check(g.warning.visible and g.title.sheet == Title.Sheet.MAIN, "a key still down does not skip the warning")
	g.warning.age = 1.0
	t.press(KEY_ENTER)
	t.check(not g.warning.visible and g.title.sheet == Title.Sheet.MAIN, "a key puts it away, and does nothing else")
	t.press(KEY_ENTER)
	t.check(g.title.sheet == Title.Sheet.MODE, "and then the title has the keys")

static func _out(t: Node, g: Game) -> void:
	g.escaping = true
	g.player.escaped = true
	g._finish(true)
	await t.frames(1)
