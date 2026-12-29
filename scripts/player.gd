class_name Player
extends CharacterBody3D

enum Tool { LIDAR, RADAR }

var game: Game
var cam := Camera3D.new()
var shape := CollisionShape3D.new()
var lidar := Lidar.new()
var radar := Radar.new()
var tool := Tool.LIDAR
var swap_left := 0.0
var stamina := 1.0
var winded := false
var crouching := false
var busy := false ## true while a panel or board is open
var cranking := false
var step_dist := 0.0
var bump_cool := 0.0
var loudness := 0.0 ## last noise made, fades out; shown on the HUD

func _ready() -> void:
	add_to_group("player")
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
	lidar.player = self
	radar.player = self
	add_child(lidar)
	add_child(radar)

func _unhandled_input(e: InputEvent) -> void:
	if game.state != Game.State.PLAY or busy:
		return
	if e is InputEventMouseMotion:
		rotate_y(-e.relative.x * Tuning.MOUSE_SENS)
		cam.rotation.x = clampf(cam.rotation.x - e.relative.y * Tuning.MOUSE_SENS, -1.5, 1.5)
	elif e.is_action_pressed("tool_lidar"):
		select(Tool.LIDAR)
	elif e.is_action_pressed("tool_radar"):
		select(Tool.RADAR)
	elif e.is_action_pressed("tool_swap"):
		select(Tool.RADAR if tool == Tool.LIDAR else Tool.LIDAR)
	elif e.is_action_pressed("spread_up"):
		lidar.spread = minf(0.75, lidar.spread + 0.08)
	elif e.is_action_pressed("spread_down"):
		lidar.spread = maxf(0.05, lidar.spread - 0.08)
	elif e.is_action_pressed("interact"):
		var target := find_interactable()
		if target:
			target.call("interact", game)

func select(t: Tool) -> void:
	if t == tool:
		return
	tool = t
	swap_left = Tuning.TOOL_SWAP_TIME
	Sfx.play("swap", -14.0)

func make_noise(radius: float) -> void:
	loudness = maxf(loudness, radius)
	NoiseBus.emit_noise(global_position, radius, true)

func _physics_process(dt: float) -> void:
	if game.state != Game.State.PLAY:
		return
	swap_left = maxf(0.0, swap_left - dt)
	bump_cool = maxf(0.0, bump_cool - dt)
	loudness = move_toward(loudness, 0.0, dt * 14.0)
	_move(dt)
	var can_use := not busy and swap_left <= 0.0
	var using := can_use and Input.is_action_pressed("use_tool")
	cranking = can_use and tool == Tool.LIDAR and not using and Input.is_action_pressed("crank")
	lidar.tick(dt, using and tool == Tool.LIDAR, cranking)
	radar.tick(dt, using and tool == Tool.RADAR)

func _move(dt: float) -> void:
	var input := Vector2.ZERO
	if not busy:
		input = Input.get_vector("left", "right", "forward", "back")
	crouching = Input.is_action_pressed("crouch") and not busy
	var sprinting := Input.is_action_pressed("sprint") and not crouching and not winded and input.length() > 0.1
	if sprinting:
		# Adrenaline: sprinting costs half as much once the alarm is going.
		stamina -= dt / Tuning.STAMINA_TIME * (0.5 if game.escaping else 1.0)
		if stamina <= 0.0:
			winded = true
	else:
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
		if impact > Tuning.BUMP_SPEED and bump_cool <= 0.0:
			bump_cool = 0.5
			Sfx.play("bump", -2.0, randf_range(0.9, 1.1))
			make_noise(Tuning.NOISE_BUMP * impact / Tuning.WALK_SPEED)
	step_dist += from.distance_to(global_position)
	if step_dist > (2.0 if sprinting else 1.5):
		step_dist = 0.0
		if crouching:
			Sfx.play("step", -32.0, randf_range(0.9, 1.1))
		else:
			Sfx.play("step", -10.0 if sprinting else -20.0, randf_range(0.9, 1.1))
			make_noise(Tuning.NOISE_SPRINT if sprinting else Tuning.NOISE_WALK)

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
