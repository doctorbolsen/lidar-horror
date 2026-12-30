class_name Monster
extends AnimatableBody3D
## The entity. It is blind: it clicks, and the echo tells it who is there. It
## follows sounds, and goes berserk when a speaker is blaring. Now and then it
## falls silent and stalks, and it feels the lidar on its skin.
## It crawls, on the walls and the ceiling as happily as on the floor.

enum S { WANDER, INVESTIGATE, SEARCH, CHASE, LURED, RAMPAGE, SMASH, TO_EXIT, CAMP, STALK, KILL }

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
var _was := Vector3.ZERO ## position last frame
var body := EntityBody.new()
var chasing := 0.0 ## seconds into the current chase
var stalk_rest := Tuning.STALK_REST
var scanned := 0.0 ## how much lidar it has felt lately
var growl: AudioStreamPlayer3D
var bash_wait := 0.0
var prey: Player = null ## who it is chasing
var click_wait := 1.0 ## seconds until it clicks again
var surface := 0 ## what it is crawling on: 0 floor, 1 ceiling, 2 and 3 the walls right and left
var surface_time := 0.0
var _stood := {} ## player -> [where they were at the last click, whether they have moved since]
# In co-op only the host thinks; everyone else just follows these.
var net_pos := Vector3.ZERO
var net_yaw := 0.0

func _ready() -> void:
	sync_to_physics = false
	collision_layer = 4
	collision_mask = 0
	add_to_group("radar_contact")
	add_to_group("walker")
	add_child(body)
	body.setup(self)
	growl = Sfx.loop_at("growl", self, -4.0, 22.0)
	growl.position.y = 2.0
	growl.play()
	target = global_position
	net_pos = global_position
	if not multiplayer.is_server():
		return
	NoiseBus.noise_made.connect(hear)
	for s in fac.speakers:
		s.turned_on.connect(_on_speaker)

# --- Senses ---

func hear(pos: Vector3, radius: float, _by_player: bool) -> void:
	if game.state != Game.State.PLAY or game.escaping:
		return
	if global_position.distance_to(pos) > radius:
		return # too far away for a noise this quiet
	aggression = minf(1.0, aggression + 0.02 + radius / 150.0)
	if state == S.STALK:
		target = pos # it knows where you are now, and stays quiet
	elif state in [S.WANDER, S.INVESTIGATE, S.SEARCH]:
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

## The closest survivor its echo finds, or null.
func look() -> Player:
	var best: Player = null
	for p in game.living():
		if p == game.player and (game.unseen or game.kill_clock >= 0.0):
			continue
		if can_see(p) and (best == null or global_position.distance_to(p.global_position) < global_position.distance_to(best.global_position)):
			best = p
	return best

## Light means nothing to it. Being small, still or behind something does.
func can_see(p: Player) -> bool:
	if global_position.distance_to(p.global_position) > echo_reach(p):
		return false
	return _clear_to(p)

func echo_reach(p: Player) -> float:
	if state == S.STALK:
		return Tuning.CLOSE_STALK # silent, so it has to be almost on top of you
	if game.escaping:
		return Tuning.ECHO_ESCAPE
	if state == S.CHASE:
		return Tuning.ECHO_CHASE_CROUCHED if p.crouching else Tuning.ECHO_CHASE
	var reach := lerpf(Tuning.ECHO_CALM, Tuning.ECHO_ANGRY, aggression)
	if p.crouching:
		reach *= Tuning.ECHO_CROUCHED
	if _stood.has(p) and p.global_position.distance_to(_stood[p]) < 0.15:
		reach *= Tuning.ECHO_STILL
	return reach

func _clear_to(p: Player) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.3, p.cam.global_position, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## It finds people when it clicks. Between clicks it only notices what it can touch.
func _sense(dt: float) -> Player:
	click_wait -= dt
	if click_wait <= 0.0:
		var angry := state in [S.CHASE, S.RAMPAGE]
		click_wait = Tuning.CLICK_CHASE if angry else lerpf(Tuning.CLICK_CALM, Tuning.CLICK_ANGRY, aggression) * randf_range(0.8, 1.2)
		var found := look()
		for p in game.living():
			_stood[p] = p.global_position
		if state != S.STALK:
			game.world_sound("click" if angry else "clicks", mouth_pos(), 2.0 if angry else -1.0, 26.0, randf_range(0.88, 1.12))
		return found
	for p in game.living():
		if p == game.player and (game.unseen or game.kill_clock >= 0.0):
			continue
		if global_position.distance_to(p.global_position) < Tuning.CLOSE_TOUCH and _clear_to(p):
			return p
	return null

func mouth_pos() -> Vector3:
	return body.mouth()

# --- Brain ---

func _physics_process(dt: float) -> void:
	if game.state == Game.State.DEAD:
		_animate(dt) # it finishes what it started
	if game.state != Game.State.PLAY:
		return
	if not multiplayer.is_server():
		_follow_network(dt)
		return
	if state == S.KILL:
		timer -= dt
		_animate(dt)
		if timer <= 0.0:
			state = S.SEARCH
			target = global_position
			timer = 6.0
		return
	aggression = maxf(menace() * Tuning.MENACE_AGGRESSION, aggression - dt / Tuning.ENTITY_CALM_TIME)
	scanned = maxf(0.0, scanned - dt * Tuning.SCAN_FADE)
	stalk_rest -= dt
	timer -= dt
	body.wants_up = state in [S.SMASH, S.CAMP]
	var seen := _sense(dt)
	if seen:
		prey = seen
		last_seen = seen.global_position
		unseen = 0.0
		if state != S.CHASE:
			state = S.CHASE
			chasing = 0.0
			speaker = null
			aggression = 1.0
			game.world_sound("screech", global_position, 6.0, 50.0)
		if global_position.distance_to(last_seen) < Tuning.KILL_RANGE:
			state = S.KILL
			timer = Tuning.KILL_TIME
			body.kill = 0.0
			game.catch_player(seen)
			return
	elif state != S.CHASE:
		if game.escaping:
			if state not in [S.TO_EXIT, S.CAMP] and timer <= 0.0:
				state = S.TO_EXIT
		else:
			_check_speakers()

	match state:
		S.WANDER:
			if stalk_rest <= 0.0 and _start_stalk():
				pass
			elif move_to(target, Tuning.ENTITY_WANDER_SPEED, dt):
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
		S.STALK:
			# Creep close, then stand in the dark and wait.
			move_to(target, Tuning.STALK_SPEED, dt)
			if timer <= 0.0:
				_end_stalk()
		S.CHASE:
			unseen += dt
			chasing += dt
			# For a moment after losing sight it still knows which way you went.
			if unseen < 0.8 and prey in game.living():
				last_seen = prey.global_position
			var there := move_to(last_seen, chase_speed(), dt)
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
				game.world_sound("smash", global_position, 2.0, 45.0, randf_range(0.7, 1.0))
		S.SMASH:
			rotation.y += sin(timer * 23.0) * dt * 14.0
			if timer <= 0.0:
				_smash_nearby_panels()
				game.entity_broke_speaker(speaker.index)
				speaker = null
				_start_search()
		S.TO_EXIT:
			if move_to(fac.cell_pos(fac.exit_cell), 3.4, dt):
				state = S.CAMP
		S.CAMP:
			rotation.y += dt * 0.8
	_choose_surface(dt)
	_animate(dt)

## A blaring speaker overrides everything except a player in plain sight.
func _check_speakers() -> void:
	var best: Speaker = null
	var best_d := INF
	var any := false
	if state == S.SMASH and speaker and speaker.on:
		return # one at a time
	for s in fac.speakers:
		if not s.on:
			lost_speakers.erase(s)
			continue
		any = true
		var d := fac.path_distance(global_position, s.global_position)
		if s.unbearable(): # no echo can hide it for this long, and nothing matters more
			if lost_speakers.erase(s):
				game.world_sound("screech", global_position, 8.0, 80.0, 0.6)
			d -= 1e6
		elif lost_speakers.has(s) and d <= Tuning.FIND_PATH:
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
			game.world_sound("screech", global_position, 6.0, 60.0, 0.8)
	elif state in [S.LURED, S.SMASH, S.RAMPAGE]:
		speaker = null
		_start_search()

func _smash_nearby_panels() -> void:
	for p in fac.panels:
		if not p.dead and fac.cell_of(p.global_position) == fac.cell_of(global_position):
			game.world_sound("smash", p.global_position, 6.0, 60.0)
			game.entity_broke_panel(p.index)

## 0 with every panel up, 1 once they are all down.
func menace() -> float:
	return 1.0 - float(game.panels_left) / maxi(1, fac.panels.size())

func chase_speed() -> float:
	if game.escaping:
		return Tuning.ENTITY_ESCAPE_CHASE
	return minf(Tuning.ENTITY_CHASE_TOP, Tuning.ENTITY_CHASE_SPEED + chasing * Tuning.ENTITY_CHASE_GAIN)

## Go quiet and head for somewhere right beside a survivor.
func _start_stalk() -> bool:
	stalk_rest = 5.0 # nobody in range: try again soon
	var near := game.living().filter(func(p: Player) -> bool: return fac.path_distance(global_position, p.global_position) < Tuning.STALK_RANGE)
	if near.is_empty() or game.unseen:
		return false
	var p: Player = near.pick_random()
	target = fac.cell_pos(fac.random_cell_near(fac.cell_of(p.global_position), 1))
	state = S.STALK
	timer = Tuning.STALK_TIME
	stalk_rest = timer + lerpf(Tuning.STALK_REST, Tuning.STALK_REST_LATE, menace()) * randf_range(0.7, 1.3)
	return true

func _end_stalk() -> void:
	state = S.WANDER
	_new_wander()

## Beams on its skin. Glimpse it and it only stirs; keep it lit and it comes.
func feel_scan(from: Vector3, beams: int) -> void:
	if state not in [S.WANDER, S.INVESTIGATE, S.SEARCH, S.STALK]:
		return
	var before := scanned
	scanned += beams
	if scanned >= Tuning.SCAN_LIMIT:
		scanned = 0.0
		aggression = 1.0
		state = S.INVESTIGATE
		target = from
		game.world_sound("screech", global_position, 4.0, 55.0, 0.85)
	elif before < Tuning.SCAN_LIMIT / 2 and scanned >= Tuning.SCAN_LIMIT / 2:
		game.world_sound("screech", global_position, -10.0, 30.0, 0.45)

func _start_search() -> void:
	state = S.SEARCH
	timer = 5.0 + 7.0 * aggression
	target = global_position

func _new_wander() -> void:
	var choices := game.living().filter(func(p: Player) -> bool: return p != game.player or not game.unseen)
	if randf() < Tuning.WANDER_OFFICE:
		target = fac.cell_pos(fac.cell_of(fac.boards.pick_random().global_position))
	elif randf() < Tuning.WANDER_BIAS and not choices.is_empty():
		target = fac.cell_pos(fac.random_cell_near(fac.cell_of(choices.pick_random().global_position), 4))
	else:
		target = fac.cell_pos(fac.random_cell())

func start_escape() -> void:
	speaker = null
	timer = Tuning.ESCAPE_HEAD_START
	aggression = 1.0
	if state not in [S.CHASE, S.KILL]:
		state = S.SEARCH
	game.world_sound("screech", global_position, 8.0, 90.0, 0.7)

# --- Movement ---

## Pick something to crawl on, and leave it again where it runs out.
func _choose_surface(dt: float) -> void:
	surface_time -= dt
	if body.wants_up or state in [S.KILL, S.SMASH, S.CAMP]:
		surface = 0
		surface_time = 1.0
		return
	if surface_time <= 0.0:
		var bold := 0.8 if state == S.STALK else (0.5 if state == S.CHASE else 0.65)
		surface_time = randf_range(1.6, 4.5)
		surface = 0
		if randf() < bold:
			var choices: Array[int] = [1]
			for side: int in [2, 3]:
				if state != S.STALK and _wall_gap(side) > 0.0:
					choices.append_array([side, side])
			surface = choices.pick_random()
		if surface < 2 and state != S.STALK: # keep feeling around for a wall
			surface_time = randf_range(0.7, 2.2)
	if surface == 0:
		return
	if surface >= 2 and _wall_gap(surface) <= 0.0:
		surface = 1 if randf() < 0.6 else 0 # the wall ends here; look for another soon
		surface_time = minf(surface_time, randf_range(0.3, 0.8))
	if surface == 1 and not fac.has_ceiling(fac.cell_of(global_position)):
		surface = 0

## Distance from the middle of the hall to the wall beside it; 0 if there is none
## it could crawl along.
func _wall_gap(side: int) -> float:
	var right := global_transform.basis.x * (1.0 if side == 2 else -1.0)
	var d := Vector2i(roundi(right.x), roundi(right.z))
	if absi(d.x) + absi(d.y) != 1 or maxf(absf(right.x), absf(right.z)) < 0.94:
		return 0.0
	var gap := fac.climbable(fac.cell_of(global_position), d)
	if gap <= 0.0:
		return 0.0
	var off := global_position - fac.cell_pos(fac.cell_of(global_position))
	return maxf(0.3, gap - off.dot(Vector3(d.x, 0, d.y)))

## Roll the body round to the chosen surface. Runs for everyone in co-op.
func _cling(dt: float) -> void:
	var goal: float = [0.0, PI, PI / 2, -PI / 2][surface]
	if state == S.KILL:
		goal = 0.0
	body.climb = rotate_toward(body.climb, goal, dt * (14.0 if state == S.KILL else 5.0))
	if surface == 0 and absf(wrapf(body.climb, -PI, PI)) < 0.01:
		body.climb = 0.0
	var gap := 0.0
	if absf(sin(body.climb)) > 0.05:
		gap = _wall_gap(2 if sin(body.climb) > 0.0 else 3)
	body.wall_gap = lerpf(body.wall_gap, gap, minf(1.0, dt * 10.0))
	body.ceiling = lerpf(body.ceiling, fac.ceiling_at(global_position), minf(1.0, dt * 12.0))

## Walk towards a point through the maze. Returns true on arrival.
## Two connected cells form a clear rectangle, so stepping from cell to cell can
## never cut through a wall. Doorways are crossed through their middle.
func move_to(p: Vector3, speed: float, dt: float) -> bool:
	p.y = 0.0
	var a := fac.cell_of(global_position)
	var b := fac.cell_of(p)
	var goal := p
	if a != b:
		var next := b
		if not fac.is_open(a, b) or fac.blast_door_at(a, b):
			var path := fac.route(global_position, p)
			if path.size() < 2:
				return true # nowhere to go
			next = Vector2i(path[1])
			goal = fac.cell_pos(next)
		var barrier := fac.blast_door_at(a, next)
		if barrier:
			# Idle or searching, it turns back. With a purpose, it breaks through.
			if state in [S.WANDER, S.SEARCH, S.STALK]:
				return true
			goal = fac.cell_pos(a).lerp(fac.cell_pos(next), 0.3)
			body.wants_up = true
			if global_position.distance_to(goal) < 0.2:
				bash_wait -= dt
				if bash_wait <= 0.0:
					bash_wait = Tuning.DOOR_HIT_TIME
					game.entity_hit_door(barrier.index)
				return false
		elif fac.door_rising(a, next):
			return false # wait for it to clear
		elif fac.is_door(a, next):
			goal = fac.cell_pos(a).lerp(fac.cell_pos(next), 0.6)
		# Take turns through the middle of the cell: the corners are cluttered.
		var way := (fac.cell_pos(next) - fac.cell_pos(a)).normalized()
		var off := global_position - fac.cell_pos(a)
		var along := off.dot(way)
		if (off - way * along).slide(Vector3.UP).length() > 0.5:
			goal = fac.cell_pos(a) + way * (maxf(along, 0.0) + 0.3)
	var to := goal - global_position
	to.y = 0.0
	if goal == p and to.length() < 0.25:
		return true
	var step := to.limit_length(speed * dt)
	global_position += step
	if to.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, dt * 8.0))
	return false

func _stomp() -> void:
	if state != S.STALK:
		if fac.on_catwalk(global_position):
			Sfx.play_at("grate", self, global_position, 2.0, 34.0, 0.6)
		if body.up > 0.5:
			Sfx.play_at("stomp", self, global_position, 0.0, 26.0, randf_range(0.85, 1.05))
		else: # you can hear whether it is above you
			Sfx.play_at("scuttle", self, body.global_position, 1.0, 26.0, randf_range(0.85, 1.05) * (1.25 if surface == 1 else 1.0))
		if fac.in_puddle(global_position): # water gives it away too
			Sfx.play_at("splash", self, global_position, 0.0, 26.0, 0.7)

func _follow_network(dt: float) -> void:
	var from := global_position
	global_position = net_pos if from.distance_to(net_pos) > 5.0 else from.lerp(net_pos, minf(1.0, dt * 12.0))
	rotation.y = lerp_angle(rotation.y, net_yaw, minf(1.0, dt * 12.0))
	_animate(dt)

func _animate(dt: float) -> void:
	# While stalking it has no footsteps, no breath and no heartbeat.
	var silent := state == S.STALK
	if silent == is_in_group("radar_contact"):
		if silent:
			remove_from_group("radar_contact")
		else:
			add_to_group("radar_contact")
		growl.stream_paused = silent
	var moved := _was.distance_to(global_position)
	_was = global_position
	body.kill = maxf(0.0, body.kill) + dt if state == S.KILL else -1.0
	_cling(dt)
	growl.position = body.position + body.basis.y * 0.6
	if body.walk(minf(moved, 0.5), dt, state in [S.CHASE, S.RAMPAGE, S.SMASH], silent):
		_stomp()
	if body.snapped and state == S.CHASE:
		Sfx.play_at("snap", self, mouth_pos(), 2.0, 18.0, randf_range(0.8, 1.1))
