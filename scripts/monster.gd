class_name Monster
extends AnimatableBody3D
## The entity. Reactive rather than clever: it follows sounds, chases what it
## sees, and goes berserk when a speaker is blaring.

enum S { WANDER, INVESTIGATE, SEARCH, CHASE, LURED, RAMPAGE, SMASH, TO_EXIT, CAMP }

var game: Game
var fac: Facility
var state := S.WANDER
var aggression := 0.0
var target := Vector3.ZERO
var last_seen := Vector3.ZERO
var unseen := 0.0
var timer := 0.0
var speaker: Speaker = null
var lost_speakers := {} ## speakers it can hear but not pin down (echoes)
var stride := 0.0
var limbs: Array[Node3D] = []
var eyes := StandardMaterial3D.new()
var growl: AudioStreamPlayer3D

func _ready() -> void:
	sync_to_physics = false
	collision_layer = 4
	collision_mask = 0
	add_to_group("radar_contact")
	_build_body()
	growl = Sfx.loop_at("growl", self, -4.0, 22.0)
	growl.position.y = 2.0
	growl.play()
	NoiseBus.noise_made.connect(hear)
	for s in fac.speakers:
		s.turned_on.connect(_on_speaker)
	target = global_position

func _build_body() -> void:
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.16, 0.13, 0.13)
	Props.box(self, Vector3(0, 1.55, 0), Vector3(0.45, 0.9, 0.28), skin)
	Props.box(self, Vector3(0, 2.3, -0.08), Vector3(0.26, 0.42, 0.3), skin)
	eyes.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eyes.albedo_color = Color.BLACK
	for x: float in [-0.07, 0.07]:
		Props.mesh(self, Vector3(x, 2.36, -0.24), Vector3(0.035, 0.02, 0.02), eyes)
	for x: float in [-0.32, 0.32, -0.13, 0.13]:
		var arm := absf(x) > 0.2
		var pivot := Node3D.new()
		pivot.position = Vector3(x, 1.95 if arm else 1.1, 0)
		add_child(pivot)
		var length := 1.35 if arm else 1.1
		Props.mesh(pivot, Vector3(0, -length / 2, 0), Vector3(0.1, length, 0.12), skin)
		limbs.append(pivot)
		var c := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(0.1, length, 0.12)
		c.shape = b
		c.position = pivot.position + Vector3(0, -length / 2, 0)
		add_child(c)

# --- Senses ---

func hear(pos: Vector3, radius: float, _by_player: bool) -> void:
	if game.state != Game.State.PLAY or game.escaping:
		return
	if global_position.distance_to(pos) > radius:
		return # too far away for a noise this quiet
	aggression = minf(1.0, aggression + 0.02 + radius / 150.0)
	if state in [S.WANDER, S.INVESTIGATE, S.SEARCH]:
		target = pos
		state = S.INVESTIGATE

func _on_speaker(s: Speaker) -> void:
	if game.escaping:
		return
	aggression = 1.0
	if fac.path_distance(global_position, s.global_position) > Tuning.LURE_PATH:
		lost_speakers[s] = true
	else:
		lost_speakers.erase(s)

func can_see_player() -> bool:
	var p := game.player
	var eye := global_position + Vector3.UP * 2.2
	var d := global_position.distance_to(p.global_position)
	var reach := Tuning.SIGHT_DARK_CROUCHED if p.crouching else Tuning.SIGHT_DARK
	if game.escaping:
		reach = Tuning.SIGHT_RED_LIGHT
	elif fac.in_office(p.global_position):
		reach = Tuning.SIGHT_OFFICE
	if d > reach:
		return false
	var q := PhysicsRayQueryParameters3D.create(eye, p.cam.global_position, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

# --- Brain ---

func _physics_process(dt: float) -> void:
	if game.state != Game.State.PLAY:
		return
	aggression = maxf(0.0, aggression - dt / Tuning.ENTITY_CALM_TIME)
	timer -= dt
	var sees := can_see_player()
	if sees:
		last_seen = game.player.global_position
		unseen = 0.0
		if state != S.CHASE:
			state = S.CHASE
			speaker = null
			aggression = 1.0
			Sfx.play_at("screech", self, global_position, 6.0, 50.0)
		if global_position.distance_to(last_seen) < Tuning.KILL_RANGE:
			game.player_caught()
			return
	elif state != S.CHASE:
		if game.escaping:
			if state not in [S.TO_EXIT, S.CAMP] and timer <= 0.0:
				state = S.TO_EXIT
		else:
			_check_speakers()
	eyes.albedo_color = Color(0.8, 0.05, 0.02) if state == S.CHASE else Color.BLACK

	match state:
		S.WANDER:
			if move_to(target, Tuning.ENTITY_WANDER_SPEED, dt):
				_new_wander()
		S.INVESTIGATE:
			if move_to(target, lerpf(Tuning.ENTITY_SLOW, Tuning.ENTITY_FAST, aggression), dt):
				_start_search()
		S.SEARCH:
			if timer <= 0.0:
				state = S.WANDER
				_new_wander()
			elif move_to(target, lerpf(Tuning.ENTITY_SLOW, 3.0, aggression), dt):
				target = fac.cell_pos(fac.random_cell_near(fac.cell_of(global_position), 1))
		S.CHASE:
			unseen += dt
			# For a moment after losing sight it still knows which way you went.
			if unseen < 0.8:
				last_seen = game.player.global_position
			var there := move_to(last_seen, Tuning.ENTITY_CHASE_SPEED, dt)
			if unseen > Tuning.LOSE_SIGHT_TIME or (there and unseen > 1.0):
				if game.escaping:
					state = S.TO_EXIT
				else:
					_start_search()
		S.LURED:
			if move_to(fac.cell_pos(fac.cell_of(speaker.global_position)), Tuning.ENTITY_RAMPAGE_SPEED, dt):
				state = S.SMASH
				timer = 3.0
		S.RAMPAGE:
			_smash_nearby_panels()
			if move_to(target, Tuning.ENTITY_RAMPAGE_SPEED, dt):
				target = fac.cell_pos(fac.random_cell())
				Sfx.play_at("smash", self, global_position, 2.0, 45.0, randf_range(0.7, 1.0))
		S.SMASH:
			rotation.y += sin(timer * 23.0) * dt * 14.0
			if timer <= 0.0:
				_smash_nearby_panels()
				speaker.destroy()
				speaker = null
				_start_search()
		S.TO_EXIT:
			if move_to(fac.cell_pos(fac.exit_cell), 3.4, dt):
				state = S.CAMP
		S.CAMP:
			rotation.y += dt * 0.8
	_animate()

## A blaring speaker overrides everything except a player in plain sight.
func _check_speakers() -> void:
	var best: Speaker = null
	var best_d := INF
	var any := false
	for s in fac.speakers:
		if not s.on:
			lost_speakers.erase(s)
			continue
		any = true
		var d := fac.path_distance(global_position, s.global_position)
		if lost_speakers.has(s) and d <= Tuning.FIND_PATH:
			lost_speakers.erase(s)
		if not lost_speakers.has(s) and d < best_d:
			best = s
			best_d = d
	if best:
		if speaker != best or state not in [S.LURED, S.SMASH]:
			speaker = best
			state = S.LURED
	elif any:
		if state != S.RAMPAGE:
			state = S.RAMPAGE
			target = fac.cell_pos(fac.random_cell())
			Sfx.play_at("screech", self, global_position, 6.0, 60.0, 0.8)
	elif state in [S.LURED, S.SMASH, S.RAMPAGE]:
		speaker = null
		_start_search()

func _smash_nearby_panels() -> void:
	for p in fac.panels:
		if not p.dead and fac.cell_of(p.global_position) == fac.cell_of(global_position):
			Sfx.play_at("smash", self, p.global_position, 6.0, 60.0)
			p.destroy()

func _start_search() -> void:
	state = S.SEARCH
	timer = 5.0 + 7.0 * aggression
	target = global_position

func _new_wander() -> void:
	if randf() < Tuning.WANDER_BIAS:
		target = fac.cell_pos(fac.random_cell_near(fac.cell_of(game.player.global_position), 4))
	else:
		target = fac.cell_pos(fac.random_cell())

func start_escape() -> void:
	speaker = null
	timer = Tuning.ESCAPE_HEAD_START
	aggression = 1.0
	if state != S.CHASE:
		state = S.SEARCH
	Sfx.play_at("screech", self, global_position, 8.0, 90.0, 0.7)

# --- Movement ---

## Walk towards a point through the maze. Returns true on arrival.
## Two connected cells always form a clear rectangle, so stepping from cell to
## cell can never cut through a wall.
func move_to(p: Vector3, speed: float, dt: float) -> bool:
	p.y = 0.0
	var a := fac.cell_of(global_position)
	var b := fac.cell_of(p)
	var goal := p
	if a != b and not fac.is_open(a, b):
		var path := fac.path_cells(global_position, p)
		goal = fac.cell_pos(Vector2i(path[1]))
	var to := goal - global_position
	to.y = 0.0
	if goal == p and to.length() < 0.25:
		return true
	var step := to.limit_length(speed * dt)
	global_position += step
	if to.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, dt * 8.0))
	stride += step.length()
	if stride > 1.3:
		stride = 0.0
		Sfx.play_at("stomp", self, global_position, 0.0, 26.0, randf_range(0.85, 1.05))
	return false

func _animate() -> void:
	var swing := sin(stride / 1.3 * TAU) * 0.5
	for i in limbs.size():
		limbs[i].rotation.x = swing * (1.0 if i % 3 == 0 else -1.0)
