class_name Game
extends Node3D
## Owns the run: menus, networking, building the world, and winning or losing.
##
## Every network message goes through this node. The host owns the entity, random
## events and shared objects; each player owns their own movement and gear.
## Solo play takes the same path, with the host simply having no guests.

enum State { MENU, LOBBY, PLAY, DEAD, WON }

const PORT := 24565
const MAX_PLAYERS := 4

var state := State.MENU
var paused := false
var escaping := false
var panels_left := 0
var world: Node3D
var facility: Facility
var players := {} ## peer id -> Player
var player: Player ## the one on this computer
var monster: Monster
var events: RandomEvents
var hud := Hud.new()
var hack := HackUI.new()
var board := BoardUI.new()
var address := LineEdit.new()
var message := ""
var message_left := 0.0
var menu_note := ""
var run_time := 0.0
var heartbeat := 0.0
var dead_for := 0.0
var net_tick := 0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bind_keys()
	var env := WorldEnvironment.new()
	env.environment = Looks.environment()
	add_child(env)
	var layer := CanvasLayer.new()
	add_child(layer)
	for ui: Control in [hud, hack, board]:
		ui.set("game", self)
		layer.add_child(ui)
		ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	address.placeholder_text = "Host's IP address"
	address.alignment = HORIZONTAL_ALIGNMENT_CENTER
	address.visible = false
	address.text_submitted.connect(join_game)
	address.gui_input.connect(func(e: InputEvent) -> void:
		if e.is_action_pressed("pause"):
			address.visible = false
			address.accept_event())
	layer.add_child(address)
	address.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	address.offset_left = -160
	address.offset_right = 160
	address.offset_top = 90
	address.offset_bottom = 130
	Sfx.loop("ambience", self, -8.0).play()
	multiplayer.peer_disconnected.connect(_on_peer_left)
	multiplayer.connected_to_server.connect(func() -> void: menu_note = "Connected. Waiting for the host to start.")
	multiplayer.connection_failed.connect(func() -> void: to_menu("Could not reach that host."))
	multiplayer.server_disconnected.connect(func() -> void: to_menu("The host left the game."))

func _bind_keys() -> void:
	var keys := {
		"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
		"sprint": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C], "crank": [KEY_R], "interact": [KEY_E],
		"tool_lidar": [KEY_1], "tool_radar": [KEY_2], "tool_pinger": [KEY_3], "tool_swap": [KEY_Q], "pause": [KEY_ESCAPE],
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
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(PORT, MAX_PLAYERS - 1) != OK:
		menu_note = "Could not host: port %d is already in use." % PORT
		return
	multiplayer.multiplayer_peer = peer
	menu_note = ""
	state = State.LOBBY

func join_game(ip: String) -> void:
	address.visible = false
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(ip.strip_edges(), PORT) != OK:
		menu_note = "That address does not look right."
		return
	multiplayer.multiplayer_peer = peer
	menu_note = "Connecting to %s..." % ip
	state = State.LOBBY

func to_menu(note := "") -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	_clear_world()
	get_tree().paused = false
	paused = false
	state = State.MENU
	menu_note = note
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

## Host (or solo): start a run on a fresh map for everyone connected.
func start() -> void:
	if multiplayer.multiplayer_peer is ENetMultiplayerPeer:
		multiplayer.multiplayer_peer.refuse_new_connections = true
	var ids := PackedInt32Array([1])
	ids.append_array(multiplayer.get_peers())
	_begin.rpc(randi(), ids)

func _clear_world() -> void:
	hack.close()
	board.close()
	if world:
		remove_child(world)
		world.queue_free()
	world = null
	players = {}
	player = null

@rpc("authority", "call_local", "reliable")
func _begin(map_seed: int, ids: PackedInt32Array) -> void:
	_clear_world()
	world = Node3D.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	# Same seed, same building on every computer.
	seed(map_seed)
	facility = Facility.new()
	world.add_child(facility)
	facility.build()
	randomize()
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
	monster.position = facility.cell_pos(_farthest_cell())
	world.add_child(monster)
	events = RandomEvents.new()
	events.game = self
	world.add_child(events)
	panels_left = facility.panels.size()
	escaping = false
	paused = false
	run_time = 0.0
	dead_for = 0.0
	state = State.PLAY
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	say("The exit is sealed. Destroy %d lockdown panels." % panels_left, 6.0)

func _farthest_cell() -> Vector2i:
	var from := facility.cell_pos(facility.exit_cell)
	var best := facility.exit_cell
	var best_d := -1.0
	for c in facility.cells:
		var d := facility.path_distance(from, facility.cell_pos(c))
		if d > best_d:
			best_d = d
			best = c
	return best

func say(text: String, time := 4.0) -> void:
	message = text
	message_left = time

func _unhandled_input(e: InputEvent) -> void:
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var enter: bool = e.keycode in [KEY_ENTER, KEY_KP_ENTER]
	var back: bool = e.is_action_pressed("pause")
	match state:
		State.MENU:
			if enter:
				start()
			elif e.keycode == KEY_H:
				host_game()
			elif e.keycode == KEY_J:
				address.visible = true
				address.grab_focus.call_deferred()
			elif e.keycode == KEY_X:
				get_tree().quit()
		State.LOBBY:
			if enter and multiplayer.is_server():
				start()
			elif back:
				to_menu()
		State.PLAY:
			if back and not player.busy:
				set_paused(not paused)
			elif paused and e.keycode == KEY_X:
				to_menu()
		State.DEAD, State.WON:
			if enter and multiplayer.is_server():
				start()
			elif back:
				to_menu()

## Solo pauses the world. In co-op the entity does not wait for you.
func set_paused(on: bool) -> void:
	paused = on
	get_tree().paused = on and not co_op()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if on else Input.MOUSE_MODE_CAPTURED

# --- Every frame ---

func _process(dt: float) -> void:
	if state != State.PLAY or (paused and not co_op()):
		return
	run_time += dt
	message_left = maxf(0.0, message_left - dt)
	if not player.alive or player.escaped:
		_spectate(dt)
		return
	# Your own heartbeat quickens as the entity closes in.
	var d := player.global_position.distance_to(monster.global_position)
	heartbeat -= dt
	if d < 16.0 and heartbeat <= 0.0:
		heartbeat = lerpf(0.45, 1.2, d / 16.0)
		Sfx.play("heart", lerpf(-4.0, -22.0, d / 16.0))
	if escaping and player.global_position.z > Facility.GH * Facility.CELL + 1.5:
		_player_out.rpc()

func watching() -> Player:
	var left := living()
	return left[0] if not left.is_empty() else null

func _spectate(dt: float) -> void:
	dead_for += dt
	var who := watching()
	if who and (dead_for > 2.0 or player.escaped):
		player.cam.global_transform = who.cam.global_transform

func _physics_process(_dt: float) -> void:
	if state != State.PLAY or not co_op():
		return
	net_tick += 1
	if net_tick % 3 != 0: # 20 updates a second
		return
	if player.alive and not player.escaped:
		_player_moved.rpc(player.global_position, player.rotation.y, player.cam.rotation.x, player.crouching)
	if multiplayer.is_server():
		_monster_moved.rpc(monster.global_position, monster.rotation.y, monster.state)

@rpc("any_peer", "call_remote", "unreliable_ordered")
func _player_moved(pos: Vector3, yaw: float, pitch: float, crouch: bool) -> void:
	var p: Player = players.get(multiplayer.get_remote_sender_id())
	if p:
		p.net_pos = pos
		p.net_yaw = yaw
		p.net_pitch = pitch
		p.crouching = crouch

@rpc("authority", "call_remote", "unreliable_ordered")
func _monster_moved(pos: Vector3, yaw: float, s: int) -> void:
	if world:
		monster.net_pos = pos
		monster.net_yaw = yaw
		monster.state = s as Monster.S

# --- Sound and noise ---

## Tell the host's entity that this player made a noise.
func report_noise(pos: Vector3, radius: float) -> void:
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
	if state == State.PLAY and not escaping:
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

# --- Pinger ---

func ping_team() -> void:
	_ping.rpc()
	make_ping_noise()
	for p in living():
		if p != player:
			player.radar.mark(p.global_position + Vector3.UP * 1.2, Tuning.PINGER_DOT_LIFE, Color(0.45, 0.7, 1.0), "Player %d" % p.number)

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
	player.busy = true
	hack.open(p)

func open_board(b: SecurityBoard) -> void:
	player.busy = true
	board.open(b)

func report_hack(index: int, success: bool) -> void:
	_hacked.rpc_id(1, index, success)

@rpc("any_peer", "call_local", "reliable")
func _hacked(index: int, success: bool) -> void:
	if state != State.PLAY or facility.panels[index].dead:
		return
	if success:
		_panel_down.rpc(index)
		return
	_panel_failed.rpc(index)
	NoiseBus.emit_noise(facility.panels[index].global_position, Tuning.NOISE_HACK_FAIL, true)
	_maybe_break(Tuning.BREAK_CHANCE_HACK_FAIL)

func entity_broke_panel(index: int) -> void:
	_panel_down.rpc(index)
	_maybe_break(Tuning.BREAK_CHANCE_ENTITY)

@rpc("authority", "call_local", "reliable")
func _panel_failed(index: int) -> void:
	facility.panels[index].fail()

@rpc("authority", "call_local", "reliable")
func _panel_down(index: int) -> void:
	if facility.panels[index].dead:
		return
	facility.panels[index].destroy()
	panels_left -= 1
	if panels_left > 0:
		say("Panel down. %d to go." % panels_left)
		return
	escaping = true
	say("LOCKDOWN LIFTED. GET TO THE EXIT BEFORE IT DOES.", 8.0)
	facility.open_exit()
	player.lidar.forget(AABB(facility.door.global_position - Vector3(2, 1.5, 0.5), Vector3(4, 3, 1)))
	Sfx.play("power_down", 0.0, 0.6)
	for s in facility.speakers:
		s.set_on(true)
	if multiplayer.is_server():
		monster.start_escape()

func request_speaker(index: int, on: bool) -> void:
	_speaker_wanted.rpc_id(1, index, on)

@rpc("any_peer", "call_local", "reliable")
func _speaker_wanted(index: int, on: bool) -> void:
	if state == State.PLAY and not escaping:
		_speaker_set.rpc(index, on)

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
	if state == State.PLAY and not move_door(index, closed):
		_door_refused.rpc_id(multiplayer.get_remote_sender_id())

@rpc("authority", "call_local", "reliable")
func _door_refused() -> void:
	board.note = "That door is blocked, moving or wrecked."

## Host only. Returns false if the door cannot move right now.
func move_door(index: int, closed: bool) -> bool:
	var d := facility.blast_doors[index]
	if d.broken or d.closed == closed or d.settle > 0.0:
		return false
	if closed: # never come down on anybody
		var near: Array[Node3D] = [monster]
		near.append_array(living())
		for n in near:
			if Vector2(n.global_position.x - d.global_position.x, n.global_position.z - d.global_position.z).length() < 1.3:
				return false
	_door_moved.rpc(index, closed)
	NoiseBus.emit_noise(d.global_position, Tuning.NOISE_DOOR)
	return true

@rpc("authority", "call_local", "reliable")
func _door_moved(index: int, closed: bool) -> void:
	var d := facility.blast_doors[index]
	facility.set_blast_door(index, closed)
	player.lidar.forget(d.opening())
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

@rpc("authority", "call_local", "reliable")
func _battery_taken(index: int, by: int) -> void:
	facility.batteries[index].queue_free()
	facility.batteries[index] = null
	if by == player.peer_id:
		player.radar.battery = minf(1.0, player.radar.battery + Tuning.BATTERY_PICKUP)
		Sfx.play("pickup", -8.0)

# --- Secondary systems and faults ---

func _maybe_break(chance: float) -> void:
	if randf() >= chance:
		return
	var options := ["sprinklers", "ventilation", "doors"]
	if not events.lights_broken and not escaping:
		options.append("lights")
	break_system(options.pick_random())

func break_system(kind: String) -> void:
	_system_broke.rpc(kind, randi())

@rpc("authority", "call_local", "reliable")
func _system_broke(kind: String, layout_seed: int) -> void:
	var text := ""
	seed(layout_seed)
	match kind:
		"sprinklers":
			facility.burst_sprinklers()
			player.lidar.wash_away()
			text = "SPRINKLER FAILURE: some sections are flooding."
		"ventilation":
			facility.vent_smoke()
			text = "VENTILATION FAILURE: smoke in some sections."
		"lights":
			events.break_lights()
			text = "EMERGENCY LIGHTING FAULT."
		"doors":
			events.break_doors()
			text = "BLAST DOOR CONTROL FAULT." if events.door_faults == 1 else "BLAST DOORS GETTING WORSE. Fault level %d." % events.door_faults
	randomize()
	if not escaping:
		say(text, 5.0)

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

# --- Dying, escaping, leaving ---

func catch_player(p: Player) -> void:
	_player_caught.rpc(p.peer_id)
	_check_over()

@rpc("authority", "call_local", "reliable")
func _player_caught(id: int) -> void:
	var p: Player = players.get(id)
	if p == null or not p.alive:
		return
	p.alive = false
	p.remove_from_play()
	if p != player:
		say("Player %d is dead." % p.number)
		return
	hack.close()
	board.close()
	dead_for = 0.0
	# It turns to you, and you to it.
	var to := player.global_position - monster.global_position
	monster.rotation.y = atan2(-to.x, -to.z)
	monster.net_yaw = monster.rotation.y
	monster.body.fury = 1.0
	player.cam.look_at(monster.global_position + Vector3.UP * 2.2)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1, 0.2, 0.15)
	lamp.light_energy = 2.0
	lamp.omni_range = 5.0
	world.add_child(lamp)
	lamp.global_position = player.cam.global_position
	get_tree().create_timer(2.0).timeout.connect(lamp.queue_free)
	Sfx.play("caught", -10.0)

@rpc("any_peer", "call_local", "reliable")
func _player_out() -> void:
	var p: Player = players.get(multiplayer.get_remote_sender_id())
	if p == null or p.escaped or not p.alive:
		return
	p.escaped = true
	p.remove_from_play()
	if co_op():
		say("You made it out." if p == player else "Player %d made it out." % p.number)
	if multiplayer.is_server():
		_check_over()

func _on_peer_left(id: int) -> void:
	var p: Player = players.get(id)
	if p == null or not multiplayer.is_server():
		return
	_player_gone.rpc(id)
	_check_over()

@rpc("authority", "call_local", "reliable")
func _player_gone(id: int) -> void:
	var p: Player = players.get(id)
	if p:
		say("Player %d disconnected." % p.number)
		p.remove_from_play()
		players.erase(id)
		p.queue_free()

## The run ends once nobody is left inside. One survivor is enough to win.
func _check_over() -> void:
	if state != State.PLAY or not living().is_empty():
		return
	_finish.rpc(players.values().any(func(p: Player) -> bool: return p.escaped))

@rpc("authority", "call_local", "reliable")
func _finish(won: bool) -> void:
	state = State.WON if won else State.DEAD
	paused = false
	hack.close()
	board.close()
	hud.end_time = 0.0
	for s in facility.speakers:
		s.set_on(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
