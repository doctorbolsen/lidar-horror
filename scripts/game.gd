class_name Game
extends Node3D
## Owns the run: builds the world, tracks panels, and decides win or lose.

enum State { MENU, PLAY, PAUSED, DEAD, WON }

static var skip_menu := false

var state := State.MENU
var escaping := false
var panels_left := 0
var world := Node3D.new()
var facility := Facility.new()
var player := Player.new()
var monster := Monster.new()
var events := RandomEvents.new()
var hud := Hud.new()
var hack := HackUI.new()
var board := BoardUI.new()
var message := ""
var message_left := 0.0
var run_time := 0.0
var heartbeat := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bind_keys()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.BLACK
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	add_child(env)
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	world.add_child(facility)
	facility.build()
	# You start at the locked exit, so you know what you have to get back to.
	player.game = self
	player.position = facility.cell_pos(facility.exit_cell)
	world.add_child(player)
	monster.game = self
	monster.fac = facility
	monster.position = facility.cell_pos(_farthest_cell())
	world.add_child(monster)
	events.game = self
	world.add_child(events)
	panels_left = facility.panels.size()
	for p in facility.panels:
		p.destroyed.connect(_on_panel_destroyed)
	var layer := CanvasLayer.new()
	add_child(layer)
	for ui: Control in [hud, hack, board]:
		ui.set("game", self)
		layer.add_child(ui)
		ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	Sfx.loop("ambience", self, -8.0).play()
	if skip_menu:
		start()

func _farthest_cell() -> Vector2i:
	var best := Vector2i.ZERO
	var best_d := -1.0
	var from := facility.cell_pos(facility.exit_cell)
	for y in Facility.H:
		for x in Facility.W:
			var d := facility.path_distance(from, facility.cell_pos(Vector2i(x, y)))
			if d > best_d:
				best_d = d
				best = Vector2i(x, y)
	return best

func _bind_keys() -> void:
	var keys := {
		"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C], "crank": [KEY_R], "interact": [KEY_E],
		"tool_lidar": [KEY_1], "tool_radar": [KEY_2], "tool_swap": [KEY_Q], "pause": [KEY_ESCAPE],
	}
	for action: String in keys:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for k: Key in keys[action]:
			var e := InputEventKey.new()
			e.physical_keycode = k
			InputMap.action_add_event(action, e)
	var buttons := {"use_tool": MOUSE_BUTTON_LEFT, "spread_up": MOUSE_BUTTON_WHEEL_UP, "spread_down": MOUSE_BUTTON_WHEEL_DOWN}
	for action: String in buttons:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var e := InputEventMouseButton.new()
		e.button_index = buttons[action]
		InputMap.action_add_event(action, e)

func start() -> void:
	state = State.PLAY
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	say("The exit is sealed. Destroy %d lockdown panels." % panels_left, 6.0)

func say(text: String, time := 4.0) -> void:
	message = text
	message_left = time

func _unhandled_input(e: InputEvent) -> void:
	var enter: bool = e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]
	match state:
		State.MENU:
			if enter:
				start()
			elif e.is_action_pressed("pause"):
				get_tree().quit()
		State.PLAY:
			if e.is_action_pressed("pause") and not player.busy:
				_set_paused(true)
		State.PAUSED:
			if e.is_action_pressed("pause") or enter:
				_set_paused(false)
			elif e is InputEventKey and e.pressed and e.keycode == KEY_X:
				get_tree().quit()
		State.DEAD, State.WON:
			if enter:
				skip_menu = true
				get_tree().reload_current_scene()
			elif e.is_action_pressed("pause"):
				get_tree().quit()

func _set_paused(on: bool) -> void:
	state = State.PAUSED if on else State.PLAY
	get_tree().paused = on
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED

func _process(dt: float) -> void:
	if state != State.PLAY:
		return
	run_time += dt
	message_left = maxf(0.0, message_left - dt)
	# Your own heartbeat quickens as the entity closes in.
	var d := player.global_position.distance_to(monster.global_position)
	heartbeat -= dt
	if d < 16.0 and heartbeat <= 0.0:
		heartbeat = lerpf(0.45, 1.2, d / 16.0)
		Sfx.play("heart", lerpf(-4.0, -22.0, d / 16.0))
	if escaping and player.global_position.z > Facility.H * Facility.CELL + 1.5:
		_finish(State.WON)

func open_hack(p: Panel3D) -> void:
	player.busy = true
	hack.open(p)

func open_board(b: SecurityBoard) -> void:
	player.busy = true
	board.open(b)

func _on_panel_destroyed() -> void:
	panels_left -= 1
	if panels_left > 0:
		say("Panel down. %d to go." % panels_left)
		return
	escaping = true
	say("LOCKDOWN LIFTED. GET TO THE EXIT BEFORE IT DOES.", 8.0)
	facility.open_exit()
	Sfx.play("power_down", 0.0, 0.6)
	for s in facility.speakers:
		s.set_on(true)
	monster.start_escape()

func player_caught() -> void:
	if state != State.PLAY:
		return
	var face := monster.global_position + Vector3.UP * 2.2
	player.cam.look_at(face)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1, 0.2, 0.15)
	lamp.light_energy = 2.0
	lamp.omni_range = 5.0
	world.add_child(lamp)
	lamp.global_position = player.cam.global_position
	Sfx.play("screech", 4.0, 0.9)
	_finish(State.DEAD)

func _finish(s: State) -> void:
	state = s
	hack.close()
	board.close()
	hud.end_time = 0.0
	for sp in facility.speakers:
		sp.set_on(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
