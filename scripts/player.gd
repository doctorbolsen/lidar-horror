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
var climbing := 0.0 ## seconds left of getting through a hatch of the maintenance tunnels
var _hatch: CrawlHatch ## the one they are in
var _told_climb := false ## a teammate's computer says that they are climbing
var air := 1.0 ## what is left in their lungs once the tunnels are full of water
var lean := 0.0 ## how far their head hangs to one side as they crawl: see Game._feel_fear
var _pull := 0.0 ## hands put down so far, one for every whole number
var _effort := 0.0 ## 1 while they are crawling as fast as they can
var _was_under := false
var _begged := 0.0 ## seconds until the host is told again that they have drowned
static var told_tools := false ## that there is no room for tools in the tunnels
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
	return (Thief.CROUCHING if crouching else 0) | (Thief.CRANKING if cranking else 0) | (Thief.USING if firing else 0) | (Thief.BUSY if busy else 0) | Thief.TOOL * tool | (Thief.HOLDING if holding else 0) | (Thief.CLIMBING if climbing > 0.0 else 0)

func set_hands(how: int) -> void:
	crouching = how & Thief.CROUCHING != 0
	cranking = how & Thief.CRANKING != 0
	firing = how & Thief.USING != 0
	busy = how & Thief.BUSY != 0
	holding = how & Thief.HOLDING != 0
	_seen_climbing(how & Thief.CLIMBING != 0)
	tool = clampi(how % Thief.HOLDING / Thief.TOOL, 0, Tool.size() - 1) as Tool

## Out of the run: dead, escaped or disconnected.
func remove_from_play(drowned := false) -> void:
	busy = false
	holding = false
	stop_climbing()
	collision_layer = 0
	if not local or game.co_op():
		_show_body()
		body_mesh.visible = true
		if escaped:
			thief.out()
		elif drowned:
			thief.washed_up()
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
	stop_climbing()
	air = 1.0
	_was_under = false
	_begged = 0.0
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
	_fold(false)
	cam.transform = Transform3D(Basis(), Vector3(0, 1.6, 0))
	_effort = 0.0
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
	if climbing > 0.0:
		return
	if e is InputEventMouseMotion:
		_look(e.relative * Tuning.MOUSE_SENS * Settings.mouse)
	elif crawling() and not e.is_action_pressed("interact"):
		return # both hands are on the floor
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

## Looking about with the stick of a controller.
func _process(dt: float) -> void:
	if not local or not alive or escaped or busy or climbing > 0.0 or game.state != Game.State.PLAY or game.paused or game.tips.holding() or game.kill_clock >= 0.0:
		return
	var by := Pad.turn(dt)
	if by != Vector2.ZERO:
		_look(by)

func _look(by: Vector2) -> void:
	rotate_y(-by.x)
	var most := Tuning.CRAWL_LOOK if crawling() else Vector2(1.5, 1.5)
	cam.rotation.x = clampf(cam.rotation.x - by.y, -most.x, most.y)

func has_tracker() -> bool:
	return game.tracker_holder == peer_id

## Not while it lies in the cradle of a test room.
func has_lidar() -> bool:
	return game.dock_of(peer_id) == null

func has_radar() -> bool:
	return game.dock_of(peer_id, true) == null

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
	var cold := game.is_cold(global_position)
	_warm = 0.0 if cold else _warm + dt
	if cold and swap_left <= 0.0:
		var before := frost(tool)
		_ice[tool] = minf(1.0, before + dt / Tuning.FREEZE_TIME)
		if before < 1.0 and _ice[tool] >= 1.0:
			game.job.tell("ice")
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
	if game.practice.charge:
		lidar.charge = 1.0
		lidar.heat = 0.0
		radar.battery = 1.0
		flash_charge = 1.0
		if not Input.is_action_pressed("use_tool"): # or holding it down would ping without end
			ping_cool = 0.0
	swap_left = maxf(0.0, swap_left - dt)
	bump_cool = maxf(0.0, bump_cool - dt)
	ping_cool = maxf(0.0, ping_cool - dt * slowed(Tool.PINGER))
	loudness = move_toward(loudness, 0.0, dt * 14.0)
	if climbing > 0.0:
		_climb(dt)
		_stow(dt)
		return
	_drown(dt)
	_breathe(dt)
	_move(dt)
	_mention_tools()
	if crawling(): # no room to swing anything in here
		_stow(dt)
		return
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
	var jumped := from.distance_to(net_pos) > 4.0 or Crawlways.inside(from) != Crawlways.inside(net_pos) # through the floor in one go
	global_position = net_pos if jumped else from.lerp(net_pos, minf(1.0, dt * 14.0))
	rotation.y = lerp_angle(rotation.y, net_yaw, minf(1.0, dt * 14.0))
	cam.rotation.x = lerpf(cam.rotation.x, net_pitch, minf(1.0, dt * 14.0))
	climbing = maxf(0.0, climbing - dt)
	cam.position.y = _eyes_now()
	if jumped:
		return
	step_dist += from.distance_to(global_position)
	if crawling():
		if step_dist > stride():
			step_dist = 0.0
			Sfx.play_at(_crawl_sound(), self, global_position, -15.0 if crouching else -2.0, 12.0 if crouching else 30.0, randf_range(0.9, 1.1))
	elif step_dist > 1.6:
		step_dist = 0.0
		var splash := game.facility.in_puddle(global_position)
		Sfx.play_at(_water_sound() if splash else ("grate" if game.facility.on_catwalk(global_position) else "step"), self, global_position, (-12.0 if crouching else -4.0) if splash else (-24.0 if crouching else -12.0), 18.0)

# --- The maintenance tunnels ---

## On hands and knees, down there. Everybody can tell from where you are.
func crawling() -> bool:
	return Crawlways.inside(global_position)

## How high their eyes are off the floor. In the water they press their face to the roof.
func eyes() -> float:
	if crawling():
		return clampf(game.facility.crawl.surface() - Crawlways.FLOOR + 0.14, 0.55, Tuning.CRAWL_EYES)
	return 0.9 if crouching else 1.6

## Under water, with nothing to breathe.
func under() -> bool:
	return alive and crawling() and game.facility.crawl.flooded()

## How little room there is left between the water and the roof, 0 to 1.
func tight() -> float:
	return smoothstep(Tuning.CRAWL_DEEP, 1.0, game.facility.crawl.level) if alive and crawling() else 0.0

## Metres from one hand to the next.
func stride() -> float:
	return Tuning.CRAWL_STRIDE_QUIET if crouching else Tuning.CRAWL_STRIDE

## How hard they are working to get along in there, 0 to 1.
func effort() -> float:
	return _effort if crawling() else 0.0

func _crawl_sound() -> String:
	return ("crawl_wet%d" if game.facility.crawl.level > 0.04 else "crawl%d") % randi_range(1, 4)

## Through a hatch, down or up. Half-way through, in the dark, you are on the other side.
func climb(h: CrawlHatch) -> void:
	if climbing > 0.0 or busy or not alive or escaped or air <= 0.0 or h.below != crawling():
		return
	_hatch = h
	climbing = Tuning.CRAWL_TIME
	velocity = Vector3.ZERO
	holding = false
	held = 0.0
	game.swing_hatch(h.index, false)
	game.shared_sound("hatch_lift", h.global_position, -4.0)
	make_noise(Tuning.NOISE_HATCH)

## Whatever happens to them in there, it ends where they are: above it or below.
func stop_climbing() -> void:
	climbing = 0.0
	_hatch = null
	lean = 0.0
	body_mesh.position = Vector3.ZERO
	_fold(crawling())

## How much of the way is behind them, 0 to 1.
func through() -> float:
	return 1.0 - climbing / Tuning.CRAWL_TIME if climbing > 0.0 else 0.0

## Nothing to see for a moment, between one side and the other. 1 is black.
func blind() -> float:
	if climbing <= 0.0:
		return 0.0
	var t := through()
	return smoothstep(0.40, 0.49, t) * (1.0 - smoothstep(0.52, 0.74, t))

## Metres their eyes, and for the others all of them, are below where they belong.
func sunk() -> float:
	if climbing <= 0.0:
		return 0.0
	var t := through()
	# Up in the building the lid has to swing open first, and it is as far up the shaft from below
	if crawling():
		return -1.7 * (smoothstep(0.1, 0.55, t) if _rising() else 1.0 - smoothstep(0.45, 0.92, t))
	return 0.35 * smoothstep(0.0, 0.3, t) + 2.2 * smoothstep(0.26, 0.54, t) if not _rising() else 2.55 * (1.0 - smoothstep(0.46, 0.92, t))

func _eyes_now() -> float:
	return eyes() - sunk()

## On the way up, or on the way down?
func _rising() -> bool:
	return crawling() == (through() < 0.5)

func _climb(dt: float) -> void:
	var before := through()
	climbing = maxf(0.0, climbing - dt)
	var now := through() if climbing > 0.0 else 1.0
	crouching = false
	_was_under = false
	if before < 0.5 and now >= 0.5:
		global_position = _hatch.other().global_position
		_fold(crawling())
		if crawling():
			rotation.y = _way_on()
		cam.rotation.x = 0.0
		game.shared_sound("hatch_drop", global_position, -5.0)
		make_noise(Tuning.NOISE_HATCH) # it is heard at both ends
		_surface()
	elif now < 0.5: # over the middle of it, looking where you are going
		var middle := _hatch.global_position
		global_position = global_position.move_toward(Vector3(middle.x, global_position.y, middle.z), dt * 4.5)
		cam.rotation.x = lerpf(cam.rotation.x, 0.9 if crawling() else -1.1, 1.0 - exp(-6.0 * dt))
	var to := Vector3(0, _eyes_now(), 0)
	cam.position = to if before < 0.5 and now >= 0.5 else cam.position.lerp(to, 1.0 - exp(-24.0 * dt))
	lean = 0.05 * sin(now * TAU)
	if climbing <= 0.0:
		stop_climbing()

## Along the bore, whichever way is nearest to where they were looking.
func _way_on() -> float:
	var at := Vector2i(floori(global_position.x / Facility.CELL), floori(global_position.z / Facility.CELL))
	var best := rotation.y
	var off := INF
	for d: Vector2i in game.facility.crawl.bore.get(at, []):
		var yaw := atan2(-d.x, -d.y)
		if absf(angle_difference(rotation.y, yaw)) < off:
			off = absf(angle_difference(rotation.y, yaw))
			best = yaw
	return best

## A teammate has begun to climb, or says they no longer do.
func _seen_climbing(on: bool) -> void:
	if not on:
		_told_climb = false
	elif not _told_climb and game.facility.crawl:
		_told_climb = true
		climbing = Tuning.CRAWL_TIME

## Small enough for the tunnels, or standing up again.
func _fold(small: bool) -> void:
	var cap := shape.shape as CapsuleShape3D
	cap.radius = 0.30 if small else 0.35
	cap.height = 0.75 if small else 1.7
	shape.position.y = 0.45 if small else 0.85

## Nothing is used in there. What is docked or frozen goes on without your hands.
func _stow(dt: float) -> void:
	firing = false
	cranking = false
	_tend_ice(dt, false)
	lidar.tick(dt, false, false)
	radar.tick(dt, false)

## Said once, and only the first time you stand at one of the lids.
func _mention_tools() -> void:
	if told_tools or not Settings.tips or game.facility.crawl == null or crawling() or game.message_left > 0.0 or game.tips.at >= 0:
		return
	if game.facility.crawl.hatches.any(func(h: CrawlHatch) -> bool: return h.global_position.distance_to(global_position) < 1.8):
		told_tools = true
		game.say("NO ROOM FOR TOOLS DOWN THERE", 4.0)

## The tunnels are full, and there is only what they have in them. The host decides in
## the end: see Game.drown_player.
func _drown(dt: float) -> void:
	_begged = maxf(0.0, _begged - dt)
	if not under() or game.god:
		_surface()
		air = 1.0 if under() else minf(1.0, air + dt / Tuning.CRAWL_AIR_BACK)
		return
	if not _was_under:
		_was_under = true
		game.shared_sound("submerge", global_position, -6.0)
	air = maxf(0.0, air - dt / Tuning.CRAWL_AIR)
	if air <= 0.0 and _begged <= 0.0:
		_begged = 0.5
		game.report_drowned()

## Out of the water, and everybody hears how badly it was needed.
func _surface() -> void:
	var was := _was_under or climbing > 0.0 and air < 1.0
	_was_under = false
	if not was or crawling() or air > 0.97:
		return
	game.shared_sound("gasp", global_position, -2.0)
	if air < 0.75:
		game.shared_sound("cough", global_position, -5.0)
	make_noise(Tuning.NOISE_GASP)

## Hold it and you stand stock still, and the entity has to all but walk into you to find
## you. It takes what sprinting takes. In the run for the exit your heart will not have it.
func _breathe(dt: float) -> void:
	var wants := Input.is_action_pressed("breath") and not busy and not game.paused and not game.escaping and not under()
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
	if crawling() != (shape.position.y < 0.5): # put there by something other than a hatch
		_fold(crawling())
	var input := Vector2.ZERO
	var still := Input.is_action_pressed("breath") and not game.escaping and (holding or _let_out and not winded and stamina >= Tuning.BREATH_LEAST)
	if not busy and not still and not game.paused:
		input = Input.get_vector("left", "right", "forward", "back")
	crouching = (Input.is_action_pressed("crouch") or Pad.crouched) and not busy
	if game.escaping or game.practice.sprint: # adrenaline: nothing tires you now
		stamina = 1.0
		winded = false
	var sprinting := (Input.is_action_pressed("sprint") or Pad.sprinting) and not crouching and not crawling() and not winded and input.length() > 0.1
	if sprinting:
		stamina -= dt / Tuning.STAMINA_TIME
		if stamina <= 0.0:
			winded = true
	elif not holding:
		stamina = minf(1.0, stamina + dt / Tuning.STAMINA_TIME * Tuning.STAMINA_REGEN * lerpf(1.0, 0.2, tight()))
		if stamina > 0.35:
			winded = false
	var speed := _crawl_speed() if crawling() else Tuning.CROUCH_SPEED if crouching else (Tuning.SPRINT_SPEED * (2.0 if game.practice.sprint else 1.0) if sprinting else Tuning.WALK_SPEED)
	var wish := (global_basis * Vector3(input.x, 0, input.y)) * speed
	velocity = velocity.move_toward(wish, Tuning.ACCEL * (0.6 if crawling() else 1.0) * dt)
	velocity.y = 0
	var before := velocity
	var from := global_position
	move_and_slide()
	global_position.y = Crawlways.FLOOR if crawling() else 0.0
	var moved := from.distance_to(global_position)
	_sway(moved, dt)
	for i in get_slide_collision_count():
		var impact := -before.dot(get_slide_collision(i).get_normal())
		if impact > (Tuning.BUMP_SPEED_CROUCHED if crouching else Tuning.BUMP_SPEED) and bump_cool <= 0.0:
			bump_cool = 0.5
			if crawling(): # a shoulder against the lining
				game.shared_sound("thud", global_position, lerpf(-16.0, -5.0, minf(1.0, impact / Tuning.CRAWL_SPEED)))
				make_noise(Tuning.NOISE_CRAWL_BUMP * minf(1.0, impact / Tuning.CRAWL_SPEED) * game.facility.crawl.splash())
				continue
			var strength := impact / Tuning.WALK_SPEED
			game.shared_sound("thud" if crouching else "bump", global_position, lerpf(-16.0, -2.0, minf(1.0, strength)))
			make_noise(maxf(Tuning.NOISE_SCRAPE, Tuning.NOISE_BUMP * strength))
	if crawling():
		_crawl_along(moved)
	else:
		_footsteps(moved, sprinting)

## They haul themselves along: every hand is a pull, and then a little less.
func _crawl_speed() -> float:
	return (Tuning.CRAWL_QUIET if crouching else Tuning.CRAWL_SPEED) * game.facility.crawl.drag() * (0.78 + 0.35 * absf(sin(_pull * PI)))

## The head goes down and to the side with every hand.
func _sway(moved: float, dt: float) -> void:
	var to := Vector3(0, eyes(), 0)
	var tilt := 0.0
	_effort = lerpf(_effort, clampf(moved / maxf(dt, 0.001) / Tuning.CRAWL_SPEED, 0.0, 1.0) if crawling() else 0.0, 1.0 - exp(-6.0 * dt))
	if crawling():
		_pull = fposmod(_pull + moved / stride(), 1000.0)
		var much := maxf(_effort, 0.5 * smoothstep(0.0, 0.25, _effort))
		to += Vector3(0.045 * sin(_pull * PI), -0.055 * absf(sin(_pull * PI)), 0) * much
		to.y += 0.006 * sin(game.run_time * 2.2) * (1.0 - much) # breathing
		tilt = -0.030 * sin(_pull * PI) * much
		cam.rotation.x = clampf(cam.rotation.x, -Tuning.CRAWL_LOOK.x, Tuning.CRAWL_LOOK.y)
	cam.position = cam.position.lerp(to, minf(1.0, (18.0 if crawling() else 10.0) * dt))
	lean = lerpf(lean, tilt, minf(1.0, 12.0 * dt))

func _crawl_along(moved: float) -> void:
	wet = false
	step_dist += moved
	if step_dist < stride():
		return
	step_dist = 0.0
	Sfx.play(_crawl_sound(), -22.0 if crouching else -9.0 if game.facility.crawl.level > 0.04 else -12.0, randf_range(0.9, 1.1))
	make_noise((Tuning.NOISE_CRAWL_QUIET if crouching else Tuning.NOISE_CRAWL) * game.facility.crawl.splash())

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
	if climbing > 0.0:
		return null
	var best: Node3D = null
	var best_d := INF
	var fwd := -global_basis.z
	for n: Node3D in get_tree().get_nodes_in_group("interactable"):
		var to := n.global_position - global_position
		to.y = 0
		var d := to.length()
		if Crawlways.inside(n.global_position) != crawling():
			continue # a whole floor in between
		var rank := d + (3.0 if n is CrawlHatch else 0.0) # anything else there comes first: you can turn away from it
		if d >= 2.4 or rank >= best_d or (d > 0.6 and to.normalized().dot(fwd) < 0.5) or n.call("prompt") == "":
			continue
		var q := PhysicsRayQueryParameters3D.create(cam.global_position, n.global_position + (Vector3.UP * 0.3 if n is CrawlHatch else Vector3.ZERO), 1)
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit and hit.collider != n:
			continue
		best = n
		best_d = rank
	return best
