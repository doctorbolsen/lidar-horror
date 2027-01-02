class_name Game
extends Node3D
## Owns the run: menus, networking, building the world, and winning or losing.
##
## Every network message goes through this node. The host owns the entity, random
## events and shared objects; each player owns their own movement and gear.
## Solo play takes the same path, with the host simply having no guests.

enum State { MENU, LOBBY, PLAY, DEAD, WON, INTRO, BRIEF } ## BRIEF: see Brief
enum Mode { ESCAPE, CONTRACTED, PRACTICE } ## just get out; with optional objectives; with the function keys

const WANTS := {valuables = true, contract = true, challenge = true}

const MAX_PLAYERS := 8

var state := State.MENU
var paused := false
var escaping := false
var panels_left := 0
var hush := 0.0 ## seconds from the last panel to the alarm, when `escaping` begins; 0 before and after
var world: Node3D
var facility: Facility
var players := {} ## peer id -> Player
var player: Player ## the one on this computer
var monster: Monster
var events: RandomEvents
var title := Title.new()
var intro: Intro ## the opening scene, while it plays
var tutorial := false ## this run is the tutorial map
var advanced := false ## and it is the second one
var level: int = Settings.level ## one of Levels; the host's, in co-op
var mode: int = Settings.mode ## one of Mode; the host's, in co-op
var wants := Settings.wants.duplicate() ## which objectives are switched on, as in WANTS; the host's
var custom := Settings.custom.duplicate() ## the choices for Levels.CUSTOM; the host's
var rules: Dictionary = Levels.rules_for(level, custom) ## what that means in this run
var lesson: Tutorial
var skip_intro := false ## for the tests
var room_tone: AudioStreamPlayer
var quiet := 0.0 ## 1 while the building holds its breath
var parting := Transform3D() ## where you stood as you got out
var hud := Hud.new()
var hack := HackUI.new()
var board := BoardUI.new()
var pause := PauseUI.new()
var practice_page := PracticePage.new()
var options := OptionsUI.new()
var feats := FeatsUI.new() ## the list of achievements; Feats has the rules
var feat_note := FeatNote.new()
var lobby := Lobby.new()
var brief := Brief.new()
var custom_ui := CustomUI.new()
var customise := CustomiseUI.new()
var profiles := Profiles.new()
var job := Job.new()
var job_ui := JobUI.new()
var loot := Loot.new()
var practice := Practice.new()
var tips := TipsUI.new() ## the cards about each tool, at the start of a run
var address := LineEdit.new()
var reach := Reach.new() ## how players find each other
var message := ""
var message_left := 0.0
var menu_note := ""
var run_time := 0.0
var _built := {} ## who has put the map together in this run, by peer id
var together := false ## this run was begun with others
var heartbeat := 0.0
var dead_for := 0.0
var watched: Player ## whose eyes you look through once you are out of the run
var lost_sight := 0.0 ## seconds since the one you watched was caught, or left
var record := RunLog.new()
var recap := Recap.new()
var net_tick := 0
var broken := {} ## secondary system -> how often it has failed
var cycling := {} ## airlocks part-way through a cycle (host only)
var tracker: Tracker ## lying about; null while somebody has it
var tracker_holder := 0 ## peer id, or 0
var tracker_uses := 0 ## before the entity tears its collar off
var overload_left := 0.0 ## seconds every lamp and speaker will go on for
var deaf := false ## your ears are ringing from the quiet
var stillness := 0.0 ## 1 in the echo test chamber, where you hear nothing but yourself
var tracker_left := 0.0 ## seconds the collar will go on sounding
var fear := ColorRect.new() ## full-screen tunnel vision
var grain := ColorRect.new() ## film grain, over the picture but under the HUD
var dread := 0.0 ## 0 calm, 1 about to die
var rush := 0.0 ## 1 once adrenaline has you, from the last panel until you are out
var learned := -1 ## how much worse it has audibly got; -1 during the grace period
var cues: Cues
var lock_sign: LockSign
var jolt := 0.0 ## a short camera shake, fading
var breathing: AudioStreamPlayer
var kill_clock := -1.0 ## seconds since the entity grabbed you; below 0 if it has not
var kill_from := Transform3D()
var kill_lamp: OmniLight3D
var kill_slow := false ## it takes its time: see KillScene
var kill_way := KillScene.Way.BACK
var kill_side := 1.0
var kill_aim := Vector3.UP ## the way to its face
var kill_bore := false ## it is in the maintenance tunnels, where there is no room to be thrown
var kill_away := Vector3.FORWARD ## from it to you
var kill_last := KillScene.Way.FACE ## how it was in there the last time
var kill_spot := Vector3() ## the floor where your head ends up
var drown_clock := -1.0 ## seconds since your lungs gave out in the tunnels; below 0 if they did not
var drown_from := Transform3D()
var hunted := 0.0 ## seconds it has been after somebody, fading once it is not
var held_breath := 0.0 ## 1 while it has you: every other sound is gone
# Practice: see there. In co-op the host's count for everybody.
var god := false ## being caught is a scene and no more, and nobody drowns
var fair := true ## this run counts, for best times and achievements: not in practice, or on a custom level
var new_best := false ## and it was the quickest yet
var graphics := Graphics.new()
var warning := WarningUI.new()
var unseen := false ## the entity has no idea that you are there: see unnoticed
var bright := false
var look_env: Environment
var sun := DirectionalLight3D.new()

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Pad.game = self
	var env := WorldEnvironment.new()
	look_env = Looks.environment()
	env.environment = look_env
	add_child(env)
	sun.rotation = Vector3(-0.9, 0.6, 0)
	sun.light_energy = 0.7
	sun.visible = false
	add_child(sun)
	var layer := CanvasLayer.new()
	add_child(layer)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/dread.gdshader")
	fear.material = mat
	fear.visible = false
	layer.add_child(fear)
	fear.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat.set_shader_parameter("tunnel", Tuning.DREAD_TUNNEL)
	var fresh := BackBufferCopy.new() # so the grain goes on top of the fear, not instead of it
	fresh.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	grain.add_child(fresh)
	fresh.show_behind_parent = true
	var film := ShaderMaterial.new()
	film.shader = load("res://shaders/grain.gdshader")
	film.set_shader_parameter("strength", Tuning.FILM_GRAIN)
	grain.material = film
	grain.visible = false
	layer.add_child(grain)
	grain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	grain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	breathing = Sfx.loop("breath", self, -60.0)
	# The scare is meant to be loud, not to hurt or crackle.
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	# Messages between computers go by a node's name, so these need the same one everywhere
	for part: Array in [["Profiles", profiles], ["Job", job], ["Loot", loot], ["Practice", practice]]:
		part[1].game = self
		part[1].name = part[0]
		add_child(part[1])
	layer.name = "Layer"
	brief.name = "Brief"
	for ui: Control in [title, hud, lobby, brief, hack, board, recap, tips, pause, job_ui, practice_page, custom_ui, customise, options, feats, feat_note]:
		ui.set("game", self)
		layer.add_child(ui)
		ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(warning)
	warning.game = self
	warning.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	graphics.game = self
	add_child(graphics)
	reach.game = self
	add_child(reach)
	address.max_length = 60
	address.alignment = HORIZONTAL_ALIGNMENT_CENTER
	address.visible = false
	address.text_submitted.connect(_typed)
	address.gui_input.connect(func(e: InputEvent) -> void:
		if e.is_action_pressed("pause"):
			close_address()
			address.accept_event())
	layer.add_child(address)
	address.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	address.offset_left = -160
	address.offset_right = 160
	address.offset_top = 90
	address.offset_bottom = 130
	room_tone = Sfx.loop("ambience", self, -8.0)
	room_tone.play()
	multiplayer.peer_disconnected.connect(_on_peer_left)
	multiplayer.peer_disconnected.connect(func(_id: int) -> void: _all_built())
	multiplayer.peer_connected.connect(func(id: int) -> void:
		_wait_for_others(true)
		print("Connected: %d in the game" % lobby_size())
		if multiplayer.is_server():
			_setup_told.rpc_id(id, mode, level, wants, custom))
	multiplayer.connected_to_server.connect(func() -> void:
		menu_note = "Connected. Waiting for the host."
		_wait_for_others(true))
	multiplayer.connection_failed.connect(func() -> void: to_menu("No answer."))
	multiplayer.server_disconnected.connect(func() -> void: to_menu("The host has left."))
	var net := multiplayer as SceneMultiplayer
	net.auth_callback = _greeted
	net.peer_authenticating.connect(_greet)
	title.sync()
	if "--start" in OS.get_cmdline_user_args(): # straight into a run, to try out a build
		start.call_deferred()
	elif "--host" in OS.get_cmdline_user_args():
		host_game.call_deferred()
	elif "--join" in OS.get_cmdline_user_args(): # and then a code or an address
		join_game.call_deferred(OS.get_cmdline_user_args()[-1])
	elif "--tutorial" in OS.get_cmdline_user_args():
		start_tutorial.call_deferred()
	elif "--advanced" in OS.get_cmdline_user_args():
		start_tutorial.call_deferred(true)
	elif Settings.persist: # not for the tests
		warning.open()

# --- Menus and lobby ---

func co_op() -> bool:
	return players.size() > 1

func living() -> Array[Player]:
	var out: Array[Player] = []
	for p: Player in players.values():
		if p.alive and not p.escaped:
			out.append(p)
	return out

func lobby_size() -> int:
	return multiplayer.get_peers().size() + 1

func host_game() -> void:
	menu_note = ""
	state = State.LOBBY
	reach.host()

## By code, by address, or with nothing typed, the first game on this network.
func join_game(text: String) -> void:
	if text.strip_edges() == "":
		if not reach.nearby.is_empty():
			join_near(reach.nearby[0])
		return
	close_address()
	state = State.LOBBY
	reach.join(text)

func join_near(near: Dictionary) -> void:
	join_game("%s:%d" % [near.ip, near.port])

## Something was typed: where to go, or for a host, what a friend's screen says.
func _typed(text: String) -> void:
	if state != State.LOBBY:
		join_game(text)
	elif reach.answer(text):
		close_address()
		menu_note = "Letting them in"
	elif text.strip_edges() != "":
		menu_note = "There is a mistake in that code."

func close_address() -> void:
	address.visible = false
	address.clear()
	reach.look(false)

## Everybody in a game must have the same version. Both sides say which they have.
func _greet(id: int) -> void:
	(multiplayer as SceneMultiplayer).send_auth(id, Reach.VERSION.to_ascii_buffer())

func _greeted(id: int, said: PackedByteArray) -> void:
	var theirs := said.get_string_from_ascii().left(12)
	if theirs == Reach.VERSION:
		(multiplayer as SceneMultiplayer).complete_auth(id)
	elif id == 1: # the guest leaves; the host need not do anything
		to_menu.call_deferred("The host has version %s. You have %s." % [theirs, Reach.VERSION])

func to_menu(note := "") -> void:
	reach.stop()
	close_address()
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_clear_world()
	profiles.clear()
	get_tree().paused = false
	paused = false
	state = State.MENU
	menu_note = note
	tutorial = false
	level = Settings.level
	mode = Settings.mode
	wants = Settings.wants.duplicate()
	custom = Settings.custom.duplicate()
	title.sync()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## A computer says nothing while it puts the building together, and a slow one takes a
## while over it. Until everybody is done, silence does not mean they have gone.
func _wait_for_others(patient: bool) -> void:
	var net := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if net == null or net.host == null:
		return
	for p in net.host.get_peers():
		if patient:
			p.set_timeout(32, Tuning.LOADING_TIME * 1000, Tuning.LOADING_TIME * 1000)
		else:
			p.set_timeout(32, 5000, 30000) # what it is by default

func _say_built() -> void:
	if co_op():
		_map_built.rpc()

@rpc("any_peer", "call_local", "reliable")
func _map_built() -> void:
	_built[multiplayer.get_remote_sender_id()] = true
	_all_built()

func _all_built() -> void:
	if Array(multiplayer.get_peers()).all(func(id: int) -> bool: return _built.has(id)) and _built.has(multiplayer.get_unique_id()):
		_wait_for_others(false)

## The host (or somebody alone) picks how hard it is, and it is remembered.
func choose_level(to: int) -> void:
	level = clampi(to, 0, Levels.CUSTOM)
	Settings.level = level
	_chosen()

func choose_mode(to: int) -> void:
	mode = clampi(to, 0, Mode.size() - 1)
	Settings.mode = mode
	_chosen()

## Which of the optional objectives to ask for.
func choose_wants(to: Dictionary) -> void:
	wants = checked_wants(to)
	Settings.wants = wants.duplicate()
	_chosen()

func choose_custom(to: Dictionary) -> void:
	custom = CustomRules.checked(to)
	Settings.custom = custom.duplicate()
	_chosen()

func _chosen() -> void:
	Settings.save()
	if state == State.LOBBY and multiplayer.multiplayer_peer is ENetMultiplayerPeer and multiplayer.is_server():
		_setup_told.rpc(mode, level, wants, custom)

## So that guests see what they are in for.
@rpc("authority", "call_remote", "reliable")
func _setup_told(how: int, hard: int, asked: Dictionary, own: Dictionary) -> void:
	mode = clampi(how, 0, Mode.size() - 1)
	level = clampi(hard, 0, Levels.CUSTOM)
	wants = checked_wants(asked)
	custom = CustomRules.checked(own)

static func checked_wants(from: Dictionary) -> Dictionary:
	var out := {}
	for id: String in WANTS:
		out[id] = from[id] if from.get(id) is bool else WANTS[id]
	return out

var _opening := false ## the next run starts with the opening scene

## Host (or solo): on to the next run, by way of the contracts if there are any to choose from.
func start() -> void:
	tutorial = false
	reach.shut()
	_opening = state in [State.MENU, State.LOBBY] and not skip_intro
	if mode == Mode.CONTRACTED and wants.values().has(true):
		brief.open(job.draw(Levels.rules_for(level, custom), wants, lobby_size()))
	else:
		launch({})

## Host (or solo): start a run on a fresh map for everyone connected, with these goals.
func launch(goals: Dictionary) -> void:
	var ids := PackedInt32Array([1])
	ids.append_array(multiplayer.get_peers())
	_begin.rpc(randi(), ids, _opening, level, {mode = mode, custom = custom, goals = goals})

## The small map that teaches the basics. Solo only.
func start_tutorial(second := false) -> void:
	tutorial = true
	advanced = second
	_begin(4, PackedInt32Array([1]), false)

func _clear_world() -> void:
	hack.close()
	board.close()
	tips.close()
	recap.close()
	brief.close()
	custom_ui.close()
	customise.close()
	job.clear()
	loot.clear()
	practice.clear()
	record = RunLog.new()
	watched = null
	intro = null
	quiet = 0.0
	look_env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED # the opening scene may have been cut short with the lights on
	if world:
		remove_child(world)
		world.queue_free()
	world = null
	lesson = null
	players = {}
	player = null
	kill_clock = -1.0
	spared = 0
	dread = 0.0
	rush = 0.0
	learned = -1
	jolt = 0.0
	broken = {}
	cycling = {}
	tracker = null
	tracker_holder = 0
	tracker_uses = 0
	tracker_left = 0.0
	overload_left = 0.0
	lidar_docks = {}
	radar_docks = {}
	frozen = false
	cold = null
	raining = false
	rain_age = 0.0
	hush = 0.0
	dry = 0.0
	drown_clock = -1.0
	remains = {}
	carried = {}
	in_tank = 0
	tank_left = 0.0
	grown = {}
	sample = Sample.NONE
	wake_clock = -1.0
	_own_dots = PackedVector3Array()
	_away = false

@rpc("authority", "call_local", "reliable")
func _begin(map_seed: int, ids: PackedInt32Array, opening: bool, how_hard := -1, plan := {}) -> void:
	_wait_for_others(true)
	_built.clear()
	_say_built.call_deferred()
	_clear_world()
	profiles.begin(ids)
	Pad.calm()
	if how_hard >= 0:
		level = clampi(how_hard, 0, Levels.CUSTOM)
	mode = clampi(plan.get("mode", mode), 0, Mode.size() - 1)
	custom = CustomRules.checked(plan.get("custom", custom))
	rules = Levels.rules_for(Levels.MEDIUM if tutorial else level, custom)
	world = Node3D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	# Same seed, same building on every computer.
	seed(map_seed)
	facility = Facility.new()
	facility.tutorial = tutorial
	facility.advanced = advanced
	facility.rules = rules
	world.add_child(facility)
	facility.build()
	randomize()
	for r in facility.rangings:
		r.game = self
	if facility.clone_lab:
		facility.clone_lab.game = self
	# You start at the locked exit, so you know what you have to get back to.
	for i in ids.size():
		var p := Player.new()
		p.game = self
		p.peer_id = ids[i]
		p.number = i + 1
		p.local = ids[i] == multiplayer.get_unique_id()
		var spot := facility.cell_pos(facility.exit_cell + Vector2i.UP * (i / 2))
		p.position = spot + (Vector3.RIGHT * (0.8 if i % 2 else -0.8) if ids.size() > 1 else Vector3.ZERO)
		players[ids[i]] = p
		if p.local:
			player = p
		world.add_child(p)
	player.cam.make_current()
	monster = Monster.new()
	monster.game = self
	monster.fac = facility
	monster.position = facility.cell_pos(facility.lair)
	world.add_child(monster)
	tracks = null
	if rules.tricks.has("tracks") and not tutorial:
		tracks = Tracks.new()
		tracks.game = self
		world.add_child(tracks)
	tracker_uses = Tuning.TRACKER_USES
	var spot := facility.tracker_spot
	if not tutorial:
		_lay_tracker(spot if spot != Vector3.ZERO else facility.cell_pos(facility.lair) + Vector3(0.9, 0, 0.7))
	events = RandomEvents.new()
	events.game = self
	world.add_child(events)
	var ambience := Ambience.new()
	ambience.game = self
	world.add_child(ambience)
	var rain := RainSound.new()
	rain.game = self
	world.add_child(rain)
	world.add_child(CrawlSound.new(self))
	panels_left = facility.panels.size()
	cues = Cues.new()
	cues.game = self
	world.add_child(cues)
	lock_sign = LockSign.new()
	lock_sign.game = self
	world.add_child(lock_sign)
	lock_sign.position = facility.cell_pos(facility.exit_cell) + Vector3(0, 2.52, 0.6)
	lock_sign.rotation.y = PI # read on the way to it
	escaping = false
	paused = false
	run_time = 0.0
	fair = tutorial or mode != Mode.PRACTICE and level != Levels.CUSTOM
	var goals: Dictionary = plan.get("goals", {}) if mode == Mode.CONTRACTED and not tutorial else {}
	loot.begin(goals, map_seed)
	job.begin(goals)
	new_best = false
	Feats.begin(self)
	together = ids.size() > 1
	dead_for = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	state = State.INTRO if opening else State.PLAY
	title.sync()
	if opening:
		intro = Intro.new()
		intro.game = self
		intro.done.connect(_play_begins)
		world.add_child(intro)
	else:
		_play_begins()

func _play_begins() -> void:
	intro = null
	state = State.PLAY
	drone(false)
	if tutorial:
		lesson = AdvancedTutorial.new() if advanced else Tutorial.new()
		lesson.game = self
		world.add_child(lesson)
		return
	tips.start()

## Only the host can cut the opening short, so that everyone starts together.
@rpc("authority", "call_local", "reliable")
func _skip_opening() -> void:
	if intro:
		intro.finish()

## The background drone stops dead, or creeps back in.
func drone(on: bool) -> void:
	if on:
		quiet = 1.0
	elif quiet > 0.0:
		create_tween().tween_property(self, "quiet", 0.0, 6.0)

func ask_address() -> void:
	address.visible = true
	address.placeholder_text = "ABCD-EFGH-JKLM"
	address.clear()
	if state == State.MENU:
		address.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		address.offset_left = -160
		address.offset_right = 160
		address.offset_top = 90
		address.offset_bottom = 130
		reach.look(true)
	address.grab_focus.call_deferred()

## Indoors there is no sky, and no light from one.
func _look_up() -> void:
	var seen: Outside = title.outside
	if seen == null and world and facility.outside.visible:
		seen = facility.outside
	var mode := Environment.BG_SKY if seen else Environment.BG_COLOR
	if look_env.background_mode == mode and (seen == null or look_env.sky.get_meta("for") == seen.get_instance_id()):
		return
	if seen:
		look_env.sky = Sky.new()
		look_env.sky.radiance_size = Sky.RADIANCE_SIZE_32
		look_env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
		look_env.sky.sky_material = seen.sky()
		look_env.sky.set_meta("for", seen.get_instance_id())
	look_env.background_mode = mode

func say(text: String, time := 4.0) -> void:
	message = text
	message_left = time

func _unhandled_input(e: InputEvent) -> void:
	if _switch_view(e):
		return
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	if practice.key(e.keycode):
		return
	var enter: bool = e.keycode in [KEY_ENTER, KEY_KP_ENTER]
	var back: bool = e.is_action_pressed("pause")
	match state:
		State.MENU when not title.covered(): # the lobby and the briefing see to their own keys
			if e.keycode == KEY_H:
				host_game()
			elif e.keycode == KEY_J:
				ask_address()
		State.INTRO:
			if (enter or back or e.keycode == KEY_SPACE) and multiplayer.is_server():
				get_viewport().set_input_as_handled()
				_skip_opening.rpc()
		State.PLAY:
			if back and not player.busy:
				set_paused(not paused)
		State.DEAD, State.WON:
			if enter and multiplayer.is_server() and not tutorial:
				start()
			elif back or enter and tutorial:
				to_menu()
			elif e.keycode == KEY_TAB:
				recap.flip()

## Solo pauses the world. In co-op the entity does not wait for you.
func set_paused(on: bool) -> void:
	paused = on
	pause.open()
	freeze()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED

## The world stands still behind the menu and the tips, if you are alone in it.
func still() -> bool:
	return (paused or tips.holding()) and not co_op()

func freeze() -> void:
	get_tree().paused = still()

# --- Every frame ---

func _process(dt: float) -> void:
	title.sync()
	_look_up()
	stillness = move_toward(stillness, 1.0 if in_dead_air() or _watching_dead_air() else 0.0, dt * 2.5)
	_unpowered = move_toward(_unpowered, 1.0 if hush > 0.0 else 0.0, dt * (0.9 if hush > 0.0 else 3.0))
	room_tone.volume_db = lerpf(-8.0, -70.0, maxf(maxf(_unpowered, quiet), maxf(stillness, held_breath)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("World"), lerpf(0.0, -70.0, maxf(stillness, held_breath)))
	_feel_fear(dt)
	if state == State.WON:
		_walk_away(dt)
	if kill_clock >= 0.0:
		_play_kill(dt)
	if drown_clock >= 0.0:
		_play_drown(dt)
	if state != State.PLAY or still():
		return
	run_time += dt
	record.sample(self, dt)
	message_left = maxf(0.0, message_left - dt)
	overload_left = maxf(0.0, overload_left - dt)
	_run_tracker(dt)
	_run_tank(dt)
	if raining:
		rain_age += dt
		if facility.deluge:
			facility.deluge.grow(rain_age)
		if facility.crawl:
			dry += dt if hush > 0.0 else 0.0
			facility.crawl.fill(rain_age - dry)
			if multiplayer.is_server():
				_float_up()
	_run_hush(dt)
	_warn_of_threat()
	if not player.alive or player.escaped:
		_spectate(dt)
		return
	# Your own heartbeat, once the entity is nearly on top of you.
	var d := apart(player.global_position)
	heartbeat -= dt
	if player.under(): # faster and faster, and then it tires
		if heartbeat <= 0.0:
			heartbeat = lerpf(0.42, 1.0, player.air) if player.air > 0.2 else lerpf(1.1, 0.42, player.air / 0.2)
			Sfx.play("heart", lerpf(-6.0, -15.0, player.air), 0.85)
	elif in_dead_air(): # your own blood, however near or far it is
		if not deaf: # the sound goes out of the world, and your ears ring
			deaf = true
			Sfx.play("ringing", -16.0)
		if heartbeat <= 0.0 and kill_clock < 0.0:
			heartbeat = 1.0
			Sfx.play("heart", -17.0)
	elif escaping:
		if heartbeat <= 0.0 and kill_clock < 0.0:
			heartbeat = lerpf(Tuning.ADRENALINE_PULSE.x, Tuning.ADRENALINE_PULSE.y, facility.wound_up())
			Sfx.play("heart", maxf(-19.0, lerpf(-11.0, -28.0, d / Tuning.HEART_RANGE)), 1.15)
	elif d < Tuning.HEART_RANGE and heartbeat <= 0.0 and kill_clock < 0.0:
		heartbeat = lerpf(0.5, 1.2, d / Tuning.HEART_RANGE)
		Sfx.play("heart", lerpf(-11.0, -28.0, d / Tuning.HEART_RANGE))
	if stillness <= 0.0:
		deaf = false
	if escaping and player.global_position.z > Facility.GH * Facility.CELL + Tuning.WAY_OUT:
		_player_out.rpc()

## Let it be heard that the entity has got worse, once things have quietened down.
func _warn_of_threat() -> void:
	if cues.rest > 0.0 or tutorial or lifted() or monster.threat_set >= 0.0 or monster.grace():
		return
	var now := 0
	for t: float in [Tuning.THREAT_POUNCE, Tuning.THREAT_STALK, Tuning.THREAT_DOORS]:
		now += 1 if monster.threat() >= t else 0
	if now <= learned:
		return
	learned = now
	cues.worse(now)

## How far off the entity is from here, as far as anybody can feel it. Through nine metres
## of earth nobody can.
func apart(p: Vector3) -> float:
	var it := monster.global_position
	return p.distance_to(it) if Crawlways.inside(p) == Crawlways.inside(it) else FAR

const FAR := 999.0

## Whoever's eyes you look through.
func _seeing() -> Player:
	return watched if watched and is_instance_valid(watched) else player

func in_dead_air() -> bool:
	return state == State.PLAY and player.alive and not player.escaped and facility.dead_air(player.global_position)

# --- Watching the others, once you are out of the run ---

func watching() -> Player:
	return watched

func _watching_dead_air() -> bool:
	return state == State.PLAY and watched != null and facility.dead_air(watched.global_position)

func _spectate(dt: float) -> void:
	if wake_clock >= 0.0:
		_come_to(dt)
		return
	dead_for += dt
	if dead_for < (1.0 if player.escaped else dying_for()):
		return
	if drown_clock >= 0.0:
		drown_clock = -1.0
		dread = 0.0
	if kill_clock >= 0.0: # your own death is over: wash the blood out of your eyes
		kill_clock = -1.0
		dread = 0.0
		if is_instance_valid(kill_lamp):
			kill_lamp.queue_free()
	if second_life():
		_rouse()
		return
	var left := living()
	if watched == null or watched not in left:
		lost_sight += dt
		if left.is_empty() or (watched != null and lost_sight < 1.5):
			return # a moment to take in what happened to them
		watch(left[0])
	var cam := player.cam
	if cam.global_position.distance_to(watched.cam.global_position) > 4.0: # they have gone through a hatch
		cam.global_transform = watched.cam.global_transform
	cam.global_transform = cam.global_transform.interpolate_with(watched.cam.global_transform, 1.0 - exp(-22.0 * dt))

## Look through somebody's eyes, and at what their lidar has drawn.
func watch(who: Player) -> void:
	if watched:
		watched.body_mesh.visible = true
	watched = who
	lost_sight = 0.0
	who.body_mesh.visible = false
	if not _away:
		_away = true
		_own_dots = player.lidar.kept()
	player.cam.global_transform = who.cam.global_transform
	player.lidar.load_dots(record.others.get(who.peer_id, PackedVector3Array()))

## Click, or Q: look through the next teammate's eyes. Right click: the one before.
func _switch_view(e: InputEvent) -> bool:
	if state != State.PLAY or paused or watched == null or not e.is_pressed() or e.is_echo():
		return false
	var step := 0
	if e.is_action("tool_swap") or (e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT):
		step = 1
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_RIGHT:
		step = -1
	var left := living()
	if step == 0 or left.is_empty():
		return false
	var next := left[posmod(left.find(watched) + step, left.size())]
	if next != watched:
		watch(next)
		Sfx.play("swap", -20.0)
	return true

## Every dot of our own lidar, for the map at the end and for whoever is watching.
func log_dot(p: Vector3, kind: int) -> void:
	record.add(p, kind, run_time)
	if co_op():
		record.queue(p, kind)

@rpc("any_peer", "call_remote", "reliable")
func _dots_shared(data: PackedByteArray) -> void:
	if state != State.PLAY and state != State.INTRO:
		return
	var id := multiplayer.get_remote_sender_id()
	var dots := record.take(id, data, run_time)
	loot.check_dots(dots)
	if watched and watched.peer_id == id:
		for p in dots:
			player.lidar.add_dot(p)

func _physics_process(_dt: float) -> void:
	if state != State.PLAY or not co_op():
		return
	net_tick += 1
	if net_tick % 12 == 0 and not record._queue.is_empty(): # 5 times a second
		_dots_shared.rpc(record.packet())
	if net_tick % 3 != 0: # 20 updates a second
		return
	if player.alive and not player.escaped:
		_player_moved.rpc(player.global_position, player.rotation.y, player.cam.rotation.x, player.hands())
	if multiplayer.is_server():
		_monster_moved.rpc(monster.global_position, monster.rotation.y, monster.state, monster.surface, monster.body.wants_up, monster.leap, monster.burrow.stage, monster.burrow.t)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _player_moved(pos: Vector3, yaw: float, pitch: float, how: int) -> void:
	var p: Player = players.get(multiplayer.get_remote_sender_id())
	if p:
		p.net_pos = pos
		p.net_yaw = yaw
		p.net_pitch = pitch
		p.set_hands(how)

@rpc("authority", "call_remote", "unreliable_ordered")
func _monster_moved(pos: Vector3, yaw: float, s: int, surface: int, rears: bool, leap: float, burrowing: int, through: float) -> void:
	if world:
		monster.net_pos = pos
		monster.net_yaw = yaw
		monster.state = s as Monster.S
		monster.surface = clampi(surface, 0, 3)
		monster.body.wants_up = rears
		monster.leap = leap
		monster.burrow.sync(burrowing, through)

# --- Sound and noise ---

var tracks: Tracks ## wet footprints, where the entity knows what to do with them

## Tell the host's entity that this player made a noise.
func report_noise(pos: Vector3, radius: float) -> void:
	if unseen:
		return
	_noise.rpc_id(1, pos, radius)

@rpc("any_peer", "call_local", "reliable")
func _noise(pos: Vector3, radius: float) -> void:
	if state == State.PLAY:
		NoiseBus.emit_noise(pos, radius, true)

## Tell the host's entity that this player's lidar is touching it.
func report_scan(pos: Vector3, beams: int) -> void:
	_scanned.rpc_id(1, pos, beams)

@rpc("any_peer", "call_local", "reliable")
func _scanned(pos: Vector3, beams: int) -> void:
	job.scanned(beams)
	if state == State.PLAY and not lifted() and not unnoticed(players.get(multiplayer.get_remote_sender_id())):
		monster.feel_scan(pos, beams)

## A sound made by this player that teammates can hear too.
func shared_sound(id: String, pos: Vector3, db: float, here := true) -> void:
	if here:
		Sfx.play(id, db, randf_range(0.9, 1.1))
	if co_op():
		_sound.rpc(id, pos, db + 4.0, 25.0, 1.0)

@rpc("any_peer", "call_remote", "unreliable")
func _sound(id: String, pos: Vector3, db: float, dist: float, pitch: float) -> void:
	if world:
		Sfx.play_at(id, world, pos, db, dist, pitch)

## Host only: a sound in the world that everyone hears.
func world_sound(id: String, pos: Vector3, db: float, dist: float, pitch := 1.0) -> void:
	_sound(id, pos, db, dist, pitch)
	if co_op():
		_sound.rpc(id, pos, db, dist, pitch)

# --- Emergency lighting ---

## Overload it: every lamp stutters and every speaker blares, all over the building.
func use_flash() -> void:
	Feats.shocked()
	_overload_wanted.rpc_id(1)

@rpc("any_peer", "call_local", "reliable")
func _overload_wanted() -> void:
	if state == State.PLAY and not lifted() and overload_left <= 0.0:
		job.note("bypass", players.get(multiplayer.get_remote_sender_id()))
		_overload.rpc()
		monster.stun(Tuning.OVERLOAD_TIME)

@rpc("authority", "call_local", "reliable")
func _overload() -> void:
	overload_left = Tuning.OVERLOAD_TIME
	facility.overload(Tuning.OVERLOAD_TIME)
	for s in facility.speakers:
		s.overload(Tuning.OVERLOAD_TIME)
	Sfx.play("flash", -2.0)
	jolt = 0.3

# --- The coolant bay ---

var frozen := false ## the coolant bay has burst
var cold: Frost ## the gas it left behind, once it has
var raining := false ## the sprinklers are on, and stay on
var rain_age := 0.0 ## seconds since they came on

## Host only: the entity has chewed through one vat too many. The one nearest to it
## goes up. Once in a run, whatever else is going on.
func burst_coolant() -> void:
	if frozen or state != State.PLAY or not multiplayer.is_server():
		return
	var best := Vector3.INF
	for v in Frost.vats(facility):
		if monster.global_position.distance_to(v.position) < monster.global_position.distance_to(best):
			best = v.position
	if best == Vector3.INF:
		return # nothing to burst in the tutorial
	_coolant_burst.rpc(best)
	NoiseBus.emit_noise(best, Tuning.NOISE_BURST)
	if cold.zone.has(facility.cell_of(monster.global_position)):
		monster.chill(Tuning.DOCILE_TIME)

@rpc("authority", "call_local", "reliable")
func _coolant_burst(at: Vector3) -> void:
	if world == null or frozen:
		return
	frozen = true
	cold = Frost.new()
	cold.game = self
	cold.fac = facility
	cold.at = at
	world.add_child(cold)

## Is there freezing gas where this is?
func is_cold(p: Vector3) -> bool:
	if Crawlways.inside(p):
		return false
	return cold != null and cold.here(p)

# --- Airlocks ---

func request_airlock(which: int, index: int) -> void:
	_airlock_wanted.rpc_id(1, which, index)

## Shut the other door, wait for the air to cycle, then open this one.
@rpc("any_peer", "call_local", "reliable")
func _airlock_wanted(which: int, index: int) -> void:
	if state != State.PLAY or cycling.has(which):
		return
	var pair: Array = facility.airlocks[which]
	var other: BlastDoor = pair[2] if pair[1].index == index else pair[1]
	if not other.broken and not other.closed and not move_door(other.index, true):
		_refused.rpc_id(multiplayer.get_remote_sender_id(), other.global_position)
		return
	cycling[which] = true
	_airlock_hiss.rpc(which)
	var here := facility
	await get_tree().create_timer(Tuning.AIRLOCK_CYCLE, false).timeout
	if here != facility or not is_instance_valid(here):
		return
	cycling.erase(which)
	if state == State.PLAY:
		move_door(index, false)

@rpc("authority", "call_local", "reliable")
func _refused(at: Vector3) -> void:
	cues.refused(at)

@rpc("authority", "call_local", "reliable")
func _airlock_hiss(which: int) -> void:
	var p := facility.cell_pos(facility.airlocks[which][0])
	Sfx.play_at("airlock", world, p + Vector3.UP * 2.0, 2.0, 35.0)
	var steam := FogVolume.new()
	var mat := FogMaterial.new()
	mat.albedo = Color(0.8, 0.8, 0.8)
	mat.edge_fade = 0.6
	mat.density = 1.2
	steam.material = mat
	steam.size = Vector3(3.8, 3.0, 3.8)
	world.add_child(steam)
	steam.position = p + Vector3.UP * 1.5
	var t := steam.create_tween()
	t.tween_property(mat, "density", 0.0, Tuning.AIRLOCK_CYCLE + 1.5)
	t.tween_callback(steam.queue_free)

# --- Pinger ---

func ping_team() -> void:
	_ping.rpc()
	make_ping_noise()
	for p in living():
		if p != player:
			player.radar.mark(p.global_position + Vector3.UP * (0.5 if p.crawling() else 1.2), Tuning.PINGER_DOT_LIFE, profiles.colour_of(p.peer_id), profiles.name_of(p.peer_id), profiles.guise_of(p.peer_id))
	for id: int in remains: # theirs still answers. Whoever is being carried is where the carrier is
		player.radar.mark(remains[id].global_position, Tuning.PINGER_DOT_LIFE, Profiles.faded(profiles.colour_of(id)), profiles.name_of(id) + ", remains", profiles.guise_of(id))
		shared_sound("chirp", remains[id].global_position, -10.0)

## Both ends chirp: the device you use, and the ones that answer.
func make_ping_noise() -> void:
	if player.alive and not player.escaped:
		player.make_noise(Tuning.NOISE_PINGER)
		shared_sound("chirp", player.global_position, -10.0)

@rpc("any_peer", "call_remote", "reliable")
func _ping() -> void:
	if state == State.PLAY:
		make_ping_noise()

# --- Panels, speakers, batteries ---

func open_hack(p: Panel3D) -> void:
	if practice.instant:
		report_hack(p.index, true)
		return
	player.busy = true
	hack.open(p)

func open_board(b: SecurityBoard) -> void:
	if hush > 0.0: # it is as dead as the rest
		cues.refused(b.global_position)
		return
	player.busy = true
	job.tell("board")
	board.open(b)

func report_hack(index: int, success: bool) -> void:
	_hacked.rpc_id(1, index, success)

@rpc("any_peer", "call_local", "reliable")
func _hacked(index: int, success: bool) -> void:
	if state != State.PLAY or facility.panels[index].dead:
		return
	if success:
		_panel_down.rpc(index, false)
		return
	_panel_failed.rpc(index)
	job.note("slip")
	monster.wits.hack_failed(index)
	NoiseBus.emit_noise(facility.panels[index].global_position, Tuning.NOISE_HACK_FAIL, true)
	_maybe_break(Tuning.BREAK_CHANCE_HACK_FAIL)

func entity_broke_panel(index: int) -> void:
	_panel_down.rpc(index, true)
	_maybe_break(Tuning.BREAK_CHANCE_ENTITY)

@rpc("authority", "call_local", "reliable")
func _panel_failed(index: int) -> void:
	facility.panels[index].fail()
	cues.answered()

@rpc("authority", "call_local", "reliable")
func _panel_down(index: int, smashed: bool) -> void:
	if facility.panels[index].dead:
		return
	facility.panels[index].destroy(smashed)
	panels_left -= 1
	lock_sign.show_left(panels_left)
	if panels_left > 0:
		cues.panel_down()
		if rules.sprinklers > 0 and facility.panels.size() - panels_left == rules.sprinklers and not tutorial and multiplayer.is_server():
			break_system("sprinklers")
		return
	# Everything goes out at once. Each computer counts the hush down for itself, but it
	# only ends when the host says so.
	hush = Tuning.HUSH_TIME
	overload_left = 0.0
	board.close()
	facility.black_out(facility.panels[index].global_position)
	cues.hushed()
	if multiplayer.is_server():
		monster.start_hush()

## The lockdown is off, whether the alarm has started yet or not.
func lifted() -> bool:
	return escaping or hush > 0.0

var _unpowered := 0.0 ## 1 when the building has stopped humming

func _run_hush(dt: float) -> void:
	if hush <= 0.0:
		return
	hush = maxf(0.001, hush - dt) # a guest may have to wait a moment for the host
	var since := Tuning.HUSH_TIME - hush
	cues.hush_on(since)
	facility.roll(since)
	if since >= Tuning.HUSH_HATCH:
		_open_hatch()
	if multiplayer.is_server():
		if monster.state not in [Monster.S.KILL, Monster.S.STUN, Monster.S.DOCILE]:
			monster.start_hush() # it was busy when the panel fell
		if hush <= 0.001:
			end_hush()

func _open_hatch() -> void:
	if facility.swing_hatch():
		_forget_dots(facility.exit_opening())
		cues.hatch()

## Host only. The alarm, now.
func end_hush() -> void:
	if state == State.PLAY and hush > 0.0:
		_alarm.rpc()

@rpc("authority", "call_local", "reliable")
func _alarm() -> void:
	if state != State.PLAY or escaping:
		return
	hush = 0.0
	escaping = true
	_open_hatch()
	facility.open_exit()
	cues.lifted()
	for s in facility.speakers:
		s.set_on(true)
	if multiplayer.is_server():
		monster.start_escape()

func request_speaker(index: int, on: bool) -> void:
	_speaker_wanted.rpc_id(1, index, on)

@rpc("any_peer", "call_local", "reliable")
func _speaker_wanted(index: int, on: bool) -> void:
	if state == State.PLAY and not lifted():
		_speaker_set.rpc(index, on)
		if on:
			job.note("speaker")

@rpc("authority", "call_local", "reliable")
func _speaker_set(index: int, on: bool) -> void:
	facility.speakers[index].set_on(on)

func entity_broke_speaker(index: int) -> void:
	_speaker_down.rpc(index)

@rpc("authority", "call_local", "reliable")
func _speaker_down(index: int) -> void:
	facility.speakers[index].destroy()

# --- Blast doors ---

func request_door(index: int, closed: bool) -> void:
	_door_wanted.rpc_id(1, index, closed)

@rpc("any_peer", "call_local", "reliable")
func _door_wanted(index: int, closed: bool) -> void:
	if state == State.PLAY and (hush > 0.0 and closed or not move_door(index, closed)):
		_door_refused.rpc_id(multiplayer.get_remote_sender_id())

@rpc("authority", "call_local", "reliable")
func _door_refused() -> void:
	board.note = "DOOR NOT RESPONDING"

## Host only. Returns false if the door cannot move right now.
func move_door(index: int, closed: bool) -> bool:
	var d := facility.blast_doors[index]
	if d.broken or d.closed == closed or d.settle > 0.0:
		return false
	if closed: # never come down on anybody
		var near: Array[Node3D] = [monster]
		near.append_array(living())
		for n in near:
			if not Crawlways.inside(n.global_position) and Vector2(n.global_position.x - d.global_position.x, n.global_position.z - d.global_position.z).length() < 1.3:
				return false
	_door_moved.rpc(index, closed)
	NoiseBus.emit_noise(d.global_position, Tuning.NOISE_DOOR)
	return true

@rpc("authority", "call_local", "reliable")
func _door_moved(index: int, closed: bool) -> void:
	var d := facility.blast_doors[index]
	facility.set_blast_door(index, closed)
	_forget_dots(d.opening())
	Sfx.play_at("blast_door", world, d.global_position, 4.0, 50.0)

func entity_hit_door(index: int) -> void:
	var d := facility.blast_doors[index]
	d.hits += 1
	world_sound("door_hit", d.global_position, 6.0, 60.0, randf_range(0.85, 1.05))
	if d.hits >= Tuning.DOOR_HITS:
		_door_wrecked.rpc(index)

@rpc("authority", "call_local", "reliable")
func _door_wrecked(index: int) -> void:
	facility.blast_doors[index].broken = true
	_door_moved(index, false)

func request_battery(index: int) -> void:
	_battery_wanted.rpc_id(1, index)

@rpc("any_peer", "call_local", "reliable")
func _battery_wanted(index: int) -> void:
	if state == State.PLAY and facility.batteries[index] != null:
		_battery_taken.rpc(index, multiplayer.get_remote_sender_id())
		job.note("battery")

@rpc("authority", "call_local", "reliable")
func _battery_taken(index: int, by: int) -> void:
	facility.batteries[index].queue_free()
	facility.batteries[index] = null
	if by == player.peer_id:
		player.radar.battery = minf(1.0, player.radar.battery + Tuning.BATTERY_PICKUP)
		Sfx.play("pickup", -8.0)

# --- Tracker ---
# It sets off the collar the entity wears. The uses belong to the collar, so they
# stay with the remote whoever carries it. The host decides; everybody counts along.

## Put the remote down on a surface.
func _lay_tracker(pos: Vector3) -> void:
	tracker = Tracker.new()
	world.add_child(tracker)
	tracker.position = pos + Vector3.UP * 0.035
	tracker.rotation.y = 0.6

func request_tracker() -> void:
	_tracker_wanted.rpc_id(1)

@rpc("any_peer", "call_local", "reliable")
func _tracker_wanted() -> void:
	var p: Player = players.get(multiplayer.get_remote_sender_id())
	if state == State.PLAY and tracker and p in living():
		_tracker_taken.rpc(p.peer_id)

@rpc("authority", "call_local", "reliable")
func _tracker_taken(by: int) -> void:
	if tracker:
		tracker.queue_free()
		tracker = null
	tracker_holder = by
	if by == player.peer_id:
		Sfx.play("pickup", -8.0)
		say("TRACKER  {tool_tracker}".format(Settings.names()), 5.0)

## The local player pushes the button.
func press_tracker() -> void:
	if tracker_left > 0.0:
		return
	if tracker_uses <= 0:
		Sfx.play("tracker_dead", -12.0)
		return
	Sfx.play("tracker_button", -8.0)
	_tracker_pressed.rpc_id(1)

@rpc("any_peer", "call_local", "reliable")
func _tracker_pressed() -> void:
	var id := multiplayer.get_remote_sender_id()
	var p: Player = players.get(id)
	if state != State.PLAY or id != tracker_holder or p not in living() or tracker_uses <= 0 or tracker_left > 0.0:
		return
	if lifted(): # by now it is tearing the place down, and nothing turns it aside
		_jammed.rpc_id(id)
		return
	if monster.state == Monster.S.KILL:
		return
	_tracker_sounds.rpc(tracker_uses - 1)
	job.note("collar")

@rpc("authority", "call_local", "reliable")
func _jammed() -> void:
	Sfx.play("tracker_dead", -14.0)

@rpc("authority", "call_local", "reliable")
func _tracker_sounds(uses: int) -> void:
	tracker_uses = uses
	tracker_left = Tuning.TRACKER_TIME
	Feats.called()
	if monster.has_method("sound_tracker"):
		monster.call("sound_tracker", uses <= 0)

func _run_tracker(dt: float) -> void:
	if tracker_left <= 0.0:
		return
	tracker_left = maxf(0.0, tracker_left - dt)
	if tracker_left <= 0.0 and tracker_uses <= 0 and tracker_holder == player.peer_id and player.alive:
		Sfx.play("collar_lost", -5.0) # metal tearing, and then only static

## Host only: somebody is out of the run, and what they carried is not.
func _lose_tracker(p: Player) -> void:
	if state == State.PLAY and tracker_holder == p.peer_id:
		_tracker_dropped.rpc(left_at(p.global_position))

@rpc("authority", "call_local", "reliable")
func _tracker_dropped(pos: Vector3) -> void:
	tracker_holder = 0
	if tracker_uses > 0: # a dead one is not worth finding
		_lay_tracker(pos)

# --- The lidar test rooms ---

var lidar_docks := {} ## test room, by its place in Facility.rangings -> peer id of whoever has their lidar in the cradle there
var radar_docks := {} ## and of whoever has their radar on the stand beside it
var dock_holder: int: ## the same for the first of them, which is all there is on most maps; 0 for nobody
	get: return docked(0)
var radar_holder: int:
	get: return docked(0, true)

## Whose lidar, or radar, is in this test room. 0 for nobody's.
func docked(room: int, radar := false) -> int:
	return (radar_docks if radar else lidar_docks).get(room, 0)

## The test room this player has left their lidar in, or their radar; null if they have it on them.
func dock_of(peer: int, radar := false) -> Ranging:
	var room: Variant = (radar_docks if radar else lidar_docks).find_key(peer)
	return null if room == null else facility.rangings[room]

## Put the lidar in the cradle, or the radar on its stand, or take it back out.
func request_dock(on: bool, radar := false) -> void:
	while co_op() and not radar and not record._queue.is_empty(): # everyone needs all the dots by then
		_dots_shared.rpc(record.packet())
	_dock_wanted.rpc_id(1, on, radar)

@rpc("any_peer", "call_local", "reliable")
func _dock_wanted(on: bool, radar: bool) -> void:
	var p: Player = players.get(multiplayer.get_remote_sender_id())
	if state != State.PLAY or p not in living():
		return
	var at := dock_of(p.peer_id, radar)
	if at and not on:
		_dock_set.rpc(0, radar, at.index)
	elif on and not at:
		for r in facility.rangings:
			if docked(r.index, radar) == 0 and p.global_position.distance_to(r.cradle.global_position) < 4.0:
				_dock_set.rpc(p.peer_id, radar, r.index)
				return

## Host only: nothing of this player's is docked any more, if it was.
func _empty_dock(p: Player) -> void:
	for radar: bool in [false, true]:
		var at := dock_of(p.peer_id, radar)
		if state == State.PLAY and at:
			_dock_set.rpc(0, radar, at.index)

@rpc("authority", "call_local", "reliable")
func _dock_set(by: int, radar: bool, room := 0) -> void:
	var was := docked(room, radar)
	var docks := radar_docks if radar else lidar_docks
	docks[room] = by
	if radar:
		facility.rangings[room].dock_radar(by)
	else:
		facility.rangings[room].dock(by)
	var tool := Player.Tool.RADAR if radar else Player.Tool.LIDAR
	if by == player.peer_id and player.tool == tool:
		player.next_tool()
	elif by == 0 and was == player.peer_id and player.alive and not player.escaped:
		player.select(tool)

## The docked radar has caught something. It is its owner's computer that knows.
func radar_echo(pos: Vector3, kind: int) -> void:
	_radar_echoed.rpc(pos, kind)

@rpc("any_peer", "call_local", "reliable")
func _radar_echoed(pos: Vector3, kind: int) -> void:
	var at := dock_of(multiplayer.get_remote_sender_id(), true) if world else null
	if at:
		at.echo(pos, clampi(kind, 0, Radar.LOOKS.size() - 1))

## And when its battery is empty, or is not any more.
func radar_flat(flat: bool) -> void:
	_radar_ran_down.rpc(flat)

@rpc("any_peer", "call_local", "reliable")
func _radar_ran_down(flat: bool) -> void:
	var at := dock_of(multiplayer.get_remote_sender_id(), true) if world else null
	if at:
		at.radar_dead = flat

## Which dots our docked lidar has lost: everyone else only knows what it scanned.
func share_lost(of: int, bits: PackedByteArray) -> void:
	_dock_lost.rpc(of, bits.compress(FileAccess.COMPRESSION_DEFLATE))

@rpc("any_peer", "call_remote", "reliable")
func _dock_lost(of: int, data: PackedByteArray) -> void:
	if world and of >= 0 and of <= Tuning.LIDAR_MAX_DOTS:
		for r in facility.rangings: # only the one with theirs in it listens
			r.told_lost(multiplayer.get_remote_sender_id(), of, data.decompress((of + 7) >> 3, FileAccess.COMPRESSION_DEFLATE))

# --- Secondary systems and faults ---

func _maybe_break(chance: float) -> void:
	if randf() >= chance or tutorial:
		return
	var options := ["ventilation", "doors"]
	if not events.lights_broken and not lifted():
		options.append("lights")
	break_system(options.pick_random())

## The sprinklers never fail by chance: see _panel_down.
func break_system(kind: String) -> void:
	_system_broke.rpc(kind, randi())

@rpc("authority", "call_local", "reliable")
func _system_broke(kind: String, layout_seed: int) -> void:
	broken[kind] = broken.get(kind, 0) + 1
	seed(layout_seed)
	match kind:
		"sprinklers":
			raining = true
			facility.rain(layout_seed)
		"ventilation":
			facility.vent_smoke()
		"lights":
			events.break_lights()
		"doors":
			events.break_doors()
	randomize()
	if not lifted():
		cues.broke(kind)

func flicker_lights() -> void:
	_flicker.rpc()

@rpc("authority", "call_local", "reliable")
func _flicker() -> void:
	facility.flicker()

func gear_fault(kind: String) -> void:
	_gear_fault.rpc(kind)

@rpc("authority", "call_local", "reliable")
func _gear_fault(kind: String) -> void:
	if kind == "ghost":
		var near := facility.random_cell_near(facility.cell_of(player.global_position), 2)
		player.radar.ping(facility.cell_pos(near))
	else:
		player.lidar.corrupt(Tuning.LIDAR_CORRUPT_DOTS * 2)

# --- Growing a teammate again ---
# Co-op only. Whoever is caught lies where they fell. Somebody can carry what is left of
# them to the cloning chamber, and the tank there makes them again. It hums, which an
# entity close by can hear. The host decides; everybody counts along.

var remains := {} ## peer id of somebody caught -> their Remains, while those lie about
var carried := {} ## peer id -> whose remains they have with them
var in_tank := 0 ## peer id of whoever is growing, or 0
var tank_left := 0.0 ## seconds until they step out
var tank_whole := 1.0 ## and how many it takes in all
var grown := {} ## peer id -> how many times they have been through it
var _tank_noise := 0.0
var _own_dots := PackedVector3Array() ## what our own lidar had drawn, while we look at others' dots
var _away := false ## we do

## They lie there as they fell, or in a sack.
func _lay_remains(id: int, pos: Vector3, bagged: bool) -> void:
	var r := Remains.new()
	r.game = self
	r.id = id
	r.bagged = bagged
	remains[id] = r
	world.add_child(r)
	r.position = floor_under(pos) + Vector3.UP * Remains.UP
	r.rotation.y = pos.x * 7.0

func request_remains(id: int) -> void:
	_remains_wanted.rpc_id(1, id)

@rpc("any_peer", "call_local", "reliable")
func _remains_wanted(id: int) -> void:
	take_remains(players.get(multiplayer.get_remote_sender_id()), id)

## Host only, like the next two.
func take_remains(p: Player, id: int) -> void:
	var r: Remains = remains.get(id)
	if state == State.PLAY and r and p in living() and not carried.has(p.peer_id) and r.can_go() and p.global_position.distance_to(r.global_position) < 4.0:
		_remains_taken.rpc(id, p.peer_id)

## This player is out of the run: what they carried stays where they were, or just
## inside the hatch if they got out with it.
func _drop_remains(p: Player) -> void:
	if state != State.PLAY or not carried.has(p.peer_id):
		return
	_remains_dropped.rpc(p.peer_id, beside(left_at(facility.cell_pos(facility.exit_cell) if p.escaped else p.global_position), p.global_rotation.y))

## Room on the floor next to this spot.
func beside(from: Vector3, yaw: float) -> Vector3:
	var space := get_world_3d().direct_space_state
	for i in 8: # beside their own body, not under it
		var way := Vector3.RIGHT.rotated(Vector3.UP, yaw + i * TAU / 8.0)
		if space.intersect_ray(PhysicsRayQueryParameters3D.create(from + Vector3.UP * 0.3, from + Vector3.UP * 0.3 + way * 1.2, 1)).is_empty():
			return from + way * 0.8
	return from

@rpc("authority", "call_local", "reliable")
func _remains_taken(id: int, by: int) -> void:
	var r: Remains = remains.get(id)
	var p: Player = players.get(id)
	if r == null or p == null:
		return
	if not r.bagged:
		var at := floor_under(r.global_position)
		facility._flat(at + Vector3.UP * 0.006, 0.8, Remains.stain())
		_forget_dots(AABB(at + Vector3(-1.1, 0.03, -1.1), Vector3(2.2, 0.5, 2.2)))
		p.thief.taken()
	remains.erase(id)
	r.queue_free()
	carried[by] = id
	if by == player.peer_id:
		Sfx.play("pickup", -8.0, 0.7)

@rpc("authority", "call_local", "reliable")
func _remains_dropped(by: int, pos: Vector3) -> void:
	if carried.has(by):
		_lay_remains(carried[by], pos, true)
		carried.erase(by)

## What the control in the cloning chamber offers this player; "" for nothing.
func clone_prompt() -> String:
	if can_sample(player):
		return "[%s] LEAVE A BLOOD SAMPLE" % Settings.key("interact")
	if state != State.PLAY or in_tank != 0 or player not in living() or not carried.has(player.peer_id):
		return ""
	return "[%s] PUT %s IN" % [Settings.key("interact"), profiles.name_of(carried[player.peer_id])]

## Put the remains you are carrying into the machine.
func request_clone() -> void:
	_clone_wanted.rpc_id(1)

@rpc("any_peer", "call_local", "reliable")
func _clone_wanted() -> void:
	feed_tank(players.get(multiplayer.get_remote_sender_id()))

func feed_tank(p: Player) -> void:
	if can_sample(p) and _at_tank(p):
		_leave_sample(p)
		return
	if state != State.PLAY or in_tank != 0 or p not in living() or not carried.has(p.peer_id) or not _at_tank(p):
		return
	var id: int = carried[p.peer_id]
	_tank_noise = 0.0
	_clone_begins.rpc(p.peer_id, id, Tuning.CLONE_TIME + Tuning.CLONE_TIME_MORE * grown.get(id, 0))

## Within reach of its control, wherever the machine has that.
func _at_tank(p: Player) -> bool:
	var lab := facility.clone_lab
	if lab == null:
		return false
	for n: Node3D in get_tree().get_nodes_in_group("interactable"):
		if (n == lab or lab.is_ancestor_of(n)) and p.global_position.distance_to(n.global_position * Vector3(1, 0, 1)) < 4.0:
			return true
	return false

@rpc("authority", "call_local", "reliable")
func _clone_begins(by: int, id: int, seconds: float) -> void:
	if not players.has(id):
		return
	carried.erase(by)
	in_tank = id
	tank_left = seconds
	tank_whole = seconds
	facility.clone_lab.begin(players[id].number, seconds)

func _run_tank(dt: float) -> void:
	for p in living():
		p.safe = maxf(0.0, p.safe - dt)
	if in_tank == 0:
		return
	tank_left = maxf(0.0, tank_left - dt)
	if not multiplayer.is_server():
		return
	_tank_noise -= dt
	if _tank_noise <= 0.0 and tank_left > 1.0: # never as they step out
		_tank_noise = Tuning.CLONE_NOISE_EVERY
		NoiseBus.emit_noise(facility.to_global(facility.clone_lab.out_spot), Tuning.NOISE_CLONE)
	if tank_left <= 0.0 and sample == Sample.GROWING:
		_sample_ready()
	elif tank_left <= 0.0:
		_clone_steps_out.rpc(in_tank)

@rpc("authority", "call_local", "reliable")
func _clone_steps_out(id: int) -> void:
	var p: Player = players.get(id)
	if in_tank != id or p == null:
		return
	var lab := facility.clone_lab
	in_tank = 0
	tank_left = 0.0
	grown[id] = grown.get(id, 0) + 1
	p.grow_back(facility.to_global(lab.out_spot), facility.global_rotation.y + lab.out_yaw)
	record.back(p, run_time)
	lab.done()
	if p == player:
		_own_eyes()
	else:
		say(profiles.name_of(p.peer_id) + "  BACK")

## Alive again: nothing is left of dying, or of looking through somebody else's eyes.
func _own_eyes() -> void:
	Feats.came_back()
	if watched and is_instance_valid(watched):
		watched.body_mesh.visible = true
	watched = null
	lost_sight = 0.0
	dead_for = 0.0
	kill_clock = -1.0
	drown_clock = -1.0
	if is_instance_valid(kill_lamp):
		kill_lamp.queue_free()
	dread = 0.0
	jolt = 0.0
	heartbeat = 0.0
	message_left = 0.0
	if _away:
		player.lidar.load_dots(_own_dots) # those under water by now go little by little: see Lidar._wash
		_away = false
		_own_dots = PackedVector3Array()

# --- A second life, alone ---
# Nobody is there to carry you to the tank, so you have to have been there before: leave a
# sample, and the machine makes another of you, which waits. If you
# are caught after that you come to in there, in the same run, once. That also goes for the
# way out: the entity is all over the place then, and you have the whole building to cross
# again. But once the last panel is down it is too late to start.

enum Sample { NONE, GROWING, WAITING, SPENT }
var sample := Sample.NONE
var wake_clock := -1.0 ## seconds since you came to in the tank; below 0 if you are not in it

func can_sample(p: Player) -> bool:
	return state == State.PLAY and not together and (not tutorial or advanced) and not lifted() and sample == Sample.NONE and facility.clone_lab != null and p in living()

## Caught, but not for good. Whoever got out has no use for it: the run is over.
func second_life() -> bool:
	return not together and sample == Sample.WAITING and not player.escaped

func _leave_sample(p: Player) -> void:
	sample = Sample.GROWING
	in_tank = p.peer_id
	var secs := Tuning.SAMPLE_LESSON if tutorial else Tuning.SAMPLE_TIME
	tank_left = secs
	tank_whole = secs
	_tank_noise = 0.0
	monster.woken = true # no quiet start for anybody who is getting a second life
	jolt = maxf(jolt, 0.12)
	facility.clone_lab.begin(p.number, secs, true)

## A heart beats twice, and it is not the one in your chest.
func _sample_ready() -> void:
	sample = Sample.WAITING
	in_tank = 0
	facility.clone_lab.hold()
	for i in 2:
		var t := world.create_tween()
		t.tween_interval(0.01 + i * 1.1)
		t.tween_callback(Sfx.play.bind("heart", -9.0, 0.7))

## The kill is over, and it is dark. Your old body stays where it fell.
func _rouse() -> void:
	sample = Sample.SPENT
	wake_clock = 0.0
	_lay_old_body()
	_lead_away()
	facility.clone_lab.rouse()

func _lay_old_body() -> void:
	var old := Player.new()
	old.game = self
	old.number = player.number
	old.local = false
	old.alive = false
	old.position = left_at(player.global_position)
	old.rotation.y = player.global_rotation.y
	world.add_child(old)
	old.remove_from_group("radar_contact")
	old.thief.caught()
	old.thief._let_fall(-old.global_basis.z, 0.55)
	old.thief.held_for = 1.0 # it has been lying there for a while

## It has lost interest in what it killed. If that was close to the tank it has gone.
func _lead_away() -> void:
	var tank := facility.to_global(facility.clone_lab.out_spot)
	if Crawlways.inside(monster.global_position) or facility.path_distance(monster.global_position, tank) < Tuning.WAKE_DISTANCE:
		var best := -1.0
		for i in 16:
			var c := facility.cell_pos(facility.random_cell())
			var d := facility.path_distance(c, tank)
			if d > best and d < INF:
				best = d
				monster.global_position = c
			if best >= Tuning.WAKE_DISTANCE:
				break
		monster.net_pos = monster.global_position
	monster.target = monster.global_position
	monster.prey = null
	monster.aggression = 0.0
	monster.rage = 0.0
	monster.leap = -1.0
	monster.tired = maxf(monster.tired, Tuning.WAKE_TIME + Tuning.WAKE_MERCY)
	if monster.docile <= 0.0 and monster.state != Monster.S.STUN and not escaping:
		monster.state = Monster.S.WANDER

## In the tank until it has drained, and then out through the glass and down the step.
func _come_to(dt: float) -> void:
	var lab := facility.clone_lab
	var before := wake_clock
	wake_clock += dt
	var t := wake_clock
	if before < 0.5 and t >= 0.5 or before < 1.7 and t >= 1.7:
		Sfx.play("heart", -10.0, 0.8)
	if before < Tuning.WAKE_OPEN and t >= Tuning.WAKE_OPEN:
		lab.done()
	lab.glow = 1.0 # it goes out behind you
	var out := smoothstep(Tuning.WAKE_OPEN + 0.9, Tuning.WAKE_TIME, t)
	var afloat := 1.0 - smoothstep(0.6, Tuning.WAKE_OPEN, t)
	var at := Vector3(0.05 * sin(t * 1.3) * afloat, CloneLab.FLOOR + 1.45 + 0.10 * afloat - 0.06 * sin(PI * out), 0.10)
	at = at.lerp(Vector3(0, 1.6, 1.5), out)
	var nod := lerpf(-0.55, -0.02, smoothstep(0.8, Tuning.WAKE_TIME - 0.4, t)) + 0.03 * sin(t * 2.1) * (1.0 - out)
	var turn := Basis(Vector3.UP, PI + 0.10 * sin(t * 0.9) * (1.0 - out)) * Basis(Vector3.RIGHT, nod) * Basis(Vector3.BACK, 0.16 * afloat * sin(t * 1.1 + 0.6))
	player.cam.global_transform = lab.global_transform * Transform3D(turn, at)
	if t < Tuning.WAKE_TIME:
		return
	wake_clock = -1.0
	player.grow_back(facility.to_global(lab.out_spot), facility.global_rotation.y + lab.out_yaw)
	record.back(player, run_time)
	_own_eyes()

## Something has moved: the dots on it are wrong now, also those put aside.
func _forget_dots(box: AABB) -> void:
	player.lidar.forget(box)
	if _away:
		_own_dots = PackedVector3Array(Array(_own_dots).filter(func(p: Vector3) -> bool: return not box.has_point(p)))

## Whoever this was has left the game, and so has what was left of them.
func _clear_remains(id: int) -> void:
	if remains.has(id):
		remains[id].queue_free()
		remains.erase(id)
	for by: int in carried.keys():
		if carried[by] == id or by == id:
			carried.erase(by)
	if in_tank == id:
		_empty_tank()

func _empty_tank() -> void:
	if in_tank != 0:
		in_tank = 0
		tank_left = 0.0
		facility.clone_lab.cancel()

# --- Dying, escaping, leaving ---

func catch_player(p: Player) -> void:
	if god or tutorial: # the whole scene, but you walk away from it
		p.stop_climbing()
		if god and not tutorial: # the lesson puts both of you back itself
			spared = p.peer_id
		if p == player:
			_grab()
		else:
			_seized.rpc_id(p.peer_id)
		return
	spared = 0
	_lose_tracker(p)
	_empty_dock(p)
	_drop_remains(p)
	loot.drop(p)
	_player_caught.rpc(p.peer_id, p.global_position)
	job.note("death")
	_check_over()

@rpc("authority", "call_local", "reliable")
func _player_caught(id: int, at: Vector3) -> void:
	var p: Player = players.get(id)
	if p == null or not p.alive:
		return
	# They lie where the host saw them, for everybody. Each computer's own idea of that is a
	# moment old, and by a hatch a moment is the difference between two floors.
	if p != player:
		p.global_position = at
		p.net_pos = at
	record.gone(p, false, run_time)
	p.alive = false
	p.remove_from_play()
	if co_op() and facility.clone_lab:
		_lay_remains(id, at, false)
	if p != player:
		say(profiles.name_of(id) + "  DOWN")
		return
	dead_for = 0.0
	_grab()

var spared := 0 ## host only: peer id of whoever it has hold of and will have to let go

## For a guest who will walk away from it: only on their own computer. For the others
## nothing has happened, and the host's entity lets go by itself.
@rpc("authority", "call_remote", "reliable")
func _seized() -> void:
	if state != State.PLAY or not player.alive or player.escaped or kill_clock >= 0.0:
		return
	player.stop_climbing()
	_grab()

## It cannot know about this one: what F3 does in practice, for everybody, and what the
## tutorials do to you.
func unnoticed(p: Player) -> bool:
	return unseen and (p == player or practice.active())

## It has them already.
func held(p: Player) -> bool:
	return p == player and kill_clock >= 0.0 or p.peer_id == spared

# --- Drowning ---
# In the tunnels, once they are full to the roof: see Crawlways and Player._drown. No
# entity, no scream. The host has the last word, as with everything that ends somebody.

var dry := 0.0 ## seconds of rain_age in which the pipes had run dry, during the hush

## Somebody goes through this hatch, or the entity does, `hard`: its lid moves for everybody.
## From any computer. Only for the eye: whoever calls it plays the sound.
func swing_hatch(index: int, hard: bool) -> void:
	_hatch_swings.rpc(index, hard)

@rpc("any_peer", "call_local", "reliable")
func _hatch_swings(index: int, hard: bool) -> void:
	if world and facility.crawl and index >= 0 and index < facility.crawl.hatches.size():
		facility.crawl.hatches[index].swing(hard)

## The local player has nothing left to breathe.
func report_drowned() -> void:
	_drowned_wanted.rpc_id(1)

@rpc("any_peer", "call_local", "reliable")
func _drowned_wanted() -> void:
	var p: Player = players.get(multiplayer.get_remote_sender_id())
	# The guests' water may be a moment ahead of the host's
	if state == State.PLAY and p in living() and p.crawling() and facility.crawl.level > 0.97:
		drown_player(p)

## Host only.
func drown_player(p: Player) -> void:
	if god:
		return
	_lose_tracker(p)
	_empty_dock(p)
	_drop_remains(p)
	loot.drop(p)
	var out := ashore(p.global_position)
	_player_drowned.rpc(p.peer_id, out)
	job.note("death")
	_check_over()

## By the hatch nearest to somebody in the tunnels, up in the building.
func ashore(p: Vector3) -> Vector3:
	var ladder := facility.crawl.nearest(p)
	var lid := ladder.other() if ladder else facility.crawl.hatches[0]
	return beside(floor_under(lid.global_position), p.x)

## The floor below this point: the building's, or the tunnels'.
func floor_under(p: Vector3) -> Vector3:
	return Vector3(p.x, Crawlways.FLOOR if Crawlways.inside(p) else 0.0, p.z)

## And where something dropped there ends up: the water brings up whatever it finds.
func left_at(p: Vector3) -> Vector3:
	return ashore(p) if Crawlways.inside(p) and facility.crawl.flooded() else floor_under(p)

@rpc("authority", "call_local", "reliable")
func _player_drowned(id: int, out: Vector3) -> void:
	var p: Player = players.get(id)
	if p == null or not p.alive:
		return
	record.gone(p, false, run_time, true)
	p.alive = false
	if p == player:
		drown_clock = 0.0
		drown_from = p.cam.global_transform
		dead_for = 0.0
		Sfx.play("drown", -3.0)
	else:
		Sfx.play_at("drown", world, p.global_position, -8.0, 14.0)
		say(profiles.name_of(id) + "  DOWN")
	if co_op(): # alone, your body comes up if there is a second life: see _lay_old_body
		p.global_position = out
		p.net_pos = out
		p.remove_from_play(true)
		if facility.clone_lab:
			_lay_remains(id, out, false)
	else:
		p.remove_from_play(true)

## Host only. Once the tunnels are full, what was left in them comes up by the hatches, or
## nobody could ever fetch it.
func _float_up() -> void:
	if not facility.crawl.flooded():
		return
	for id: int in remains:
		if Crawlways.inside(remains[id].global_position) and remains[id].can_go():
			_remains_afloat.rpc(id, ashore(remains[id].global_position))
	loot.float_up()
	if tracker and Crawlways.inside(tracker.global_position):
		_tracker_afloat.rpc(ashore(tracker.global_position))

@rpc("authority", "call_local", "reliable")
func _remains_afloat(id: int, out: Vector3) -> void:
	var r: Remains = remains.get(id)
	var p: Player = players.get(id)
	if r == null or p == null:
		return
	r.position = out + Vector3.UP * Remains.UP
	if not r.bagged and p.thief:
		p.global_position = out
		p.net_pos = out
		p.thief.washed_up()

@rpc("authority", "call_local", "reliable")
func _tracker_afloat(out: Vector3) -> void:
	if tracker:
		tracker.position = out + Vector3.UP * 0.035

## Seconds your own end takes, before anything else is shown.
func dying_for() -> float:
	return Tuning.DROWN_TIME if drown_clock >= 0.0 else Tuning.KILL_TIME + 0.6

## Nothing holds you up any more: down, and over onto your side, and it gets dark.
func _play_drown(dt: float) -> void:
	drown_clock = minf(drown_clock + dt, Tuning.DROWN_TIME + 1.0)
	var k := smoothstep(0.0, 1.0, drown_clock / Tuning.DROWN_TIME)
	var at := drown_from
	at.origin.y = lerpf(at.origin.y, Crawlways.FLOOR + 0.16, k)
	at.origin += at.basis.x * 0.05 * sin(drown_clock * 1.4) * (1.0 - k)
	at.basis = at.basis * Basis(Vector3.BACK, 0.9 * k) * Basis(Vector3.RIGHT, 0.35 * k + 0.05 * sin(drown_clock * 2.0) * (1.0 - k))
	player.cam.global_transform = at

## How dark it is by now, 0 to 1.
func drowned() -> float:
	return smoothstep(0.25, 0.85, drown_clock / Tuning.DROWN_TIME) if drown_clock >= 0.0 else 0.0

## The kill scene starts. EntityBody poses the same moments from Monster.S.KILL.
func _grab() -> void:
	hack.close()
	board.close()
	player.busy = true
	kill_clock = 0.0
	kill_from = player.cam.global_transform
	# It turns to you, and you to it.
	var to := (player.global_position - monster.global_position) * Vector3(1, 0, 1)
	if to.length() < 0.05:
		to = player.global_basis.z
	kill_bore = facility.crawl != null and player.crawling()
	if kill_bore:
		to = KillScene.along(facility.crawl, player.global_position, monster.global_position)
	kill_away = to.normalized()
	monster.rotation.y = atan2(-to.x, -to.z)
	monster.net_yaw = monster.rotation.y
	monster.net_pos = monster.global_position
	monster.state = Monster.S.KILL
	monster.timer = Tuning.KILL_TIME
	kill_slow = hunted < Tuning.KILL_HUNTED
	kill_way = (kill_way + randi_range(1, 2)) % 3 as KillScene.Way # never the same twice running
	kill_side = [-1.0, 1.0].pick_random()
	if kill_bore:
		kill_way = KillScene.way_in_bore(-kill_from.basis.z, kill_away, kill_last)
		kill_last = kill_way
		kill_spot = KillScene.spot_in_bore(facility.crawl, player.global_position, kill_away, kill_way)
		monster.body.kill_lie = KillScene.lying(facility.crawl)
		monster.body.seize(kill_spot, kill_slow, kill_side)
	else:
		kill_spot = KillScene.spot(player.get_world_3d().direct_space_state, player.global_position, to, kill_side)
		monster.body.kill_lie = KillScene.LIE
		monster.body.seize(_lying_at(Tuning.KILL_TIME) * Vector3(1, 0, 1), kill_slow, kill_side)
	kill_lamp = OmniLight3D.new()
	kill_lamp.light_color = Color(1.0, 0.62, 0.52)
	kill_lamp.light_energy = 0.0
	kill_lamp.shadow_enabled = true
	world.add_child(kill_lamp)
	for s in Sfx.get_children(): # nothing else is left to hear
		if s is AudioStreamPlayer:
			s.stop()
			s.queue_free()
	Sfx.play("kill_seize", -4.0)

## Where your eyes are, this long after the grab: through the air, onto the floor, and along it.
func _lying_at(k: float) -> Vector3:
	if kill_bore:
		return _lying_in_bore(k)
	var from := kill_from.origin
	var flat := kill_spot - from * Vector3(1, 0, 1)
	var fly := clampf((k - 0.04) / (Tuning.KILL_SLAM - 0.04), 0.0, 1.0)
	var after := maxf(0.0, k - Tuning.KILL_SLAM)
	var along := 0.72 * fly + 0.28 * (1.0 - exp(-after * 14.0)) if after > 0.0 else 0.72 * fly
	if kill_way == KillScene.Way.HAULED:
		along -= 0.5 * smoothstep(KillScene.HAUL.x, KillScene.HAUL.y, after)
	var y := lerpf(from.y + 0.14 * sin(fly * PI), KillScene.LOW, fly * fly)
	if after > 0.0: # off it again, and down
		y = lerpf(KillScene.LOW, KillScene.LIE, smoothstep(0.0, 0.3, after)) + 0.13 * sin(PI * clampf(after / 0.17, 0.0, 1.0))
	return from * Vector3(1, 0, 1) + flat * along + Vector3.UP * y

## The same in a tunnel: straight down on to the floor of it. Hauled, it lets you lie for a
## moment first, and then you go back the way it came.
func _lying_in_bore(k: float) -> Vector3:
	var flat := Vector3(1, 0, 1)
	var fly := clampf((k - 0.04) / (Tuning.KILL_SLAM - 0.04), 0.0, 1.0)
	var after := maxf(0.0, k - Tuning.KILL_SLAM)
	var on := kill_spot * flat
	if kill_way == KillScene.Way.HAULED:
		on += kill_away * KillScene.PULL * (1.0 - smoothstep(KillScene.HAUL.x, KillScene.HAUL.y, after))
	var lie := monster.body.kill_lie
	var y := lerpf(kill_from.origin.y - Crawlways.FLOOR, KillScene.LOW, fly * fly)
	if after > 0.0:
		y = lerpf(KillScene.LOW, lie, smoothstep(0.0, 0.3, after)) + 0.05 * sin(PI * clampf(after / 0.17, 0.0, 1.0))
	return (kill_from.origin * flat).lerp(on, smoothstep(0.0, 1.0, fly)) + Vector3.UP * (Crawlways.FLOOR + y)

## Seized, thrown down, and looked in the face. Then it strikes.
func _play_kill(dt: float) -> void:
	var before := kill_clock
	kill_clock += dt
	var k := kill_clock
	if k > Tuning.KILL_TIME:
		if player.alive and player.busy and before <= Tuning.KILL_TIME: # spared, even if that is over by now
			_let_go()
		elif is_instance_valid(kill_lamp):
			kill_lamp.queue_free()
		return
	var slam := Tuning.KILL_SLAM
	var strike := KillScene.strike(kill_slow)
	var there := KillScene.there(kill_slow)
	var over := slam + 0.16
	var now := func(at: float) -> bool: return before < at and k >= at
	if now.call(slam):
		Sfx.play("kill_slam", 6.0, randf_range(0.94, 1.04))
		if kill_bore: # the whole tunnel rings with it
			Sfx.play("duct_bang%d" % randi_range(1, 3), 2.0, 0.8)
		if facility.in_puddle(kill_spot) or kill_bore and facility.crawl.level > 0.05:
			Sfx.play("splash", 0.0, 0.8)
	if kill_way != KillScene.Way.BACK and now.call(slam + KillScene.HAUL.x):
		Sfx.play("kill_haul", -5.0, randf_range(0.92, 1.08))
	if kill_slow and now.call(there - 0.15):
		Sfx.play("kill_breath", -9.0, randf_range(0.95, 1.05))
	if now.call(strike):
		Sfx.play("kill_strike", 6.0, randf_range(0.95, 1.03))
		Sfx.play("kill_screech", 4.0, randf_range(0.94, 1.05)) # and goes on in the dark
	var after := maxf(0.0, k - slam)
	var face := monster.body.face().lerp(monster.body.mouth(), 0.4)
	var away := (kill_spot - monster.global_position) * Vector3(1, 0, 1)
	away = kill_away if kill_bore else away.normalized() if away.length() > 0.1 else -monster.global_basis.z
	var eye := _lying_at(k)
	var striking := smoothstep(strike, strike + Tuning.KILL_CUT, k)
	# What you see of it: its face, then the room going over, then its face again
	if k < strike: # too near to follow after that
		kill_aim = (face - eye).normalized()
	var at := kill_aim
	var up_at_it := Basis.looking_at(at, away if absf(at.dot(away)) < 0.97 else Vector3.UP)
	var fly := smoothstep(0.03, slam, k)
	var view: Basis
	if kill_way == KillScene.Way.FACE: # the floor comes up at you; then it turns you over
		var down := Basis.looking_at((Vector3.DOWN + away * 0.30).normalized(), away)
		var turned := smoothstep(KillScene.TURNED.x, KillScene.TURNED.y, after)
		view = _between(kill_from.basis, Basis(away, kill_side * 0.5) * down, fly)
		view = Basis(away, kill_side * PI * turned) * view
		view = _between(view, up_at_it, smoothstep(0.6, 1.0, turned))
	else:
		var ceiling := Basis.looking_at((Vector3.UP - away * 0.25).normalized(), away)
		view = _between(kill_from.basis, Basis(away, kill_side * 0.75) * ceiling, fly)
		view = _between(view, up_at_it, smoothstep(0.02, 0.20, after))
	var rough := 0.02 * (1.0 - smoothstep(0.0, slam, k)) + (0.055 * exp(-after * 10.0) if after > 0.0 else 0.0) + 0.0015 + 0.03 * striking
	eye += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * rough
	eye.y = maxf(eye.y, (Crawlways.FLOOR if kill_bore else 0.0) + 0.09)
	view = view * Basis.from_euler(Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * rough * 1.6)
	player.cam.global_transform = Transform3D(view.orthonormalized(), eye)
	# A little light, from nowhere in particular. It goes out once, as your head hits the
	# floor, and comes back as next to nothing: never a flicker.
	var out := smoothstep(slam - 0.02, slam, k) * (1.0 - smoothstep(slam + 0.07, over + 0.14, k))
	kill_lamp.light_energy = smoothstep(0.0, 0.05, k) * (1.0 - out) * lerpf(Tuning.KILL_LIGHT.x, Tuning.KILL_LIGHT.y, smoothstep(slam, over, k))
	kill_lamp.omni_range = lerpf(3.5, 1.5, smoothstep(slam, over, k))
	var beside := away.cross(Vector3.UP) * kill_side
	kill_lamp.global_position = eye.lerp(face, 0.55) + beside * 0.36 + away * 0.16

func _between(a: Basis, b: Basis, share: float) -> Basis:
	return Basis(a.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), share))

func _let_go() -> void:
	kill_clock = -1.0
	kill_lamp.queue_free()
	player.busy = false
	player.cam.transform = Transform3D(Basis(), Vector3(0, player.eyes(), 0))
	if tutorial:
		lesson.put_back()
		return
	if multiplayer.is_server() and spared == player.peer_id:
		monster.let_go()
	say("YOU WOULD HAVE DIED THERE", 3.0)

## Tunnel vision, shaking hands and hard breathing as the entity gets close.
func _feel_fear(dt: float) -> void:
	var want := 0.0
	if state == State.PLAY and player and player.alive and not player.escaped and not paused:
		var d := apart(player.global_position)
		var near := clampf(1.0 - (d - 1.3) / Tuning.DREAD_RANGE, 0.0, 1.0)
		if monster.state == Monster.S.CHASE:
			want = lerpf(0.35, 1.0, near) if d < Tuning.DREAD_RANGE * 1.5 else 0.2
		elif not in_dead_air(): # in there, nothing warns you
			want = maxf(0.0, near - 0.35) * 0.75
	var held := kill_clock >= 0.0 and kill_clock <= Tuning.KILL_TIME
	held_breath = 1.0 if held else move_toward(held_breath, 0.0, dt * 0.8)
	hunted = hunted + dt if monster and monster.state == Monster.S.CHASE else maxf(0.0, hunted - dt * 0.5)
	if kill_clock >= 0.0:
		dread = lerpf(0.75, 0.45, smoothstep(0.0, Tuning.KILL_SLAM, kill_clock))
	else:
		dread = move_toward(dread, want, dt * (0.9 if want > dread else 0.35))
	jolt = move_toward(jolt, 0.0, dt * 0.9)
	var running := state == State.PLAY and escaping and player and player.alive and not player.escaped
	rush = move_toward(rush, 1.0 if running else 0.0, dt * 0.8)
	var sight := 1.0 - (1.0 - dread) * (1.0 - Tuning.ADRENALINE_SIGHT * rush) # never past the worst that fear can do
	if player and player.alive and not player.escaped: # the water, and then the last of your air
		sight = 1.0 - (1.0 - sight) * (1.0 - 0.38 * player.tight()) * (1.0 - 0.75 * (1.0 - player.air) * float(player.under()))
	elif drown_clock >= 0.0:
		sight = 1.0
	if player and player.alive: # your own lungs, if you are holding your breath
		sight = 1.0 - (1.0 - sight) * (1.0 - 0.1 * float(player.holding) - 0.45 * player.strain())
	fear.visible = sight > 0.01 and state in [State.PLAY, State.DEAD]
	grain.visible = state in [State.INTRO, State.PLAY, State.DEAD, State.WON]
	var mat: ShaderMaterial = fear.material
	mat.set_shader_parameter("dread", sight)
	mat.set_shader_parameter("blood", 1.0 if kill_clock >= 0.0 and KillScene.black(kill_clock, kill_slow) else 0.0)
	# Crawling is hard work, and harder the less room there is to breathe in
	var lungs := maxf(dread, maxf(0.16 * player.effort(), 0.9 * player.tight())) if state == State.PLAY and player.alive else dread
	var loud := lungs > 0.08 and state == State.PLAY and kill_clock < 0.0 and not player.holding and not player.under() and drown_clock < 0.0
	if loud != breathing.playing:
		breathing.playing = loud
	breathing.volume_db = lerpf(-38.0, -14.0, lungs)
	breathing.pitch_scale = lerpf(0.9, 1.5, lungs)
	if player and kill_clock < 0.0 and player.alive:
		var shake := dread * dread * 0.013 + jolt * 0.05
		player.cam.h_offset = randf_range(-1, 1) * shake
		player.cam.v_offset = randf_range(-1, 1) * shake
		player.cam.rotation.z = sin(Time.get_ticks_msec() * 0.0031) * 0.022 * dread + randf_range(-1, 1) * shake * 0.35 + player.lean
		player.cam.fov = 75.0 - Tuning.DREAD_ZOOM * dread
	elif player:
		player.cam.h_offset = 0.0
		player.cam.v_offset = 0.0
		# Wide as you go down, then nothing left in the world but its face
		var wide := lerpf(75.0, 92.0, smoothstep(0.0, Tuning.KILL_SLAM, kill_clock))
		var stare := lerpf(wide, 56.0, smoothstep(Tuning.KILL_SLAM, KillScene.there(kill_slow), kill_clock))
		player.cam.fov = lerpf(stare, 84.0, smoothstep(0.0, Tuning.KILL_CUT, kill_clock - KillScene.strike(kill_slow))) if kill_clock >= 0.0 else 75.0

# --- Cheats ---

## What a function key does in practice, whatever the mode. The player's own keys go
## through Practice.key, which asks for the mode first.
func _cheat_key(k: Key) -> bool:
	return practice.flip(k)

## Plain white light for you alone, or not. The entity's eyesight does not change.
func light_up() -> void:
	sun.visible = bright
	look_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR if bright else Environment.AMBIENT_SOURCE_DISABLED
	look_env.ambient_light_color = Color.WHITE
	look_env.ambient_light_energy = 0.55
	graphics.apply()

@rpc("any_peer", "call_local", "reliable")
func _player_out() -> void:
	var p: Player = players.get(multiplayer.get_remote_sender_id())
	if p == null or p.escaped or not p.alive:
		return
	record.gone(p, true, run_time)
	p.escaped = true
	if p == player:
		Feats.got_out() # before anything of theirs is put away
	p.remove_from_play()
	if co_op() and p != player:
		say(profiles.name_of(p.peer_id) + "  OUT")
	if multiplayer.is_server():
		_empty_dock(p)
		_drop_remains(p)
		loot.got_out(p)
		_check_over()

func _on_peer_left(id: int) -> void:
	var p: Player = players.get(id)
	if p == null or not multiplayer.is_server():
		return
	_lose_tracker(p)
	_empty_dock(p)
	_drop_remains(p)
	loot.drop(p)
	_player_gone.rpc(id)
	_check_over()

@rpc("authority", "call_local", "reliable")
func _player_gone(id: int) -> void:
	var p: Player = players.get(id)
	if p:
		say(profiles.name_of(id) + "  DISCONNECTED")
		if watched == p:
			watched = null
		_clear_remains(id)
		p.remove_from_play()
		players.erase(id)
		p.queue_free()

## The run ends once nobody is left inside. One survivor is enough to win.
func _check_over() -> void:
	if state != State.PLAY or not living().is_empty() or second_life() or wake_clock >= 0.0:
		return
	job.settle()
	_finish.rpc(players.values().any(func(p: Player) -> bool: return p.escaped))

@rpc("authority", "call_local", "reliable")
func _finish(won: bool) -> void:
	state = State.WON if won else State.DEAD
	paused = false
	hack.close()
	board.close()
	hud.end_time = 0.0
	_empty_tank()
	parting = player.cam.global_transform
	if not player.escaped or watched: # you did not make it, or went back in to watch the others
		parting = Transform3D(Basis(Vector3.UP, PI), facility.outside.global_position + Vector3(0, 1.6, Outside.TUNNEL + 1.0))
	for s in facility.speakers:
		s.set_on(false)
	if won and player.escaped and fair and not tutorial:
		new_best = Settings.got_out(level, together, run_time)
	if not tutorial:
		recap.prepare(record, won)
	Feats.finished(won)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## You got out: a few more steps into the snow, and then you stop and look up.
func _walk_away(_dt: float) -> void:
	var t := hud.end_time
	var gone := 7.0 * (1.0 - exp(-t * 0.28))
	var going := exp(-t * 0.28)
	var ahead := facility.outside.global_position + Vector3(0, 1.6 - absf(sin(gone * 2.1)) * 0.06 * going, Outside.TUNNEL + 3.0 + gone)
	var moon := Basis.looking_at(facility.outside.moon_dir + Vector3(0, 0.03 + 0.012 * sin(t * 0.5), 0))
	var cam := player.cam
	cam.fov = 70.0
	cam.global_transform = Transform3D(parting.basis.orthonormalized().slerp(moon, smoothstep(0.2, 3.5, t)), parting.origin.lerp(ahead, smoothstep(0.0, 2.0, t)))
