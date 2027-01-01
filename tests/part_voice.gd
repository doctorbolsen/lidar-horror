## What is shown and heard in place of words, and the volume channels.
static func run(t: Node) -> void:
	_channels(t)
	_volumes(t)
	await _cues(t)
	await _wording(t)

static func _channels(t: Node) -> void:
	var ids: Array = Settings.CHANNELS.map(func(c: Array) -> String: return c[0])
	t.check(ids[0] == "master" and ids.slice(1) == Sfx.CHANNEL.keys(), "every channel has a slider")
	var seen := {}
	for id: String in Sfx.CHANNEL:
		for sound: String in Sfx.CHANNEL[id]:
			t.check(not seen.has(sound) and ResourceLoader.exists("res://audio/%s.wav" % sound), "%s is a sound, on one channel" % sound)
			seen[sound] = true
	for file in DirAccess.get_files_at("res://audio"):
		if file.ends_with(".wav"):
			t.check(seen.has(file.get_basename()), "%s has a channel" % file)
	for id: String in Sfx.CHANNEL:
		t.check(AudioServer.get_bus_send(AudioServer.get_bus_index(id)) == &"Master" and AudioServer.get_bus_send(AudioServer.get_bus_index(id + "@")) == &"World", "%s has its two buses" % id)

static func _volumes(t: Node) -> void:
	var file := OS.get_temp_dir().path_join("detection-voice-%d.cfg" % OS.get_process_id())
	Settings.volumes.entity = 0.5
	Settings.apply()
	for b: String in ["entity", "entity@"]:
		t.check(absf(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(b)) - linear_to_db(0.5)) < 0.01, "a slider moves both of its buses")
	t.check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("facility")) == 0.0, "and no others")
	Settings.save(file)
	Settings.volumes.entity = 1.0
	Settings.load_file(file)
	t.check(is_equal_approx(Settings.volumes.entity, 0.5), "volumes are saved")
	var old := ConfigFile.new()
	old.set_value("settings", "volume", 0.4)
	old.save(file)
	Settings.load_file(file)
	t.check(is_equal_approx(Settings.volumes.master, 0.4) and Settings.volumes.entity == 1.0, "the old single volume becomes the master")
	old.set_value("settings", "volumes", {"tools": 7.0, "music": "loud", "nonsense": 0.2})
	old.save(file)
	Settings.load_file(file)
	t.check(Settings.volumes.size() == Settings.CHANNELS.size() and Settings.volumes.tools == 1.0 and Settings.volumes.music == 1.0, "nonsense is not")
	DirAccess.remove_absolute(file)
	Settings.volumes = {}
	Settings._check_volumes()
	Settings.apply()

static func _cues(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var f := g.facility
	g.monster.set_physics_process(false)
	g.player.set_physics_process(false)
	t.check(g.message == "", "a run begins without a word")
	# The sign by the way out
	var lit := func() -> int: return g.lock_sign.lamps.filter(func(m: StandardMaterial3D) -> bool: return m.albedo_color == LockSign.LIT).size()
	t.check(g.lock_sign.lamps.size() == f.panels.size() and lit.call() == g.panels_left, "a lamp by the exit for every panel")
	# Failing at a panel
	var p := f.panels[0]
	g.report_hack(0, false)
	await t.frames(2)
	t.check(p.count.visible and int(p.count.text) == ceili(p.cooldown) and p.prompt() == "", "a locked panel counts down on its own screen")
	t.check(await t.until(func() -> bool: return t._playing("far_screech2"), 2.0), "and is answered")
	p.cooldown = 0.0
	await t.frames(2)
	t.check(not p.count.visible and p.prompt() != "", "then it can be tried again")
	# One down
	g.report_hack(0, true)
	t.check(t._playing("breaker") and t._playing("power_dip") and lit.call() == g.panels_left, "a panel is heard to go, and its lamp goes out")
	await t.frames(200)
	t.check(g.room_tone.pitch_scale < 0.99, "and the building hums lower")
	# Systems
	var sounds := {"sprinklers": "pipe_hammer", "ventilation": "vent_fail", "lights": "relay", "doors": "hatch_groan"}
	for kind: String in sounds:
		g._system_broke(kind, 1)
		t.check(t._playing(sounds[kind]), "%s can be heard failing" % kind)
	for i in range(1, f.panels.size()):
		g.report_hack(i, true)
	t.check(g.hush > 0.0 and t._playing("power_down"), "the power is heard to go")
	await t.until(func() -> bool: return g.escaping, 9.0)
	t.check(g.escaping and t._playing("hatch_groan") and lit.call() == 0, "the hatch is heard to open")
	t.check(g.message == "", "and nothing was said in words")
	# Out of the world's hearing, whatever the sliders say
	Settings.volumes.entity = 0.5
	Settings.apply()
	Sfx.play_at("splash", g.monster, Vector3.ZERO)
	var splash: AudioStreamPlayer3D = g.monster.get_child(-1)
	t.check(Sfx.loop_at("hum", g.world).bus == &"facility@" and splash.bus == &"entity@", "sounds in the world go through it")
	Settings.volumes.entity = 1.0
	Settings.apply()

## Nothing on the screen explains the entity, or comments on your chances.
static func _wording(t: Node) -> void:
	var banned := ["it heard", "it is blind", "getting worse", "try again\"", "has begun to move", "the exit is sealed", "control fault", "will not like", "found you", "cannot hear you"]
	for file in DirAccess.get_files_at("res://scripts"):
		if not file.ends_with(".gd") or file in ["tutorial.gd", "tutorial_advanced.gd"]:
			continue
		for line in FileAccess.get_file_as_string("res://scripts/" + file).split("\n"):
			var said := line.get_slice("#", 0).to_lower()
			for b: String in banned:
				t.check(not (said.contains("\"") and said.contains(b)), "%s does not say '%s'" % [file, b])
