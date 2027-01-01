class_name Player
extends CharacterBody3D
## A survivor. The local one reads input; teammates are moved by network updates.

enum Tool { LIDAR, RADAR, FLASH, TRACKER, PINGER } ## in the order [Q] goes through them

var game: Game
var peer_id := 1
var number := 1
var local := true
var alive := true
var escaped := false
var safe := 0.0 ## seconds fresh from the tank, in which the entity does not notice them
var cam := Camera3D.new()
var shape := CollisionShape3D.new()
var lidar: Lidar
var radar: Radar
var tool := Tool.LIDAR
var swap_left := 0.0
var ping_cool := 0.0
var flash_charge := 1.0 ## the emergency bypass board fires once, only when full
var stamina := 1.0
var winded := false
var crouching := false
var holding := false ## their breath, and standing quite still. The echo hardly finds them then
var held := 0.0 ## seconds of it so far
var _let_out := true ## the key has been up since the last time
var busy := false ## true while a panel or board is open
var cranking := false
var step_dist := 0.0
var bump_cool := 0.0
var crank_noise := 0.0
var wet := false
var smacking := 0.0 ## how nearly the tool in your hands has been beaten free, 0 to 1
var _ice := {} ## tool -> how much the gas has got to it; at 1 it is stuck like that
var _smacked := {} ## tool -> how much of that has been beaten off, 0 to 1
var _smack_wait := 0.0
var _warm := 0.0 ## seconds since you were last in the cold
var _pushing := 0.0 ## seconds the tracker's frozen button has been held
static var told_smack := false ## the key is only ever explained once
var loudness := 0.0 ## last noise made, fades out; shown on the HUD
var body_mesh := Node3D.new() ## what the others see: see Thief
var thief: Thief
var firing := false ## the tool in their hands is on
# Latest network state, for teammates
var net_pos := Vector3.ZERO
var net_yaw := 0.0
var net_pitch := 0.0

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	shape.shape = cap
	shape.position.y = 0.85
	add_child(shape)
	cam.position.y = 1.6
	cam.fov = 75
	cam.near = 0.05
	add_child(cam)
	Thief.prepare()
	if local:
		lidar = Lidar.new()
		radar = Radar.new()
		lidar.player = self
		radar.player = self
		add_child(lidar)
		add_child(radar)
	else:
		net_pos = global_position
		add_to_group("radar_contact") # teammates have heartbeats too
		shape.disabled = true # the lidar finds the shapes of their body instead
		_show_body()

func _show_body() -> void:
	if thief == null:
		add_child(body_mesh)
		thief = Thief.new()
		body_mesh.add_child(thief)
		thief.setup(self)

## How they stand and what is in their hands, in one number for the network.
func hands() -> int:
	return (Thief.CROUCHING if crouching else 0) | (Thief.CRANKING if cranking else 0) | (Thief.USING if firing else 0) | (Thief.BUSY if busy else 0) | Thief.TOOL * tool | (Thief.HOLDING if holding else 0)

func set_hands(how: int) -> void:
	crouching = how & Thief.CROUCHING != 0
	cranking = how & Thief.CRANKING != 0
	firing = how & Thief.USING != 0
	busy = how & Thief.BUSY != 0
	holding = how & Thief.HOLDING != 0
	tool = clampi(how % Thief.HOLDING / Thief.TOOL, 0, Tool.size() - 1) as Tool

## Out of the run: dead, escaped or disconnected.
func remove_from_play() -> void:
	busy = false
	holding = false
	collision_layer = 0
	if not local or game.co_op():
		_show_body()
		body_mesh.visible = true
		if escaped:
			thief.out()
		else:
			thief.caught()
	remove_from_group("radar_contact")

## Out of the tank, on every computer: alive, whole, and with next to nothing in the lidar.
func grow_back(at: Vector3, yaw: float) -> void:
	alive = true
	safe = Tuning.CLONE_SAFE
	busy = false
	crouching = false
	holding = false
	held = 0.0
	cranking = false
	firing = false
	stamina = 1.0
	winded = false
	loudness = 0.0
	wet = false
	step_dist = 0.0
	velocity = Vector3.ZERO
	global_position = at
	rotation = Vector3(0, yaw, 0)
	cam.transform = Transform3D(Basis(), Vector3(0, 1.6, 0))
	net_pos = at
	net_yaw = yaw
	net_pitch = 0.0
	tool = Tool.LIDAR
	swap_left = 0.0
	if thief: # that one is dead, and its shapes with it
		thief.strip()
		thief.queue_free()
		body_mesh.remove_child(thief)
		thief = null
		remove_child(body_mesh)
	body_mesh.visible = true
	collision_layer = 2
	if not local:
		add_to_group("radar_contact")
		_show_body()
		return
	_ice.clear()
	_smacked.clear()
	smacking = 0.0
	_pushing = 0.0
	ping_cool = 0.0
	lidar.charge = Tuning.CLONE_CHARGE
	lidar.heat = 0.0
	lidar.glitching = false
	radar.contacts.clear()

func _unhandled_input(e: InputEvent) -> void:
	if not local or not alive or escaped or busy or game.state != Game.State.PLAY or game.paused:
		return
	if e is InputEventMouseMotion:
		rotate_y(-e.relative.x * Tuning.MOUSE_SENS * Settings.mouse)
		cam.rotation.x = clampf(cam.rotation.x - e.relative.y * Tuning.MOUSE_SENS * Settings.mouse, -1.5, 1.5)
	elif e.is_action_pressed("tool_lidar") and has_lidar():
		select(Tool.LIDAR)
	elif e.is_action_pressed("tool_radar") and has_radar():
		select(Tool.RADAR)
	elif e.is_action_pressed("tool_pinger") and game.co_op():
		select(Tool.PINGER)
	elif e.is_action_pressed("tool_swap"):
		next_tool()
	elif e.is_action_pressed("tool_flash"):
		select(Tool.FLASH)
	elif e.is_action_pressed("tool_tracker") and has_tracker():
		select(Tool.TRACKER)
	elif e.is_action_pressed("spread_up"):
		lidar.spread = minf(0.75, lidar.spread + 0.08)
	elif e.is_action_pressed("spread_down"):
		lidar.spread = maxf(0.05, lidar.spread - 0.08)
	elif e.is_action_pressed("interact"):
		var target := find_interactable()
		if target:
			# Swallow the key press, or the screen it opens would see it too
			# and close again at once.
			get_viewport().set_input_as_handled()
			target.call("interact", game)

func has_tracker() -> bool:
	return game.tracker_holder == peer_id

## Not while it lies in the cradle of its test room.
func has_lidar() -> bool:
	return game.dock_holder != peer_id

func has_radar() -> bool:
	return game.radar_holder != peer_id

func next_tool() -> void:
	var next := (tool + 1) % Tool.size()
	while not _in_reach(next):
		next = (next + 1) % Tool.size()
	select(next as Tool)

## Whether swapping tools stops at this one.
func _in_reach(t: int) -> bool:
	match t:
		Tool.LIDAR:
			return has_lidar()
		Tool.RADAR:
			return has_radar()
		Tool.PINGER:
			return game.co_op()
		Tool.TRACKER: # once its signal is gone it is dead weight
			return has_tracker() and game.tracker_uses > 0
	return true

func select(t: Tool) -> void:
	if t == tool:
		return
	tool = t
	swap_left = Tuning.TOOL_SWAP_TIME
	Sfx.play("swap", -14.0)

# --- Frozen tools ---

## How frozen a tool is, 0 to 1.
func frost(t: int) -> float:
	return _ice.get(t, 0.0)

## How fast a tool cranks, turns or recharges for being frozen.
func slowed(t: int) -> float:
	return lerpf(1.0, Tuning.FROZEN_SPEED, frost(t))

## Gas gets at the tool in your hands. You can beat the ice off it, which is loud, or
## stay out of the cold. Returns true while you are hitting it.
func _tend_ice(dt: float, can_use: bool) -> bool:
	if game.god:
		_ice.clear()
	var cold := game.is_cold(global_position)
	_warm = 0.0 if cold else _warm + dt
	if cold and swap_left <= 0.0:
		var before := frost(tool)
		_ice[tool] = minf(1.0, before + dt / Tuning.FREEZE_TIME)
		if before < 1.0 and _ice[tool] >= 1.0:
			game.shared_sound("ice_crackle", global_position, -9.0)
			if not told_smack:
				told_smack = true
				game.say("[{smack}] BEAT THE ICE OFF".format(Settings.names()), 5.0)
	for t: int in _ice.keys():
		var held := t == tool and cold
		if (_ice[t] < 1.0 and not held) or _warm >= Tuning.THAW_TIME:
			if _ice[t] >= 1.0 and t == tool:
				Sfx.play("ice_crackle", -14.0, 0.8)
			_ice[t] = 0.0 if _warm >= Tuning.THAW_TIME else _ice[t] - dt / Tuning.FREEZE_TIME
		if _ice[t] <= 0.0:
			_ice.erase(t)
			_smacked.erase(t)
	var hitting := can_use and frost(tool) >= 1.0 and Input.is_action_pressed("smack")
	for t: int in _smacked.keys():
		if t != tool or not hitting:
			_smacked[t] = maxf(0.0, _smacked[t] - Tuning.SMACK_SLIP * dt)
	_smack_wait = maxf(0.0, _smack_wait - dt)
	if hitting:
		_smacked[tool] = _smacked.get(tool, 0.0) + dt / Tuning.SMACK_TIME
		if _smack_wait <= 0.0:
			_smack_wait = Tuning.SMACK_EVERY * randf_range(0.85, 1.15)
			game.shared_sound("smack%d" % randi_range(1, 4), global_position, -3.0)
			game.jolt = maxf(game.jolt, 0.22)
			make_noise(Tuning.NOISE_SMACK)
		if _smacked[tool] >= 1.0:
			_smacked.erase(tool)
			_ice.erase(tool)
			game.shared_sound("ice_crackle", global_position, -5.0)
	smacking = _smacked.get(tool, 0.0)
	return hitting

func make_noise(radius: float) -> void:
	loudness = maxf(loudness, radius)
	game.report_noise(global_position, radius)

func _physics_process(dt: float) -> void:
	if not alive or escaped or game.state != Game.State.PLAY:
		return
	if not local:
		_follow_network(dt)
		return
	if game.kill_clock >= 0.0:
		holding = false
		return # in its hands
	if game.god:
		lidar.charge = 1.0
		lidar.heat = 0.0
		radar.battery = 1.0
		flash_charge = 1.0
		stamina = 1.0
		winded = false
	swap_left = maxf(0.0, swap_left - dt)
	bump_cool = maxf(0.0, bump_cool - dt)
	ping_cool = maxf(0.0, ping_cool - dt * slowed(Tool.PINGER))
	loudness = move_toward(loudness, 0.0, dt * 14.0)
	_breathe(dt)
	_move(dt)
	var can_use := not busy and not game.paused and swap_left <= 0.0
	if _tend_ice(dt, can_use):
		can_use = false # both hands are on it
	var using := can_use and Input.is_action_pressed("use_tool")
	firing = using
	cranking = can_use and not holding and tool == Tool.LIDAR and not using and Input.is_action_pressed("crank")
	lidar.tick(dt, using and tool == Tool.LIDAR, cranking)
	radar.tick(dt, using and tool == Tool.RADAR)
	if can_use and not holding and tool == Tool.FLASH:
		_flash_tool(dt, using)
	if not busy and not holding and not game.paused and Input.is_action_pressed("interact"):
		_crank_door(dt)
	if using and tool == Tool.PINGER and ping_cool <= 0.0:
		ping_cool = Tuning.PINGER_COOLDOWN
		game.ping_team()
	if tool == Tool.TRACKER and frost(tool) >= 1.0: # the button has to be leaned on
		var before := _pushing
		_pushing = _pushing + dt if using else 0.0
		if before < Tuning.FROZEN_BUTTON and _pushing >= Tuning.FROZEN_BUTTON:
			game.press_tracker()
	elif can_use and tool == Tool.TRACKER and Input.is_action_just_pressed("use_tool"):
		game.press_tracker()

## One overload of the emergency lighting, then a long and noisy crank.
func _flash_tool(dt: float, using: bool) -> void:
	if using:
		if flash_charge >= 1.0 and game.overload_left <= 0.0 and not game.lifted():
			flash_charge = 0.0
			game.use_flash()
	elif Input.is_action_pressed("crank") and flash_charge < 1.0:
		cranking = true
		flash_charge = minf(1.0, flash_charge + dt / Tuning.FLASH_CRANK_TIME * slowed(Tool.FLASH))
		crank_noise -= dt
		if crank_noise <= 0.0:
			crank_noise = 0.4
			game.shared_sound("crank", global_position, -8.0)
			make_noise(Tuning.NOISE_CRANK)

## Lift a closed blast door by hand: slow and noisy, but always possible.
func _crank_door(dt: float) -> void:
	var door := find_interactable() as BlastDoor
	if door == null or door.airlock >= 0:
		return
	door.lift += dt * (1.0 / Tuning.DOOR_LIFT_TIME + 0.1) # it slips back at 0.1
	crank_noise -= dt
	if crank_noise <= 0.0:
		crank_noise = 0.45
		game.shared_sound("crank", global_position, -8.0)
		make_noise(Tuning.NOISE_DOOR_CRANK)
	if door.lift >= 1.0:
		door.lift = 0.0
		game.request_door(door.index, false)

func _follow_network(dt: float) -> void:
	var from := global_position
	global_position = net_pos if from.distance_to(net_pos) > 4.0 else from.lerp(net_pos, minf(1.0, dt * 14.0))
	rotation.y = lerp_angle(rotation.y, net_yaw, minf(1.0, dt * 14.0))
	cam.rotation.x = lerpf(cam.rotation.x, net_pitch, minf(1.0, dt * 14.0))
	cam.position.y = 0.9 if crouching else 1.6
	step_dist += from.distance_to(global_position)
	if step_dist > 1.6:
		step_dist = 0.0
		var splash := game.facility.in_puddle(global_position)
		Sfx.play_at(_water_sound() if splash else ("grate" if game.facility.on_catwalk(global_position) else "step"), self, global_position, (-12.0 if crouching else -4.0) if splash else (-24.0 if crouching else -12.0), 18.0)

## Hold it and you stand stock still, and the entity has to all but walk into you to find
## you. It takes what sprinting takes. In the run for the exit your heart will not have it.
func _breathe(dt: float) -> void:
	var wants := Input.is_action_pressed("breath") and not busy and not game.paused and not game.escaping
	if not wants:
		if holding:
			holding = false
			if held > 1.0:
				game.shared_sound("breath_out", global_position, -20.0)
				make_noise(Tuning.NOISE_BREATH)
		if not Input.is_action_pressed("breath"):
			_let_out = true
		held = 0.0
		return
	if not holding:
		if not _let_out or winded or stamina < Tuning.BREATH_LEAST or Vector2(velocity.x, velocity.z).length() > 0.3:
			return
		holding = true
		_let_out = false
		held = 0.0
		Sfx.play("breath_in", -22.0)
	held += dt
	stamina = maxf(0.0, stamina - dt / Tuning.BREATH_TIME)
	if stamina <= 0.0:
		holding = false
		winded = true
		held = 0.0
		game.shared_sound("gasp", global_position, -4.0)
		make_noise(Tuning.NOISE_GASP)

## How badly you want to breathe, 0 to 1.
func strain() -> float:
	return smoothstep(0.55, 0.0, stamina) if holding else 0.0

func _move(dt: float) -> void:
	var input := Vector2.ZERO
	var still := Input.is_action_pressed("breath") and not game.escaping and (holding or _let_out and not winded and stamina >= Tuning.BREATH_LEAST)
	if not busy and not still and not game.paused:
		input = Input.get_vector("left", "right", "forward", "back")
	crouching = Input.is_action_pressed("crouch") and not busy
	if game.escaping: # adrenaline: nothing tires you now
		stamina = 1.0
		winded = false
	var sprinting := Input.is_action_pressed("sprint") and not crouching and not winded and input.length() > 0.1
	if sprinting:
		stamina -= dt / Tuning.STAMINA_TIME
		if stamina <= 0.0:
			winded = true
	elif not holding:
		stamina = minf(1.0, stamina + dt / Tuning.STAMINA_TIME * Tuning.STAMINA_REGEN)
		if stamina > 0.35:
			winded = false
	var speed := Tuning.CROUCH_SPEED if crouching else (Tuning.SPRINT_SPEED if sprinting else Tuning.WALK_SPEED)
	var wish := (global_basis * Vector3(input.x, 0, input.y)) * speed
	velocity = velocity.move_toward(wish, Tuning.ACCEL * dt)
	velocity.y = 0
	var before := velocity
	var from := global_position
	move_and_slide()
	global_position.y = 0.0
	cam.position.y = lerpf(cam.position.y, 0.9 if crouching else 1.6, 10.0 * dt)
	for i in get_slide_collision_count():
		var impact := -before.dot(get_slide_collision(i).get_normal())
		if impact > (Tuning.BUMP_SPEED_CROUCHED if crouching else Tuning.BUMP_SPEED) and bump_cool <= 0.0:
			bump_cool = 0.5
			var strength := impact / Tuning.WALK_SPEED
			game.shared_sound("thud" if crouching else "bump", global_position, lerpf(-16.0, -2.0, minf(1.0, strength)))
			make_noise(maxf(Tuning.NOISE_SCRAPE, Tuning.NOISE_BUMP * strength))
	_footsteps(from.distance_to(global_position), sprinting)

## A splash, or a slow slosh if you ease your feet in.
func _water_sound() -> String:
	return (["wade1", "wade2", "wade3", "wade4"] if crouching else ["splash", "splash2", "splash3", "splash4"]).pick_random()

func _footsteps(moved: float, sprinting: bool) -> void:
	step_dist += moved
	var was_wet := wet
	wet = game.facility.in_puddle(global_position)
	# Water gives you away however carefully you step.
	if wet and (step_dist > 0.9 or not was_wet):
		step_dist = 0.0
		Sfx.play(_water_sound(), -12.0 if crouching else (-3.0 if sprinting else -7.0), randf_range(0.88, 1.12))
		make_noise(Tuning.NOISE_SPRINT if sprinting else Tuning.NOISE_PUDDLE)
	elif step_dist > (2.0 if sprinting else 1.5):
		step_dist = 0.0
		Sfx.play("step", -32.0 if crouching else (-10.0 if sprinting else -24.0), randf_range(0.9, 1.1))
		if sprinting:
			make_noise(Tuning.NOISE_SPRINT)
		if game.facility.on_catwalk(global_position) and not crouching:
			Sfx.play("grate", -8.0 if sprinting else -16.0, randf_range(0.85, 1.15))
			if not sprinting:
				make_noise(Tuning.NOISE_GRATE)

## Nearest usable thing roughly in front of the player, not through a wall.
func find_interactable() -> Node3D:
	var best: Node3D = null
	var best_d := 2.4
	var fwd := -global_basis.z
	for n: Node3D in get_tree().get_nodes_in_group("interactable"):
		var to := n.global_position - global_position
		to.y = 0
		var d := to.length()
		if d >= best_d or (d > 0.6 and to.normalized().dot(fwd) < 0.5) or n.call("prompt") == "":
			continue
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, n.global_position, 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit.collider != n:
			continue
		best = n
		best_d = d
	return best
