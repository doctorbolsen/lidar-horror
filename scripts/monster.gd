class_name Monster
extends AnimatableBody3D
## The entity. It is blind: it clicks, and the echo tells it who is there. It
## follows sounds, and goes berserk when a speaker is blaring. Now and then it
## falls silent and stalks, and it feels the lidar on its skin.
## It crawls, now and then on the walls and the ceiling, and it leaps.
## It makes very little noise: the radar is what finds it, not your ears.
## Left alone it roams all of the building, and has habits: see IDLE.
## It starts out timid and gets worse with every panel lost: see threat().

enum S { WANDER, INVESTIGATE, SEARCH, CHASE, LURED, RAMPAGE, SMASH, HAVOC, STALK, KILL, STUN,
	SNIFF, DRAG, HANG, CHEW, FRENZY, DOCILE,
	LISTEN, TRACK, FLANK } ## the last three: see Wits
## What it gets up to when nothing is the matter. Any noise or echo ends these.
const WRECKS := 5 ## kinds of wreckage: audio/wreck1 and so on
const IDLE: Array[S] = [S.WANDER, S.SNIFF, S.DRAG, S.HANG, S.CHEW, S.FRENZY, S.LISTEN, S.TRACK]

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
var burrow: Burrow ## the part of it that knows about the maintenance tunnels
var wits: Wits ## and the one with the tricks
var chasing := 0.0 ## seconds into the current chase
var stalk_rest := 30.0
var scanned := 0.0 ## how much lidar it has felt lately
var heading := Vector3.ZERO ## where it was last told to go
var voice_rest := 0.0 ## seconds until it may screech again
var click_heard := 10.0 ## seconds until a click is loud enough for you
## For the tutorial, on the host. While true it hears, feels, hunts and kills
## nobody, and stays where it is unless something sets its state and target, or a
## speaker lures it. Turning it off again makes it dangerous as usual.
var passive := false
var threat_set := -1.0 ## 0 to 1 fixes the threat and skips the grace period, for tests
var woken := false ## provoked during the grace period, which ends it
var warning := 0.0 ## seconds left of rearing up at whoever it has just found
var calm_for := 99.0 ## seconds since its last chase
var tired := 0.0 ## seconds left of leaving everybody alone after one
var stun_next := false ## the last panel fell while it was killing somebody
var rage := 0.0 ## seconds of fury left after its collar went off
var leap := -1.0 ## seconds into a leap, all three parts of it; below 0 if none
var leap_wait := 8.0
var leap_way := Vector3.ZERO
var leap_length := 0.0
var leap_step := Vector3.ZERO ## the whole flight, once it has taken off
var leap_onto := 0
var blaring := 0.0 ## seconds of tracker noise left
var tear_off := false ## the collar goes when that ends
var blare: AudioStreamPlayer3D
var bash_wait := 0.0
var prey: Player = null ## who it is chasing
var click_wait := 1.0 ## seconds until it clicks again
var surface := 0 ## what it is crawling on: 0 floor, 1 ceiling, 2 and 3 the walls right and left
var surface_time := 10.0
var _wall := 0 ## the wall it is on, or still coming down from
var _leap_heard := -1.0 ## `leap` a frame ago, for the sounds
# Roaming, on the host
var clock := 0.0
var trod := {} ## cell -> when it was last there
var trail: Array[Vector2i] = [] ## the way it has picked to where it is wandering
var trail_to := Vector3.INF ## the target that way leads to
var trot := false ## it is in a hurry to get there, for reasons of its own
var plan := S.WANDER ## what it means to do once it gets there
var vat := Vector3.ZERO ## the one it means to chew on
var chewed := 0.0 ## seconds of chewing the coolant bay has had
var arena: Facility.Room ## the room it throws itself about in
# On hard it goes through the rooms one by one, and keeps an eye on the panels
var searched := {} ## index of a room -> when it last set out to search it
var sweep: Array[Vector2i] = [] ## the corners of this one it has still to look into
var inkling := Vector3.INF ## the part of the building it thinks somebody is in; not where they are
var _inkling_wait := 0.0 ## seconds until it thinks again
var _at_panel := false ## its last stop was a panel, so the next one is a room
var _nosed := false ## it has had a sniff round where it is standing
var _maze: AStar2D ## its own map, on which it likes some ways better than others
var _last_cell := Vector2i(-99, -99)
var sniff_wait := randf_range(Tuning.SNIFF_REST.x, Tuning.SNIFF_REST.y)
var drag_wait := randf_range(Tuning.DRAG_REST.x, Tuning.DRAG_REST.y)
var hang_wait := randf_range(Tuning.HANG_REST.x, Tuning.HANG_REST.y)
var chew_wait := randf_range(Tuning.CHEW_REST.x, Tuning.CHEW_REST.y)
var frenzy_wait := randf_range(Tuning.FRENZY_REST.x, Tuning.FRENZY_REST.y)
var _noise_wait := 0.0 ## seconds until the next sound of what it is doing. Everyone counts their own
var _bites := 0
var _next_splash := 0.0 ## with the sprinklers on there is water everywhere: not at every step
# Fair play and pacing, on the host: see _tell and _pace
var pressure := 0.0 ## how hard it has pressed everybody lately, 0 to 1
var quiet_for := 0.0 ## seconds since it was last anywhere near somebody
var leaving := 0.0 ## seconds it will go on keeping its distance, whatever its rounds say
var fed := 0.0 ## seconds it goes on keeping away from whoever it has just killed
var fed_at := Vector3.ZERO
var nearest := INF ## metres of corridor to the nearest survivor, as of a moment ago
var _told := {} ## player -> [seconds since they first heard it come, seconds since it was last in range]
var _tell_wait := 0.0
var _look_wait := 0.0
var _passing := false ## it has been close to somebody and has not found them
var _stood := {} ## player -> [where they were at the last click, whether they have moved since]
# In co-op only the host thinks; everyone else just follows these.
var net_pos := Vector3.ZERO
var net_yaw := 0.0

func _ready() -> void:
	sync_to_physics = false
	collision_layer = 4
	collision_mask = 0
	add_to_group("radar_contact")
	add_child(body)
	body.setup(self)
	burrow = Burrow.new(self)
	wits = Wits.new(self)
	target = global_position
	heading = target
	_was = global_position
	net_pos = global_position
	if not multiplayer.is_server():
		return
	NoiseBus.noise_made.connect(hear)
	for s in fac.speakers:
		s.turned_on.connect(_on_speaker)

# --- Threat ---

## 0 at the start of a run, 1 with one panel left. The same for everyone in co-op.
func threat() -> float:
	if threat_set >= 0.0 and not game.escaping:
		return threat_set
	if game.escaping:
		return game.rules.threat
	return clampf(_lost() + Tuning.THREAT_TIME * minf(1.0, game.run_time / Tuning.THREAT_TIME_FULL), 0.0, 1.0) * game.rules.threat

## What the panels alone make of it: see `steps` in Levels. On another number of panels
## (the tutorials) the same steps are spread over those.
func _lost() -> float:
	var all := fac.panels.size()
	var steps: Array = game.rules.steps
	var at := float(all - game.panels_left) / maxi(1, all - 1) * (steps.size() - 1)
	var i := clampi(floori(at), 0, steps.size() - 2)
	return lerpf(steps[i], steps[i + 1], clampf(at - i, 0.0, 1.0))

## A number from Tuning written as Vector2(calm, late), as it is now.
func _now(v: Vector2) -> float:
	return lerpf(v.x, v.y, pow(threat(), Tuning.THREAT_CURVE))

## The start of a run, when it keeps away and does not hunt.
func grace() -> bool:
	return threat_set < 0.0 and not woken and game.run_time < Tuning.GRACE_TIME * game.rules.grace and game.panels_left == fac.panels.size()

# --- Senses ---

func hear(pos: Vector3, radius: float, by_player: bool) -> void:
	if game.state != Game.State.PLAY or passive or tired > 0.0 or docile > 0.0 or grace():
		return
	if fac.dead_air(pos) or fac.dead_air(global_position):
		return # the echo test chamber lets no sound in or out
	if fed > 0.0: # they have come for the body: it is in no hurry to go back there
		radius *= clampf(1.0 - game.rules.body / 100.0, 0.3, 1.0)
	if burrow.hears_at(pos) > radius * hearing():
		return # too far away for a noise this quiet
	if game.escaping:
		if by_player and not game.tutorial: # all else is the alarm, or its own doing
			_go_for(pos)
		return
	aggression = minf(1.0, aggression + (0.02 + radius / 150.0) * _now(Tuning.ANGER))
	if state == S.STALK:
		target = burrow.ground(pos) # it knows where you are now, and stays quiet
	elif state in IDLE or state in [S.INVESTIGATE, S.SEARCH]:
		target = _where_about(pos)
		state = S.INVESTIGATE

## Where it goes about a noise: early in a run not quite to where that was.
func _where_about(pos: Vector3) -> Vector3:
	if Crawlways.inside(pos):
		return burrow.noted(pos)
	var astray := roundi(_now(Tuning.HEARING_ASTRAY))
	return fac.cell_pos(fac.random_cell_near(fac.cell_of(pos), astray)) if astray > 0 else pos

## The share of the distances listed under Noise that it hears. Falling water drowns some.
func hearing() -> float:
	return _now(Tuning.HEARING) * game.rules.hearing * wits.ears() * _crowd() * (Tuning.RAIN_HEARING if game.raining else 1.0) * (Tuning.ESCAPE_HEARING * (Tuning.HAVOC_DULLED if state == S.INVESTIGATE else _dulled()) if game.escaping else 1.0)

## Many people make more noise between them. Where `crowd` says so, it takes that into account.
func _crowd() -> float:
	return 1.0 - game.rules.crowd * clampi(game.players.size() - 1, 0, 4)

## Throwing itself about in a room it makes too much noise to notice much else. Nor does
## it hear well while it races after a noise, so that a head start is worth something.
func _dulled() -> float:
	return Tuning.HAVOC_DULLED if state == S.FRENZY else 1.0

## During the escape: somebody is over there. It stops and lets them know, and then it
## comes, to where the noise was. Whoever goes on making noise close by leads it on.
func _go_for(pos: Vector3) -> void:
	if state not in [S.HAVOC, S.FRENZY, S.SEARCH, S.INVESTIGATE]:
		return
	target = _where_about(pos)
	if state == S.INVESTIGATE:
		return
	state = S.INVESTIGATE
	aggression = 1.0
	warning = Tuning.ESCAPE_WARNING * game.rules.warning
	if leap < Tuning.LEAP_WIND:
		leap = -1.0 # not in the air yet
	if voice_rest > 0.0:
		game.world_sound("growl", mouth_pos(), 8.0, 50.0, 1.1)
	_screech(6.0, 60.0, 1.1)

## Nobody to be found where the noise was: it looks about for a moment, unless that is
## on the doorstep, and then has rooms to wreck.
func _chase_noise(dt: float) -> void:
	if warning > 0.0:
		var to := target - global_position
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, dt * 8.0))
		leap_wait = maxf(leap_wait, 0.5)
	elif move_to(target, Tuning.ENTITY_ESCAPE, dt):
		if _doorstep(fac.cell_of(global_position)):
			_next_room()
		else:
			state = S.SEARCH
			target = global_position
			timer = Tuning.ESCAPE_SEARCH

func _on_speaker(s: Speaker) -> void:
	if game.escaping:
		return
	if docile <= 0.0:
		aggression = 1.0
	if burrow.between(global_position, s.global_position) > Tuning.LURE_PATH:
		lost_speakers[s] = true
	else:
		lost_speakers.erase(s)

## The closest survivor its echo finds, or null.
func look() -> Player:
	var best: Player = null
	for p in game.living():
		if p.safe > 0.0 or game.unnoticed(p) or game.held(p):
			continue
		if can_see(p) and _fair(p) and (best == null or global_position.distance_to(p.global_position) < global_position.distance_to(best.global_position)):
			best = p
	return best

## Light means nothing to it. Being small, still or behind something does.
func can_see(p: Player) -> bool:
	if Crawlways.inside(p.global_position) or global_position.distance_to(p.global_position) > echo_reach(p) * game.rules.echo:
		return false
	return _clear_to(p)

func echo_reach(p: Player) -> float:
	if fac.dead_air(p.global_position) or fac.dead_air(global_position):
		return Tuning.CLOSE_TOUCH # no echo comes back: it has to bump into you
	if (state == S.STALK or wits.lurking()) and not p.holding:
		return Tuning.CLOSE_STALK # silent, so it has to be almost on top of you
	if game.escaping:
		if state == S.CHASE or game.tutorial:
			return Tuning.ECHO_ESCAPE_CHASE
		return Tuning.ECHO_ESCAPE * _dulled() * (Tuning.ECHO_ESCAPE_CROUCHED if p.crouching else 1.0)
	if grace():
		return Tuning.CLOSE_TOUCH
	if p.holding and not wits.noses(p) and not (state == S.CHASE and p == prey and unseen < 0.8):
		# Nothing stirs: it has to brush against them. In a leap, or going round them, it hardly can
		return (Tuning.CLOSE_HELD if state == S.INVESTIGATE or leap < 0.0 and not _aside(p) else Tuning.CLOSE_ASIDE) / game.rules.echo
	var keen := _now(Tuning.RAGE_ECHO) if rage > 0.0 else 1.0
	if state == S.CHASE:
		return keen * _now(Tuning.ECHO_CHASE_CROUCHED if p.crouching else Tuning.ECHO_CHASE)
	var reach := keen * lerpf(_now(Tuning.ECHO_CALM), _now(Tuning.ECHO_ANGRY), aggression)
	if p.crouching:
		reach *= Tuning.ECHO_CROUCHED
	if _stood.has(p) and p.global_position.distance_to(_stood[p]) < 0.15:
		reach *= Tuning.ECHO_STILL
	if wits.nosing: # its face is to the floor
		reach *= Tuning.CORNERS_ECHO
	return reach

func _clear_to(p: Player) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.3, p.cam.global_position, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## It finds people when it clicks. Between clicks it only notices what it can touch.
func _sense(dt: float) -> Player:
	if passive or tired > 0.0:
		return null
	if burrow.on():
		return burrow.sense(dt)
	click_wait -= dt
	click_heard -= dt
	if click_wait <= 0.0:
		var angry := state in [S.CHASE, S.RAMPAGE]
		click_wait = Tuning.CLICK_CHASE if angry else lerpf(_now(Tuning.CLICK_CALM), _now(Tuning.CLICK_ANGRY), aggression) * randf_range(0.8, 1.2)
		var found := look()
		for p in game.living():
			_stood[p] = p.global_position
		if state == S.CHASE:
			click_heard = minf(click_heard, Tuning.CLICK_HEARD_CHASE.y)
		if state not in [S.STALK, S.LISTEN, S.FLANK] and not wits.lurking() and click_heard <= 0.0:
			var gap := Tuning.CLICK_HEARD_CHASE if angry else Tuning.CLICK_HEARD
			click_heard = randf_range(gap.x, gap.y)
			game.world_sound("click" if angry else "clicks", mouth_pos(), -5.0 if angry else -14.0, 16.0 if angry else 9.0, randf_range(0.88, 1.12))
		return found
	for p in game.living():
		if p.safe > 0.0 or game.unnoticed(p) or game.held(p):
			continue
		if global_position.distance_to(p.global_position) < (minf(Tuning.CLOSE_TOUCH, echo_reach(p) * game.rules.echo) if p.holding else Tuning.CLOSE_TOUCH) and _clear_to(p) and _fair(p):
			return p
	return null

# --- It is always heard before it finds anybody, and leaves them room to breathe ---

## The living it may know about.
func _quarry() -> Array:
	return game.living().filter(func(p: Player) -> bool: return p.safe <= 0.0 and not game.unnoticed(p))

## Close by, its weight and its breath give it away. Stalking, only at the last moment.
func _tell(dt: float) -> void:
	_tell_wait -= dt
	_look_wait -= dt
	for p: Player in _told.keys():
		_told[p][0] += dt
		_told[p][1] += dt
		if _told[p][1] > Tuning.TELL_FORGET or not is_instance_valid(p):
			_told.erase(p)
	if _look_wait > 0.0:
		return
	_look_wait = 0.15
	nearest = INF
	for p: Player in _quarry():
		var by := burrow.between(global_position, p.global_position)
		nearest = minf(nearest, by)
		if passive or grace() or tired > 0.0:
			continue
		if burrow.on() or Crawlways.inside(p.global_position): # only one of them in the tunnels: nothing to hear, but for a lid
			if burrow.heard_by(p):
				_give_away(p)
			continue
		if state == S.STALK or state == S.FLANK or wits.lurking():
			if _told.has(p):
				_told[p][1] = 0.0
			elif by <= Tuning.TELL_STALK + 2.0 and global_position.distance_to(p.global_position) <= Tuning.TELL_STALK:
				_give_away(p)
		elif by <= maxf(Tuning.TELL_RANGE, body.pace * Tuning.TELL_AHEAD):
			_give_away(p)

func _give_away(p: Player) -> void:
	if not _told.has(p):
		_told[p] = [0.0, 0.0]
		_tell_wait = minf(_tell_wait, 0.0)
	_told[p][1] = 0.0
	if _tell_wait > 0.0 or state in [S.CHASE, S.RAMPAGE, S.SMASH, S.HAVOC, S.STUN] or game.escaping or burrow.on():
		return # loud enough as it is
	_tell_wait = randf_range(Tuning.TELL_EVERY.x, Tuning.TELL_EVERY.y)
	if state == S.STALK:
		_tell_wait = 99.0
		timer = minf(timer, Tuning.STALK_TOLD)
		game.world_sound("poise", mouth_pos(), 0.0, 22.0, randf_range(0.95, 1.05))
	elif state == S.FLANK or wits.lurking():
		_tell_wait = 99.0
		game.world_sound("click" if state == S.FLANK else "poise", mouth_pos(), 0.0, 26.0, randf_range(0.9, 1.0))
	else:
		game.world_sound("near%d" % randi_range(1, 3), mouth_pos(), 0.0, 30.0, randf_range(0.9, 1.08))

## Nobody is found before they have heard it, and had a moment to do something about it.
func _fair(p: Player) -> bool:
	if game.escaping and game.tutorial or (state == S.CHASE and p == prey) or fac.dead_air(p.global_position) or fac.dead_air(global_position):
		return true
	if not _told.has(p):
		_give_away(p)
	return _told[p][0] >= (Tuning.ESCAPE_REACT if game.escaping else Tuning.TELL_REACT)

## Having given itself away, a stalker stops dead for a moment.
func _poised() -> bool:
	return _told.values().any(func(t: Array) -> bool: return t[0] < Tuning.STALK_POISE)

## It goes past somebody by the wall without rubbing against them, and never knows why.
## Whoever stands in the middle is another matter, and so is where a noise came from.
func _skirt(way: Vector3, dt: float) -> void:
	if way.length_squared() < 0.0001 or state == S.CHASE or game.escaping:
		return
	way = way.normalized()
	for p in game.living():
		if not p.holding or Crawlways.inside(p.global_position):
			continue
		var off := (global_position - p.global_position) * Vector3(1, 0, 1)
		if state != S.INVESTIGATE and off.length() < 1.5 and _aside(p): # round them, through the middle
			var middle := (fac.cell_pos(fac.cell_of(p.global_position)) - p.global_position) * Vector3(1, 0, 1)
			global_position += middle.normalized() * 1.1 * dt
			continue
		var beside := off.slide(way)
		if off.length() > 3.0 or beside.length() < 0.6 or beside.length() > 1.6:
			continue
		var c := fac.cell_pos(fac.cell_of(global_position))
		var side := beside.normalized()
		if (global_position - c).dot(side) < 0.45: # the middle of the hall, more or less: see move_to
			global_position += side * 1.2 * dt

## Well off the middle of wherever they are.
func _aside(p: Player) -> bool:
	return ((fac.cell_pos(fac.cell_of(p.global_position)) - p.global_position) * Vector3(1, 0, 1)).length() > 0.9

func _in_hiding(c: Vector2i) -> bool:
	return game.living().any(func(p: Player) -> bool: return p.holding and not Crawlways.inside(p.global_position) and fac.cell_of(p.global_position) == c)

## Somebody it has not found holds their breath a few steps away.
func _held_near() -> bool:
	return game.living().any(func(p: Player) -> bool: return p.holding and global_position.distance_to(p.global_position) < 8.0)

## Luck evened out. Pressed hard, people get a while without it. Left alone for long,
## they get a visit, or something like it: it comes their way, not to them.
func _pace(dt: float) -> void:
	leaving = maxf(0.0, leaving - dt)
	fed = maxf(0.0, fed - dt)
	if grace(): # a long wait already, to whoever is playing
		quiet_for += dt
	if passive or grace() or game.tutorial or game.escaping or _quarry().is_empty():
		return
	if state == S.CHASE:
		pressure += dt / Tuning.PRESSURE_CHASE
		_passing = false
	elif nearest <= Tuning.PRESSURE_RANGE:
		pressure += dt / Tuning.PRESSURE_NEAR
	else:
		pressure -= dt / Tuning.PRESSURE_FALL
	pressure = clampf(pressure, 0.0, 1.0)
	var before := drifting()
	quiet_for = 0.0 if nearest <= Tuning.PRESSURE_RANGE else quiet_for + dt
	if drifting() and not before and state == S.WANDER and leap < 0.0:
		_new_wander() # whatever it had in mind can wait
	var free := state in IDLE or state in [S.SEARCH, S.STALK]
	if nearest <= 8.0 and state != S.CHASE:
		_passing = true
	elif _passing and nearest > Tuning.PRESSURE_RANGE and state in IDLE:
		_passing = false
		_keep_away(Tuning.PASSED_BY)
	if pressure >= Tuning.PRESSURE_HIGH and leaving <= 0.0 and free and leap < 0.0:
		pressure = 0.4
		_keep_away(game.rules.away)

## It takes itself off. A noise still brings it back.
func _keep_away(secs: float) -> void:
	leaving = maxf(leaving, secs)
	inkling = Vector3.INF
	sweep.clear()
	if state != S.WANDER or _people_by(target) < Tuning.AWAY_FROM:
		state = S.WANDER
		_new_wander()

## Practice: whoever it had walks away from it, and it carries on somewhere well away from
## them. At home, unless that is where they are.
func let_go() -> void:
	var them: Player = game.players.get(game.spared)
	game.spared = 0
	global_position = fac.cell_pos(fac.lair)
	if them and burrow.between(global_position, them.global_position) < Tuning.WAKE_DISTANCE:
		global_position = _far_off()
	net_pos = global_position
	leap = -1.0
	warning = 0.0
	prey = null
	trail.clear()
	burrow.settle()
	burrow.rest = maxf(burrow.rest, 10.0) # not straight back down, if this is by a hatch
	burrow.hunt_rest = maxf(burrow.hunt_rest, 10.0)
	target = global_position
	timer = 0.0
	state = S.SEARCH if game.escaping else S.WANDER
	if stun_next:
		stun_next = false
		stun(Tuning.ESCAPE_STUN)
	elif docile > 0.0:
		_go_docile()

## It has killed somebody, and others are still about. It leaves the body to them, with a
## growl, and for `body` seconds (see Levels) it stays well away from there.
func _leave_body() -> void:
	fed = game.rules.body
	tired = clampf(fed * 0.2, 3.0, 12.0) # whoever stood next to them gets a start
	leaving = maxf(leaving, fed)
	quiet_for = 0.0
	pressure = 0.0
	aggression = 0.0
	rage = 0.0
	inkling = Vector3.INF
	sweep.clear()
	wits.drop()
	stalk_rest = maxf(stalk_rest, fed)
	state = S.WANDER
	_new_wander()
	trot = true
	game.world_sound("growl", mouth_pos(), 0.0, 32.0, 0.8)

func drifting() -> bool:
	return quiet_for > game.rules.quiet and leaving <= 0.0

## Metres of corridor from somewhere to the nearest survivor.
func _people_by(at: Vector3) -> float:
	var best := INF
	for p: Player in _quarry():
		best = minf(best, burrow.between(at, p.global_position))
	return minf(best, burrow.between(at, fed_at)) if fed > 0.0 else best

func mouth_pos() -> Vector3:
	return body.mouth()

## Its voice carries a long way, so it is saved for when something has happened.
func _screech(db: float, dist: float, pitch := 1.0, always := false) -> void:
	if voice_rest > 0.0 and not always:
		return
	voice_rest = Tuning.SCREECH_REST
	game.world_sound("screech", global_position, db, dist, pitch)

# --- Stunned ---

## Host only. Every lamp and speaker going off at once is more than it can stand.
func stun(time: float) -> void:
	if state == S.KILL or docile > 0.0: # too cold to notice
		return
	state = S.STUN
	timer = time
	woken = true
	warning = 0.0
	tired = 0.0
	leap = -1.0
	speaker = null
	lost_speakers = {}
	scanned = 0.0
	_screech(4.0, 60.0, 1.25, true)

## Then it is furious, and has forgotten what it was doing.
func _come_round() -> void:
	leap_wait = 1.0
	if game.escaping: # it has one thing on its mind, and you cannot outrun a rage
		rage = 0.0
		aggression = 1.0
		state = S.SEARCH
		timer = 0.0
	else:
		_enrage()
		state = S.WANDER
		_new_wander()
	_screech(8.0, 90.0, 0.75, true)

## It never calms below this. The sprinklers keep it on edge for as long as they run.
func calmest() -> float:
	var least := threat() * Tuning.MENACE_AGGRESSION
	return maxf(least, Tuning.RAIN_AGGRESSION) if game.raining and not game.escaping else least

func _enrage() -> void:
	rage = _now(Tuning.RAGE_TIME)
	aggression = _now(Tuning.ANGER_TOP)

# --- Docile ---

var docile := 0.0 ## seconds left of being too cold to care about anybody

## Host only. The burst in the coolant bay chills it to the bone: it neither hears,
## hunts nor kills until this has worn off. Only the escape ends it early.
func chill(time: float) -> void:
	if game.escaping:
		return
	docile = time
	if state != S.KILL: # it finishes that first
		_go_docile()

func _go_docile() -> void:
	state = S.DOCILE
	timer = Tuning.DOCILE_CURL.y
	target = global_position
	leap = -1.0
	warning = 0.0
	rage = 0.0
	aggression = 0.0
	speaker = null
	lost_speakers = {}
	scanned = 0.0
	prey = null
	game.world_sound("shiver", global_position, 2.0, 30.0, 1.0)

## It lies curled up and shakes, and now and then drags itself somewhere else.
func _be_docile(dt: float) -> void:
	var before := docile
	docile -= dt
	timer -= dt
	if docile < Tuning.DOCILE_WAKE:
		if before >= Tuning.DOCILE_WAKE:
			game.world_sound("thaw", global_position, 4.0, 45.0, 1.0)
		body.wants_up = docile < Tuning.DOCILE_WAKE * 0.35
	elif timer <= 0.0:
		if move_to(target, Tuning.DOCILE_SPEED, dt):
			timer = randf_range(Tuning.DOCILE_CURL.x, Tuning.DOCILE_CURL.y)
			target = fac.cell_pos(fac.random_cell_near(fac.cell_of(global_position), 1))
	if docile > 0.0:
		return
	docile = 0.0
	body.wants_up = false
	tired = Tuning.DOCILE_TIRED # long enough to get out of its way
	voice_rest = 0.0
	_screech(4.0, 60.0, 0.8)
	state = S.WANDER
	_new_wander()

# --- The tracker in its collar ---

## Everyone calls this: the collar blares wherever the entity goes. The last time,
## it tears the thing off afterwards.
func sound_tracker(last: bool) -> void:
	if not body.collar.visible:
		return
	blaring = Tuning.TRACKER_TIME
	tear_off = last
	if blare == null and ResourceLoader.exists("res://audio/tracker.wav"):
		blare = Sfx.loop_at("tracker", body.collar, 6.0, 80.0)
	if blare:
		blare.play()
	if not multiplayer.is_server() or docile > 0.0:
		return
	woken = true
	tired = 0.0
	_enrage()
	if state == S.STALK:
		_end_stalk()

func _run_tracker(dt: float) -> void:
	if blaring <= 0.0:
		return
	blaring -= dt
	if blaring > 0.0:
		return
	if blare:
		blare.stop()
	if tear_off:
		Sfx.play_at("smash", game.world, body.collar.global_position, 0.0, 45.0, 1.15)
		body.collar.visible = false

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
		if timer <= 0.0 and game.spared != 0:
			let_go()
		elif timer <= 0.0:
			state = S.SEARCH
			target = global_position
			timer = Tuning.ESCAPE_SEARCH if game.escaping else 6.0
			if stun_next:
				stun_next = false
				stun(Tuning.ESCAPE_STUN)
			elif docile > 0.0:
				_go_docile()
			elif game.co_op() and not game.escaping and not game.tutorial and not passive and game.rules.body > 0.0 and not game.living().is_empty():
				_leave_body()
		return
	clock += dt
	burrow.settle()
	burrow.since += dt
	burrow.rest -= dt
	burrow.hunt_rest -= dt
	var in_cell := fac.cell_of(global_position)
	if in_cell != _last_cell and not burrow.on():
		_last_cell = in_cell
		trod[in_cell] = clock
	if state == S.DOCILE:
		body.wants_up = false
		if burrow.on(): # it drags itself out first
			burrow.run(dt)
			docile = maxf(docile, Tuning.DOCILE_WAKE)
		else:
			_be_docile(dt)
		_choose_surface(dt)
		_animate(dt)
		return
	if state == S.STUN:
		timer -= dt
		if burrow.on():
			burrow.run(dt)
		else:
			rotation.y += sin(timer * 5.0) * dt * 1.6
		_choose_surface(dt)
		_animate(dt)
		if timer <= 0.0:
			_come_round()
		return
	voice_rest -= dt
	leap_wait -= dt
	rage = maxf(0.0, rage - dt)
	if leap < 0.0: # it lands first
		warning -= dt
	tired -= dt
	wits.run(dt)
	_tell(dt)
	_pace(dt)
	calm_for += dt
	_inkling_wait -= dt
	if _inkling_wait <= 0.0:
		_think_where()
	aggression = maxf(aggression, _now(Tuning.ANGER_TOP)) if rage > 0.0 else maxf(calmest(), aggression - dt / _now(Tuning.ENTITY_CALM_TIME))
	scanned = maxf(0.0, scanned - dt * Tuning.SCAN_FADE)
	stalk_rest -= dt
	timer -= dt
	var idle := dt * _now(Tuning.HABITS)
	sniff_wait -= idle
	drag_wait -= idle
	hang_wait -= idle
	chew_wait -= dt
	frenzy_wait -= dt
	body.wants_up = state == S.SMASH or (warning > 0.4 and (state == S.CHASE or game.escaping and state == S.INVESTIGATE))
	var seen := _sense(dt)
	if seen:
		prey = seen
		last_seen = seen.global_position
		unseen = 0.0
		if state != S.CHASE:
			state = S.CHASE
			chasing = 0.0
			speaker = null
			aggression = maxf(aggression, _now(Tuning.ANGER_TOP))
			_warn()
			leap_wait = minf(leap_wait, randf_range(0.3, 2.5))
		var flying := leap >= Tuning.LEAP_WIND
		if warning <= 0.0 and not _recovering() and global_position.distance_to(last_seen) < (Tuning.LEAP_HIT if flying else Tuning.KILL_RANGE):
			state = S.KILL
			leap = -1.0
			timer = Tuning.KILL_TIME
			body.kill = 0.0
			fed_at = seen.global_position
			game.catch_player(seen)
			return
	elif state != S.CHASE:
		if game.escaping:
			if state not in [S.HAVOC, S.FRENZY, S.INVESTIGATE] and timer <= 0.0:
				_next_room()
		else:
			_check_speakers()

	if burrow.on():
		body.wants_up = false
		burrow.run(dt)
		_animate(dt)
		return
	if leap >= 0.0:
		_run_leap(dt)
		_choose_surface(dt)
		_animate(dt)
		return
	match state:
		S.WANDER:
			if stalk_rest <= 0.0 and _start_stalk():
				pass
			elif _roam(_now(Tuning.ENTITY_FAST if rage > 0.0 else Tuning.ENTITY_WANDER_SPEED) * ((Tuning.PATROL_TROT * game.rules.pace if game.rules.rounds else Tuning.ROAM_TROT_SPEED) if trot and rage <= 0.0 else 1.0), dt):
				if not wits.arrived():
					_arrive()
			elif not _busy() and wits.plan == Wits.Plan.NONE:
				_fancy()
		S.LISTEN:
			if timer <= 0.0:
				state = S.WANDER
		S.TRACK:
			wits.follow(dt)
		S.FLANK:
			wits.flank(dt)
		S.SNIFF:
			if _held_near():
				timer -= dt * game.rules.bored # it finds nothing of interest here
			if timer <= 0.0:
				state = S.WANDER
				if plan == S.WANDER and randf() < Tuning.SNIFF_TURN:
					_new_wander() # it thinks better of it
		S.DRAG:
			var there := _roam(Tuning.DRAG_SPEED, dt)
			if there or timer <= 0.0 or not _scrape_side():
				state = S.WANDER
		S.HANG:
			if timer <= 0.0 or surface != 1:
				state = S.WANDER
				surface_time = 0.0 # and it drops
		S.CHEW:
			_chew(dt)
		S.FRENZY: # between leaps only at the start, and at the end, when it stops dead
			if game.escaping and timer <= Tuning.FRENZY_STILL:
				_next_room() # no lying still now
			elif timer <= 0.0:
				state = S.WANDER
				_new_wander()
			elif timer > Tuning.FRENZY_STILL:
				_hop()
		S.INVESTIGATE:
			if game.escaping and not game.tutorial:
				_chase_noise(dt)
			elif move_to(target, lerpf(_now(Tuning.ENTITY_SLOW), _now(Tuning.ENTITY_FAST), aggression), dt):
				_start_search()
		S.SEARCH:
			if _held_near():
				timer -= dt * game.rules.bored
			if timer <= 0.0:
				if not wits.search_over():
					state = S.WANDER
					_new_wander()
			elif move_to(target, lerpf(_now(Tuning.ENTITY_SLOW), _now(Tuning.ENTITY_SEARCH_FAST), aggression), dt):
				var next := fac.random_cell_near(fac.cell_of(global_position), 1)
				target = global_position if _in_hiding(next) else fac.cell_pos(next)
		S.STALK:
			# Creep close, then stand in the dark and wait.
			if _held_near():
				timer -= dt * game.rules.bored
			if not _poised() and move_to(target, Tuning.STALK_SPEED, dt) and wits.arrived():
				pass
			if timer <= 0.0:
				_end_stalk()
		S.CHASE:
			calm_for = 0.0
			unseen += dt
			if warning > 0.0: # rearing up at them
				if prey in game.living():
					last_seen = prey.global_position
					var to := last_seen - global_position
					rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, dt * 8.0))
				_choose_surface(dt)
				_animate(dt)
				return
			chasing += dt
			# For a moment after losing sight it still knows which way you went.
			if unseen < 0.8 and prey in game.living():
				last_seen = prey.global_position
			if Crawlways.inside(last_seen): # down a hatch, under its nose
				state = S.INVESTIGATE
				target = burrow.noted(last_seen, true)
				_animate(dt)
				return
			var there := move_to(last_seen, chase_speed(), dt)
			_try_pounce()
			if chasing > _now(Tuning.CHASE_LIMIT) and not game.escaping:
				_give_up()
			elif unseen > _now(Tuning.LOSE_SIGHT_TIME) or (there and unseen > 1.0):
				if game.escaping:
					_next_room()
				else:
					wits.lost(prey if is_instance_valid(prey) else null)
					if not wits.feint() and not wits.go_round(last_seen):
						_start_search()
			else:
				wits.cut_off()
		S.LURED:
			if move_to(fac.cell_pos(fac.cell_of(speaker.global_position)), Tuning.ENTITY_RAMPAGE_SPEED, dt):
				state = S.SMASH
				timer = 3.0
		S.RAMPAGE:
			_smash_nearby_panels()
			if move_to(target, Tuning.ENTITY_RAMPAGE_SPEED, dt):
				target = fac.cell_pos(fac.random_cell())
				game.world_sound(_wreckage(), global_position, 2.0, 45.0, randf_range(0.8, 1.05))
		S.SMASH:
			rotation.y += sin(timer * 23.0) * dt * 14.0
			if timer <= 0.0:
				_smash_nearby_panels()
				game.entity_broke_speaker(speaker.index)
				speaker = null
				_start_search()
		S.HAVOC:
			if move_to(target, Tuning.ENTITY_ESCAPE, dt):
				_wreck_room()
	if leap_wait <= 0.0 and leap < 0.0 and state in [S.WANDER, S.INVESTIGATE, S.LURED, S.RAMPAGE, S.HAVOC]:
		leap_wait = 1.0 # no room here: try again in a moment
		_leap_along(surface)
	_choose_surface(dt)
	_animate(dt)

# --- Roaming ---

## Follow the way it picked. True once it is there, or has to turn back.
func _roam(speed: float, dt: float) -> bool:
	if burrow.detour(target, speed, dt):
		return false
	var i := trail.find(fac.cell_of(global_position)) if trail_to == target else -1
	if i < 0 or i + 1 >= trail.size():
		return _walk_to(target, speed, dt)
	if _walk_to(fac.cell_pos(trail[i + 1]), speed, dt):
		trail.clear()
		return true
	# If it leaps, then as far as this goes straight on
	var on := i + 1
	while on + 1 < trail.size() and trail[on + 1] - trail[on] == trail[i + 1] - trail[i]:
		on += 1
	heading = fac.cell_pos(trail[on])
	return false

## Its own map, on which each way seems longer or shorter than it is: at a whim, and
## longer if it has just been there. So it seldom goes the same way twice.
func _fancy_map() -> void:
	if _maze == null:
		_maze = AStar2D.new()
		for c in fac.cells:
			_maze.add_point(fac.cid(c), c)
		for c in fac.cells:
			for n in fac.ways(c):
				_maze.connect_points(fac.cid(c), fac.cid(n))
	for c in fac.cells:
		_maze.set_point_weight_scale(fac.cid(c), 1.0 + randf() * Tuning.ROAM_WHIM + Tuning.ROAM_STALE * (1.0 - _stale(c)) + (8.0 if _in_hiding(c) or fed > 0.0 and by_body(c) else 0.0))

## Close to whoever it has just left.
func by_body(c: Vector2i) -> bool:
	return fac.cell_pos(c).distance_to(fed_at) < Facility.CELL * 4.5

## The way there on that map. Empty if a blast door is shut across it.
func _way_to(p: Vector3) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var a := fac.cid(fac.cell_of(global_position))
	var b := fac.cid(fac.cell_of(p))
	if not _maze.has_point(a) or not _maze.has_point(b):
		return out
	for at in _maze.get_point_path(a, b):
		var c := Vector2i(at)
		if not out.is_empty() and fac.blast_door_at(out.back(), c):
			return []
		out.append(c)
	return out

## 0 where it has just been, 1 where it has not been for a long time.
func _stale(c: Vector2i) -> float:
	return clampf((clock - float(trod.get(c, -1e6))) / Tuning.ROAM_MEMORY, 0.0, 1.0)

## Of a few places, the one with the most on the way that it has left alone lately.
func _somewhere() -> Vector3:
	var best := fac.cell_pos(fac.random_cell())
	var best_worth := -1.0
	for i in Tuning.ROAM_CHOICES:
		var p := fac.cell_pos(fac.random_cell())
		var way := _way_to(p)
		var worth := 0.0
		for c in way:
			worth += _stale(c)
		worth *= randf_range(0.7, 1.0) / (way.size() + 2.0)
		if worth > best_worth:
			best = p
			best_worth = worth
	return best

## No time for habits.
func _busy() -> bool:
	return passive or game.tutorial or game.escaping or rage > 0.0 or tired > 0.0 or leap >= 0.0 or grace()

## It has got where it was wandering to.
func _arrive() -> void:
	var here := fac.cell_of(global_position)
	if plan == S.SEARCH and not _nosed and surface == 0 and not _busy():
		_nosed = true # a good sniff in every corner; the next time round it moves on
		state = S.SNIFF
		timer = randf_range(Tuning.PATROL_SNIFF.x, Tuning.PATROL_SNIFF.y)
		return
	if not _busy():
		if plan == S.CHEW and not game.frozen and Vector2(global_position.x - vat.x, global_position.z - vat.z).length() < Facility.CELL:
			state = S.CHEW
			timer = randf_range(Tuning.CHEW_TIME.x, Tuning.CHEW_TIME.y)
			return
		if plan == S.FRENZY and arena and arena.rect.has_point(here):
			state = S.FRENZY
			timer = Tuning.FRENZY_STILL + randf_range(Tuning.FRENZY_TIME.x, Tuning.FRENZY_TIME.y)
			return
	_new_wander()

## Now and then something along the way takes its fancy.
func _fancy() -> void:
	if nearest <= Tuning.TELL_RANGE and not drifting() and surface == 1:
		return # it does not settle down right over somebody
	if surface == 0 and wits.may_listen():
		wits.listen()
		return
	if surface == 1 and hang_wait <= 0.0:
		hang_wait = randf_range(Tuning.HANG_REST.x, Tuning.HANG_REST.y)
		state = S.HANG
		timer = randf_range(Tuning.HANG_TIME.x, Tuning.HANG_TIME.y)
	elif surface == 0 and drag_wait <= 0.0 and body.up < 0.05 and maxi(_wall_run(2), _wall_run(3)) >= 3:
		drag_wait = randf_range(Tuning.DRAG_REST.x, Tuning.DRAG_REST.y)
		state = S.DRAG
		timer = randf_range(Tuning.DRAG_TIME.x, Tuning.DRAG_TIME.y)
	elif surface == 0 and sniff_wait <= 0.0:
		# At a doorway or where halls meet, in the middle of the cell
		var c := fac.cell_of(global_position)
		if global_position.distance_to(fac.cell_pos(c)) > 0.6:
			return
		var ways := fac.ways(c)
		if ways.size() == 2 and not ways.any(func(n: Vector2i) -> bool: return fac.is_door(c, n)):
			return
		sniff_wait = randf_range(Tuning.SNIFF_REST.x, Tuning.SNIFF_REST.y)
		state = S.SNIFF
		timer = randf_range(Tuning.SNIFF_TIME.x, Tuning.SNIFF_TIME.y)

## Somewhere to go for one of its habits, if it is time for one.
func _plan_habit() -> bool:
	if _busy():
		return false
	if chew_wait <= 0.0 and not game.frozen:
		chew_wait = randf_range(Tuning.CHEW_REST.x, Tuning.CHEW_REST.y)
		var vats := _vats()
		if not vats.is_empty():
			vat = vats.pick_random()
			plan = S.CHEW
			# The cell on the near side of it
			var best := INF
			for x: float in [-1.0, 1.0]:
				for z: float in [-1.0, 1.0]:
					var p := vat + Vector3(x, 0, z) * Facility.CELL / 2
					var d := fac.path_distance(global_position, p)
					if d < best:
						best = d
						target = p
			return true
	if frenzy_wait <= 0.0:
		frenzy_wait = randf_range(Tuning.FRENZY_REST.x, Tuning.FRENZY_REST.y)
		var rooms := fac.rooms.filter(_fit_to_wreck)
		rooms.shuffle()
		if not rooms.is_empty():
			arena = rooms[0]
			plan = S.FRENZY
			target = fac.cell_pos(arena.rect.position + arena.rect.size / 2)
			return true
	return false

## The places where the vessels in the coolant bay stand: on the corners between cells.
func _vats() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for room in fac.rooms:
		if room.kind == Facility.Kind.COOLANT:
			for x in range(1, room.rect.size.x):
				for y in range(1, room.rect.size.y):
					var o := room.rect.position + Vector2i(x, y)
					out.append(Vector3(o.x, 0, o.y) * Facility.CELL)
	return out

# --- Chewing on a vat ---

## Sidle up to the vat from the nearest long side, and gnaw at it.
func _chew(dt: float) -> void:
	if timer <= 0.0 or game.frozen:
		state = S.WANDER
		_new_wander()
		return
	var side := signf(global_position.z - vat.z)
	var from := vat + Vector3(clampf(global_position.x - vat.x, -0.25, 0.25), 1.0, side * 3.0)
	var q := PhysicsRayQueryParameters3D.create(from, from - Vector3(0, 0, side * 3.0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	var stand := Vector3(from.x, 0, (hit.position.z if hit else vat.z + side * 0.6) + side * Tuning.CHEW_REACH)
	var to := (stand - global_position).slide(Vector3.UP)
	var face := vat - global_position if to.length() < 0.5 else to
	rotation.y = lerp_angle(rotation.y, atan2(-face.x if to.length() >= 0.5 else 0.0, -face.z), minf(1.0, dt * 6.0))
	global_position += to.limit_length(Tuning.CHEW_WALK * dt)
	if to.length() > 0.1:
		timer += dt # not there yet
		return
	chewed += dt
	if chewed >= Tuning.CHEW_LIMIT:
		chewed = 0.0
		state = S.WANDER
		_new_wander()
		game.burst_coolant()

## Everyone does this for themselves: torn metal where its teeth have been.
func _bite_mark() -> void:
	var ahead := -global_transform.basis.z
	var from := global_position + Vector3.UP * randf_range(0.7, 1.3) + global_transform.basis.x * randf_range(-0.45, 0.45)
	var q := PhysicsRayQueryParameters3D.create(from, from + ahead * 2.2, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit and _bites < Tuning.CHEW_MARKS:
		_bites += 1
		Heavy.bite(game.world, hit.position, hit.normal)

# --- Going berserk in a room ---

## Nobody in it, and space enough.
func _fit_to_wreck(room: Facility.Room) -> bool:
	return not game.living().any(func(p: Player) -> bool: return not Crawlways.inside(p.global_position) and room.rect.has_point(fac.cell_of(p.global_position))) and _has_space(room)

func _has_space(room: Facility.Room) -> bool:
	if room.rect.get_area() < 4 or fac.dead_air(fac.cell_pos(room.rect.position)):
		return false
	var open := 0
	for x in range(room.rect.position.x, room.rect.end.x):
		for y in range(room.rect.position.y, room.rect.end.y):
			var c := Vector2i(x, y)
			for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				if room.rect.has_point(c + d) and _leapable(c, c + d):
					open += 1
	return open >= room.rect.get_area()

var _wrecked: Array[Facility.Room] = [] ## during the escape, the latest last
var _haunt: Array[Facility.Room] = [] ## the rooms it wrecks then, nearest to the way out first

## The last stretch before the way out. It has no business there but to get somebody.
func _doorstep(c: Vector2i) -> bool:
	return c.x == fac.exit_cell.x and c.y > fac.exit_cell.y - Tuning.DOORSTEP

## The rooms around the way out, by corridor: always several, however far off they are.
## Not the echo test chamber, where it is deaf, nor a room right by the exit.
func haunts() -> Array[Facility.Room]:
	if not _haunt.is_empty():
		return _haunt
	var far := {}
	for i in fac.rooms.size():
		var to := fac.cell_pos(_middle(i))
		var way := fac.path_cells(fac.cell_pos(fac.exit_cell), to)
		var outside := Vector2i(-1, -1)
		for c in way:
			if fac.room_of[Vector2i(c)] != i:
				outside = Vector2i(c)
		if not way.is_empty() and not fac.dead_air(to) and not _doorstep(outside):
			far[fac.rooms[i]] = (way.size() - 1) * Facility.CELL
	for room: Facility.Room in far:
		_haunt.append(room)
	_haunt.sort_custom(func(a: Facility.Room, b: Facility.Room) -> bool: return far[a] < far[b])
	_haunt = _haunt.slice(0, Tuning.HAUNT_ROOMS)
	return _haunt

## The way out is open: on to another of the rooms around it, a near one more often than
## not, and not one it has just been in.
func _next_room() -> void:
	state = S.HAVOC
	timer = 0.0
	leap = -1.0
	while _wrecked.size() > haunts().size() / 2:
		_wrecked.pop_front()
	var best := INF
	arena = null
	for room in haunts():
		if room in _wrecked or room.rect.has_point(fac.cell_of(global_position)):
			continue
		var to := fac.cell_pos(_middle(fac.rooms.find(room)))
		var d := fac.path_distance(global_position, to) * randf_range(0.4, 1.6)
		if d < best:
			best = d
			arena = room
			target = to
	if arena:
		_wrecked.append(arena)
	else:
		target = fac.cell_pos(fac.random_cell())

## In the room it picked: tear it apart, if it is big enough, or else just run through.
func _wreck_room() -> void:
	if arena and arena.rect.has_point(fac.cell_of(global_position)) and _has_space(arena):
		state = S.FRENZY
		timer = Tuning.FRENZY_STILL + randf_range(Tuning.HAVOC_TIME.x, Tuning.HAVOC_TIME.y)
		if randf() < 0.4:
			_screech(5.0, 60.0, randf_range(0.9, 1.1))
		return
	game.world_sound(_wreckage(), global_position, 4.0, 65.0, randf_range(0.85, 1.1))
	_next_room()

var _last_wreck := 0

## Something heavy that will not stand up again; never the same twice running.
func _wreckage() -> String:
	_last_wreck = (_last_wreck + randi_range(1, WRECKS - 1)) % WRECKS
	return "wreck%d" % (_last_wreck + 1)

## The next leap of many: another way, and onto something else than last time.
func _hop() -> void:
	var c := fac.cell_of(global_position)
	var last := timer <= Tuning.FRENZY_STILL + 0.6
	var best: Array[int] = [] # cells, surface
	var best_way := Vector2i.ZERO
	var best_worth := -INF
	for d: Vector2i in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		for n: int in [1, 2]:
			var to := c + d * n
			if not arena.rect.has_point(to) or not _leapable(to - d, to):
				break
			var onto: Array[int] = [0]
			if not last:
				if fac.has_ceiling(to):
					onto.append(1)
				if fac.climbable(to, Vector2i(-d.y, d.x)) > 0.0:
					onto.append(2)
				if fac.climbable(to, Vector2i(d.y, -d.x)) > 0.0:
					onto.append(3)
			for on in onto:
				var worth := randf() - (1.0 if on == surface else 0.0) - (0.4 if Vector3(d.x, 0, d.y).is_equal_approx(leap_way) else 0.0) + (0.25 if on >= 2 else 0.0)
				if worth > best_worth:
					best_worth = worth
					best = [n, on]
					best_way = d
	if best.is_empty():
		timer = minf(timer, Tuning.FRENZY_STILL)
		leap = -1.0
		return
	var way := Vector3(best_way.x, 0, best_way.y)
	_hunch(best_way, (fac.cell_pos(c + best_way * best[0]) - global_position).dot(way), best[1])
	leap = Tuning.LEAP_WIND * 0.6 # no time to gather itself

func _leap_rate() -> float:
	return Tuning.FRENZY_RATE if state in [S.FRENZY, S.HAVOC] else 1.0

## It rears up and lets you know. Everyone near hears it, even if it has only just
## screeched at somebody else.
func _warn() -> void:
	var secs: float = _now(Tuning.CHASE_WARNING) * game.rules.warning * (1.0 if calm_for > Tuning.CHASE_WARNED else 0.5)
	if game.escaping: # it may have reared up at a noise already
		secs = maxf(warning, maxf(secs, Tuning.ESCAPE_WARNING * 0.5 * game.rules.warning))
	warning = secs
	calm_for = 0.0
	if leap < Tuning.LEAP_WIND:
		leap = -1.0 # not in the air yet
	if voice_rest > 0.0:
		game.world_sound("growl", mouth_pos(), 4.0, 30.0, 1.2)
	_screech(6.0, 50.0)

## Tired of the chase: it leaves, and lets everybody be for a while.
func _give_up() -> void:
	tired = _now(Tuning.CHASE_TIRED) * game.rules.mercy
	aggression = 0.0
	state = S.WANDER
	plan = S.WANDER
	target = _far_off()
	game.world_sound("growl", mouth_pos(), -4.0, 22.0, 0.8)

## Somewhere well away from everybody, by corridor.
func _far_off() -> Vector3:
	var best := global_position
	var best_d := -1.0
	for i in 12:
		var p := fac.cell_pos(fac.random_cell())
		var d := INF
		for who in game.living():
			d = minf(d, burrow.between(p, who.global_position))
		if fed > 0.0:
			d = minf(d, burrow.between(p, fed_at))
		if d > best_d:
			best = p
			best_d = d
		if d > Tuning.GRACE_DISTANCE:
			break
	return best

## A blaring speaker overrides everything except a player in plain sight.
func _check_speakers() -> void:
	if fac.dead_air(global_position):
		return # it hears none of them from in here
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
		var d := burrow.between(global_position, s.global_position)
		if s.unbearable(): # no echo can hide it for this long, and nothing matters more
			if lost_speakers.erase(s):
				_screech(8.0, 80.0, 0.6, true)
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
			_screech(6.0, 60.0, 0.8)
	elif state in [S.LURED, S.SMASH, S.RAMPAGE]:
		speaker = null
		_start_search()

func _smash_nearby_panels() -> void:
	for p in fac.panels:
		if not p.dead and not p.lone and fac.cell_of(p.global_position) == fac.cell_of(global_position):
			game.world_sound("smash", p.global_position, 6.0, 60.0)
			game.entity_broke_panel(p.index)

func chase_speed() -> float:
	if game.escaping:
		return Tuning.ENTITY_ESCAPE
	return minf(_now(Tuning.ENTITY_CHASE_TOP), _now(Tuning.ENTITY_CHASE_SPEED) + chasing * _now(Tuning.ENTITY_CHASE_GAIN)) * game.rules.speed

## Go quiet and head for somewhere right beside a survivor.
func _start_stalk() -> bool:
	stalk_rest = 5.0 # nobody in range: try again soon
	var near := game.living().filter(func(p: Player) -> bool: return not game.unnoticed(p) and not Crawlways.inside(p.global_position) and fac.path_distance(global_position, p.global_position) < Tuning.STALK_RANGE)
	if near.is_empty() or rage > 0.0 or passive or tired > 0.0 or leaving > 0.0 or grace() or threat() < Tuning.THREAT_STALK:
		return false
	var p: Player = near.pick_random()
	target = _beside(p, 1)
	_told.clear() # from here on it is silent, and has to give itself away again
	state = S.STALK
	timer = Tuning.STALK_TIME
	stalk_rest = timer + _now(Tuning.STALK_REST) * randf_range(0.7, 1.3)
	return true

## Somewhere within so many cells of somebody, but not where they are. If they are in the
## tunnels: of where they would come out.
func _beside(p: Player, cells: int) -> Vector3:
	var at := fac.cell_of(burrow.ground(p.global_position))
	for i in 8:
		var c := fac.random_cell_near(at, cells)
		if c != at:
			return fac.cell_pos(c)
	return fac.cell_pos(at)

## They hear it go, if they have heard it come.
func _end_stalk() -> void:
	_tell_wait = 0.0
	state = S.WANDER
	if not _told.is_empty():
		leaving = maxf(leaving, Tuning.PASSED_BY)
	_new_wander()

## Beams on its skin. Glimpse it and it only stirs; keep it lit and it comes.
func feel_scan(from: Vector3, beams: int) -> void:
	if (state not in IDLE and state not in [S.INVESTIGATE, S.SEARCH, S.STALK]) or passive or tired > 0.0 or grace() or burrow.on():
		return
	var limit := _now(Tuning.SCAN_LIMIT)
	var before := scanned
	scanned += beams
	if scanned >= limit:
		scanned = 0.0
		aggression = maxf(aggression, _now(Tuning.ANGER_TOP))
		state = S.INVESTIGATE
		target = from
		_screech(4.0, 55.0, 0.85)
	elif before < limit / 2 and scanned >= limit / 2:
		game.world_sound("click", mouth_pos(), -10.0, 12.0, 0.7)

func _start_search() -> void:
	state = S.SEARCH
	timer = _now(Tuning.SEARCH_TIME) + _now(Tuning.SEARCH_TIME_ANGRY) * aggression
	target = global_position

func _new_wander() -> void:
	trail.clear()
	trot = not passive and not grace() and randf() < Tuning.ROAM_TROT
	if not passive and not grace():
		_fancy_map()
	_choose_target()
	if game.rules.rounds and not passive and not grace(): # it goes straight there, and wastes no time between places
		trot = fac.path_distance(global_position, target) > Facility.CELL * 2 and not wits.nosing
		if fed > 0.0: # by a way that does not lead past the body
			trail = _way_to(target)
			trail_to = target
	elif not passive and not grace():
		trail = _way_to(target) # if there is none, move_to knows a way round, or turns back
		trail_to = target

## Now and then it gets an inkling of which part of the building somebody is in: a place
## that may be several rooms off, and is out of date before long.
func _think_where() -> void:
	_inkling_wait = randf_range(Tuning.INKLING_EVERY.x, Tuning.INKLING_EVERY.y) / game.rules.scent
	inkling = Vector3.INF
	if leaving > 0.0:
		return
	var choices := game.living().filter(func(p: Player) -> bool: return not game.unnoticed(p))
	if game.rules.rounds and not passive and not grace() and not choices.is_empty():
		inkling = fac.cell_pos(fac.random_cell_near(fac.cell_of(burrow.ground(choices.pick_random().global_position)), roundi(Tuning.INKLING_ASTRAY / game.rules.scent)))

## How many metres further away a place seems for not being near there.
func _off_the_scent(c: Vector2i) -> float:
	return 0.0 if inkling == Vector3.INF else Tuning.INKLING_LEAN * fac.path_distance(inkling, fac.cell_pos(c))

## Hard only: off to search a room, or past a panel that is still up. Of both it likes
## the ones in the part of the building where it thinks somebody is.
func _patrol() -> bool:
	if not _at_panel and randf() < Tuning.PATROL_PANEL:
		var up := fac.panels.filter(func(p: Panel3D) -> bool: return not p.dead)
		var best := -1.0
		for p: Panel3D in up:
			var c := fac.cell_of(p.global_position)
			var worth := 1.0 + _stale(c) + randf() * 0.15 - minf(0.9, (fac.path_distance(global_position, fac.cell_pos(c)) + _off_the_scent(c)) / 300.0)
			if worth > best and c != fac.cell_of(global_position):
				best = worth
				target = fac.cell_pos(c)
		if best >= 0.0:
			_at_panel = true
			plan = S.SEARCH
			return true
	_at_panel = false
	# The room it has left alone the longest; of those it has never searched, one nearby
	var pick := -1
	var best := INF
	for i in fac.rooms.size():
		var c := _middle(i)
		var worth: float = searched.get(i, -1000.0) + fac.path_distance(global_position, fac.cell_pos(c)) * randf_range(0.7, 1.3) + _off_the_scent(c)
		if worth < best and fac.room_of[c] != fac.room_of.get(fac.cell_of(global_position), -1):
			best = worth
			pick = i
	if pick < 0:
		return false
	searched[pick] = clock
	sweep.assign(fac.cells.filter(func(c: Vector2i) -> bool: return fac.room_of[c] == pick))
	sweep.shuffle()
	sweep = sweep.slice(0, Tuning.PATROL_CORNERS)
	target = fac.cell_pos(sweep.pop_back())
	plan = S.SEARCH
	return true

## A cell of a room that can be stood on.
func _middle(room: int) -> Vector2i:
	var r := fac.rooms[room]
	return r.rect.position + r.rect.size / 2 if r.walk.is_empty() else r.walk[r.walk.size() / 2]

## Searching a room, it looks into another corner of it. Anything that has drawn it
## away in the meantime has made it forget about the rest.
func _go_through_room() -> bool:
	if sweep.is_empty():
		return false
	if fac.room_of.get(fac.cell_of(global_position), -1) != fac.room_of[sweep.back()]:
		sweep.clear()
		return false
	target = fac.cell_pos(sweep.pop_back())
	plan = S.SEARCH
	return true

func _choose_target() -> void:
	_pick_target()
	if leaving > 0.0 and not passive and _people_by(target) < Tuning.AWAY_FROM:
		plan = S.WANDER
		sweep.clear()
		target = _far_off()

func _pick_target() -> void:
	plan = S.WANDER
	_nosed = false
	if passive:
		target = global_position
		return
	if grace():
		target = _far_off()
		return
	if drifting() and not game.tutorial:
		var who := _quarry()
		if not who.is_empty():
			sweep.clear()
			trot = true
			target = _beside(who.pick_random(), Tuning.DRIFT_ASTRAY)
			return
	if burrow.tour():
		plan = S.SEARCH if game.rules.rounds else S.WANDER
		sweep.clear()
		return
	if _go_through_room():
		return
	if _plan_habit():
		return
	var choices := game.living().filter(func(p: Player) -> bool: return not game.unnoticed(p))
	if game.rules.rounds:
		if randf() < _now(Tuning.WANDER_BIAS) and not choices.is_empty():
			target = fac.cell_pos(fac.random_cell_near(fac.cell_of(burrow.ground(choices.pick_random().global_position)), 4))
		elif not _patrol():
			target = _somewhere()
	elif randf() < Tuning.WANDER_OFFICE and not fac.boards.is_empty():
		target = fac.cell_pos(fac.cell_of(fac.boards.pick_random().global_position))
	elif randf() < _now(Tuning.WANDER_BIAS) and not choices.is_empty():
		target = fac.cell_pos(fac.random_cell_near(fac.cell_of(burrow.ground(choices.pick_random().global_position)), 4))
	else:
		target = _somewhere()

func start_escape() -> void:
	if hushed:
		hushed = false
		if state == S.STUN:
			state = S.SEARCH # so that it is heard, and stunned for the full time from here
	speaker = null
	aggression = 1.0
	rage = 0.0
	docile = 0.0
	if state == S.KILL:
		stun_next = true # once it has finished
	elif state == S.STUN:
		timer = maxf(timer, Tuning.ESCAPE_STUN)
	else:
		stun(Tuning.ESCAPE_STUN)

var hushed := false ## down with everything else, until the alarm

## Host only. The last panel takes it off its feet, without a sound, for as long as the
## hush lasts. A kill is not interrupted, and the cold does as well.
func start_hush() -> void:
	if state == S.KILL or docile > 0.0:
		return
	hushed = true
	state = S.STUN
	timer = 60.0 # start_escape ends it
	woken = true
	rage = 0.0
	warning = 0.0
	tired = 0.0
	leap = -1.0
	prey = null
	speaker = null
	lost_speakers = {}
	scanned = 0.0

# --- Movement ---

## Mostly the floor, for a good while at a time. It changes on purpose: onto a wall
## that goes on for a bit, or with a leap up to the ceiling and back down.
func _choose_surface(dt: float) -> void:
	surface_time -= dt
	if body.wants_up or state in [S.KILL, S.SMASH, S.STUN, S.CHEW, S.DOCILE, S.TRACK, S.FLANK]:
		_to_floor()
		return
	if leap >= 0.0 or state in [S.SNIFF, S.DRAG, S.HANG, S.FRENZY, S.LISTEN]:
		return # what it lands on is settled
	if surface != 0:
		if not _holds(surface):
			_to_floor() # nothing left to hang on to: down, and stay down for a while
		elif surface_time <= 0.0 or state == S.CHASE:
			if surface >= 2 or state == S.CHASE or surface_time < -5.0 or _leap_along(0):
				_to_floor()
		return
	if surface_time > 0.0 or state == S.CHASE:
		return
	surface_time = 0.5 # if nothing here suits, look again a little further on
	var first := randi_range(2, 3)
	for on: int in [first, 5 - first, 1]: # a wall worth climbing is rare: take it when there is one
		if on == 1:
			if not _leap_along(1):
				continue
		elif state == S.STALK or _wall_run(on) < 2:
			continue
		else:
			surface = on
		surface_time = randf_range(Tuning.SURFACE_HIGH.x, Tuning.SURFACE_HIGH.y)
		return

func _to_floor() -> void:
	if surface != 0 or surface_time <= 0.0:
		surface_time = randf_range(Tuning.SURFACE_FLOOR.x, Tuning.SURFACE_FLOOR.y)
	if leap < 0.0:
		surface = 0

func _ahead() -> Vector2i:
	var way := -global_transform.basis.z
	return Vector2i(roundi(way.x), roundi(way.z))

func _holds(on: int) -> bool:
	if on >= 2:
		return _wall_gap(on) > 0.0
	var c := fac.cell_of(global_position)
	return fac.has_ceiling(c) and fac.has_ceiling(c + _ahead())

## Cells in a row, this one included, along which it could crawl on that wall.
func _wall_run(side: int) -> int:
	if _wall_gap(side) <= 0.0:
		return 0
	var d := _ahead()
	var wall := Vector2i(-d.y, d.x) if side == 2 else Vector2i(d.y, -d.x)
	var c := fac.cell_of(global_position)
	var n := 1
	while n < 6 and fac.is_open(c, c + d) and fac.climbable(c + d, wall) > 0.0:
		c += d
		n += 1
	return n

# --- Leaping ---

## Room to leap from one cell to the next: no doorway, tunnel, catwalk or blast door.
func _leapable(a: Vector2i, b: Vector2i) -> bool:
	for c: Vector2i in [a, b]:
		if not fac.room_of.has(c) or fac.tunnels.has(c) or fac.is_catwalk(fac.kind_at(c)):
			return false
	return fac.is_open(a, b) and not fac.is_door(a, b) and fac.blast_door_at(a, b) == null and not fac.door_rising(a, b)

## Metres it can fly that way before something is in it. Along the middle of the
## cells nothing ever stands, so from anywhere else it does not leap at all.
func _lane(d: Vector2i) -> float:
	var c := fac.cell_of(global_position)
	var off := global_position - fac.cell_pos(c)
	var way := Vector3(d.x, 0, d.y)
	if absi(d.x) + absi(d.y) != 1 or off.slide(way).slide(Vector3.UP).length() > 0.6:
		return 0.0
	var n := 0
	while n < 3 and _leapable(c + d * n, c + d * (n + 1)):
		n += 1
	return 0.0 if n == 0 else n * Facility.CELL + 0.4 - off.dot(way)

func _hunch(d: Vector2i, metres: float, onto: int) -> void:
	leap = 0.0
	leap_way = Vector3(d.x, 0, d.y)
	leap_length = metres
	leap_onto = onto

## Leap on along the way it is already going. False if there is no room.
func _leap_along(onto: int) -> bool:
	var path := fac.route(global_position, heading)
	if path.size() < 2 or body.up > 0.05 or surface >= 2:
		return false
	var d := Vector2i(path[1] - path[0])
	var straight := 1
	while straight + 1 < path.size() and Vector2i(path[straight + 1] - path[straight]) == d:
		straight += 1
	var along := (fac.cell_pos(Vector2i(path[straight])) - global_position).dot(Vector3(d.x, 0, d.y))
	var metres := minf(minf(along, _lane(d)), randf_range(3.5, 5.5))
	if metres < 3.0 or -global_transform.basis.z.dot(Vector3(d.x, 0, d.y)) < 0.9:
		return false
	_hunch(d, metres, onto)
	return true

## Hunch to jump at whoever it is chasing, if they are straight ahead.
func _try_pounce() -> void:
	if threat() < Tuning.THREAT_POUNCE or leap_wait > 0.0 or surface != 0 or absf(wrapf(body.climb, -PI, PI)) > 0.1 or body.up > 0.05 or unseen > 0.35 or chasing < 0.6 or prey not in game.living():
		return
	var to := prey.global_position - global_position
	var d := Vector2i(signi(roundi(to.x)), 0) if absf(to.x) > absf(to.z) else Vector2i(0, signi(roundi(to.z)))
	var way := Vector3(d.x, 0, d.y)
	var along := to.dot(way)
	if along < Tuning.POUNCE_NEAR or along > Tuning.POUNCE_FAR or to.slide(way).slide(Vector3.UP).length() > 1.3:
		return
	if _lane(d) >= along and _clear_to(prey):
		_hunch(d, along, 0)

func _run_leap(dt: float) -> void:
	if global_position.distance_to(_was) > 1.5: # something else moved it
		_end_leap()
		return
	var before := leap
	var rate := _leap_rate()
	leap += dt * rate
	if state == S.CHASE:
		unseen += dt
		if unseen < 0.8 and prey in game.living():
			last_seen = prey.global_position
	var air := leap - Tuning.LEAP_WIND
	var frantic := state == S.FRENZY
	if air < 0.0 or (frantic and air < Tuning.LEAP_AIR): # frantic, it turns in the air
		if air >= 0.0 or not frantic:
			rotation.y = lerp_angle(rotation.y, atan2(-leap_way.x, -leap_way.z), minf(1.0, dt * (22.0 if frantic else 14.0)))
	if air < 0.0:
		return
	if before < Tuning.LEAP_WIND: # the last moment it can still choose where to land
		if state == S.CHASE:
			leap_length = clampf((last_seen - global_position).dot(leap_way), Tuning.POUNCE_NEAR, Tuning.LEAP_MAX)
		leap_length = minf(leap_length, _lane(Vector2i(leap_way.x, leap_way.z)))
		if leap_length < 1.0:
			_end_leap()
			return
		surface = leap_onto
		var c := fac.cell_pos(fac.cell_of(global_position))
		leap_step = leap_way * leap_length + (c - global_position).slide(leap_way).slide(Vector3.UP)
	if air < Tuning.LEAP_AIR:
		var next := global_position + leap_step * dt * rate / Tuning.LEAP_AIR
		if fac.blast_door_at(fac.cell_of(global_position), fac.cell_of(next)):
			leap = Tuning.LEAP_WIND + Tuning.LEAP_AIR # the door won
		else:
			global_position = next
	elif frantic and leap >= Tuning.LEAP_WIND + Tuning.LEAP_AIR + Tuning.FRENZY_LAND:
		if timer > Tuning.FRENZY_STILL:
			_hop()
		elif surface != 0:
			timer = Tuning.FRENZY_STILL + 0.1 # one more, down to the floor
			_hop()
		elif leap >= Tuning.LEAP_WIND + Tuning.LEAP_AIR + Tuning.LEAP_LAND:
			_end_leap()
	elif leap >= Tuning.LEAP_WIND + Tuning.LEAP_AIR + Tuning.LEAP_LAND:
		_end_leap()

func _end_leap() -> void:
	leap = -1.0
	chasing *= 0.3 # it has to get up to speed again
	var rest := Tuning.LEAP_REST_CHASE if state == S.CHASE else Tuning.LEAP_REST
	leap_wait = randf_range(rest.x, rest.y)

func _recovering() -> bool:
	return leap >= Tuning.LEAP_WIND + Tuning.LEAP_AIR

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

## The side of it that has a wall to drag its claws along: 1 right, -1 left, 0 none.
func _scrape_side() -> int:
	if body.scrape < -0.1 and _wall_gap(3) > 0.0:
		return -1
	return 1 if _wall_gap(2) > 0.0 else (-1 if _wall_gap(3) > 0.0 else 0)

## In a tunnel or a doorway, or a step from one.
func _narrow() -> bool:
	var c := fac.cell_of(global_position)
	for reach: float in [-0.9, 0.0, 1.5]:
		var n := fac.cell_of(global_position - global_transform.basis.z * reach)
		if fac.tunnels.has(n) or (n != c and fac.is_door(c, n)):
			return true
	return false

## Roll the body round to the chosen surface. Runs for everyone in co-op.
func _cling(dt: float) -> void:
	var goal: float = [0.0, PI, PI / 2, -PI / 2][surface]
	if state == S.KILL:
		goal = 0.0
	body.climb = rotate_toward(body.climb, goal, dt * (14.0 if state in [S.KILL, S.FRENZY] else (7.5 if leap >= 0.0 else 5.0)))
	if surface == 0 and absf(wrapf(body.climb, -PI, PI)) < 0.01:
		body.climb = 0.0
	# Between floor and ceiling it twists through the air, and stays off the walls.
	if surface >= 2:
		_wall = surface
	elif absf(sin(body.climb)) < 0.05:
		_wall = 0
	body.squeeze = move_toward(body.squeeze, 1.0 if _narrow() else 0.0, dt * 5.0)
	var gap := _wall_gap(_wall) if _wall else 0.0
	body.wall_gap = lerpf(body.wall_gap, gap, minf(1.0, dt * (20.0 if state == S.FRENZY else 10.0)))
	body.scrape = move_toward(body.scrape, float(_scrape_side()) if state == S.DRAG else 0.0, dt * 2.0)
	if state == S.DRAG and _scrape_side():
		body.scrape_gap = lerpf(body.scrape_gap, _wall_gap(2 if _scrape_side() > 0 else 3), minf(1.0, dt * 8.0))
	body.ceiling = lerpf(body.ceiling, fac.ceiling_at(global_position), minf(1.0, dt * 12.0))

## Walk towards a point through the maze. Returns true on arrival.
## Two connected cells form a clear rectangle, so stepping from cell to cell can
## never cut through a wall. Doorways are crossed through their middle.
## Or through the tunnels, if that is much quicker or where that point is.
func move_to(p: Vector3, speed: float, dt: float) -> bool:
	if burrow.detour(p, speed, dt):
		return false
	return _walk_to(p, speed, dt)

func _walk_to(p: Vector3, speed: float, dt: float) -> bool:
	p.y = 0.0
	heading = p
	if rage > 0.0:
		speed *= _now(Tuning.RAGE_SPEED)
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
			if state in [S.WANDER, S.SEARCH, S.STALK, S.DRAG, S.DOCILE, S.TRACK, S.FLANK] or (state in [S.INVESTIGATE, S.CHASE] and threat() < Tuning.THREAT_DOORS):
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
	_skirt(to, dt)
	if to.length() > 0.05:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, dt * 8.0))
	return false

## Soft unless it is after somebody: you hear it when it is all but upon you.
func _stomp() -> void:
	if state == S.STALK or burrow.on():
		return
	var loud := state in [S.CHASE, S.RAMPAGE, S.HAVOC] or game.escaping
	if fac.on_catwalk(global_position):
		Sfx.play_at("grate", self, global_position, -3.0 if loud else -16.0, 24.0 if loud else 11.0, 0.6)
	if body.up > 0.5:
		Sfx.play_at("stomp", self, global_position, -2.0, 24.0, randf_range(0.85, 1.05))
	else:
		Sfx.play_at("scuttle", self, body.global_position, -5.0 if loud else -21.0, 18.0 if loud else 7.0, randf_range(0.85, 1.05) * (1.25 if surface == 1 else 1.0))
	if game.run_time >= _next_splash and fac.in_puddle(global_position):
		if game.raining:
			_next_splash = game.run_time + randf_range(Tuning.RAIN_SPLASH.x, Tuning.RAIN_SPLASH.y)
		Sfx.play_at("splash", self, global_position, -4.0 if loud else -14.0, 20.0 if loud else 11.0, 0.7)

func _leap_sounds() -> void:
	var down := Tuning.LEAP_WIND + Tuning.LEAP_AIR
	if state != S.STALK:
		var loud := state in [S.CHASE, S.RAMPAGE, S.FRENZY, S.HAVOC] or game.escaping
		if _leap_heard < Tuning.LEAP_WIND and leap >= Tuning.LEAP_WIND and leap < down:
			Sfx.play_at("leap", self, body.global_position, -2.0 if loud else -18.0, 20.0 if loud else 9.0, randf_range(0.9, 1.1))
		if _leap_heard >= 0.0 and _leap_heard < down and leap >= down:
			if state == S.FRENZY: # the whole building hears this
				Sfx.play_at(_wreckage(), self, body.global_position, 5.0, 75.0, randf_range(0.85, 1.1))
			Sfx.play_at("land", self, body.global_position, 0.0 if loud else -16.0, 24.0 if loud else 10.0, randf_range(0.9, 1.1))
	_leap_heard = leap

## What its habits sound like. State and position are enough, so everyone plays their own.
func _habit_sounds(dt: float) -> void:
	_noise_wait -= dt
	if _noise_wait > 0.0 or burrow.on():
		return
	var at := body.global_position
	match state:
		S.SNIFF:
			_noise_wait = randf_range(1.3, 2.0)
			Sfx.play_at("sniff", self, mouth_pos(), -8.0, 13.0, randf_range(0.9, 1.1))
		S.TRACK: # along the floor, print by print
			_noise_wait = randf_range(0.8, 1.2)
			Sfx.play_at("sniff", self, mouth_pos(), -3.0, 20.0, randf_range(1.0, 1.2))
		S.DRAG:
			_noise_wait = randf_range(1.5, 2.1)
			Sfx.play_at("scrape", self, at, -4.0, 28.0, randf_range(0.85, 1.15))
		S.FRENZY: # its claws go through whatever is in the way
			_noise_wait = randf_range(1.4, 3.0)
			if leap >= 0.0:
				Sfx.play_at("rake%d" % randi_range(1, 3), self, at, 0.0, 55.0, randf_range(0.85, 1.12))
		S.HAVOC:
			_noise_wait = randf_range(1.1, 2.6)
			if randf() < 0.5:
				Sfx.play_at("rake%d" % randi_range(1, 3), self, at, 1.0, 55.0, randf_range(0.85, 1.12))
			else:
				Sfx.play_at(_wreckage(), self, at, 1.0, 60.0, randf_range(0.9, 1.15))
		S.INVESTIGATE: # after a noise during the escape: its claws on the floor, all the way
			if game.escaping:
				_noise_wait = randf_range(0.8, 1.5)
				Sfx.play_at("rake%d" % randi_range(1, 3), self, at, 0.0, 50.0, randf_range(1.0, 1.2))
		S.SEARCH:
			if game.escaping:
				_noise_wait = randf_range(0.7, 1.1)
				Sfx.play_at("sniff", self, mouth_pos(), 0.0, 25.0, randf_range(0.9, 1.1))
		S.HANG:
			_noise_wait = randf_range(3.0, 4.5)
			Sfx.play_at("rattle", self, mouth_pos(), -9.0, 13.0, randf_range(0.85, 1.05))
		S.CHEW:
			if body.gnaw < 0.7:
				return
			_noise_wait = randf_range(1.3, 2.3)
			Sfx.play_at("chew%d" % randi_range(1, 3), self, mouth_pos(), 4.0, 60.0, randf_range(0.85, 1.1))
			if _bites == 0 or randf() < 0.6:
				_bite_mark()
		S.DOCILE:
			_noise_wait = randf_range(3.0, 5.0)
			Sfx.play_at("shiver", self, mouth_pos(), -6.0, 16.0, randf_range(0.95, 1.1))

func _follow_network(dt: float) -> void:
	var from := global_position
	# Through a hatch it is on one side of it, and then on the other
	global_position = net_pos if from.distance_to(net_pos) > 5.0 or Crawlways.inside(from) != Crawlways.inside(net_pos) else from.lerp(net_pos, minf(1.0, dt * 12.0))
	rotation.y = lerp_angle(rotation.y, net_yaw, minf(1.0, dt * 12.0))
	if leap >= 0.0:
		leap += dt * _leap_rate()
	burrow.t += dt # carry on smoothly between the host's updates
	_animate(dt)

func _animate(dt: float) -> void:
	if state == S.KILL:
		leap = -1.0
	body.leap = leap
	body.stunned = state == S.STUN
	body.gnaws = state == S.CHEW and body.pace < 0.25
	body.sniffs = state in [S.SNIFF, S.TRACK]
	body.listens = state == S.LISTEN
	body.hangs = state == S.HANG
	body.frozen = state == S.DOCILE
	if multiplayer.is_server():
		global_position.y = Crawlways.FLOOR if Crawlways.inside(global_position) else 0.0
	_leap_sounds()
	_habit_sounds(dt)
	_run_tracker(dt)
	var moved := _was.distance_to(global_position)
	_was = global_position
	body.kill = maxf(0.0, body.kill) + dt if state == S.KILL else -1.0
	burrow.lie(dt)
	burrow.sound(dt)
	if burrow.on():
		surface = 0
		body.climb = 0.0
		body.wall_gap = 0.0
		body.scrape = 0.0
		if moved > 1.0: # from one end of a shaft to the other
			moved = 0.0
		if burrow.stage in [Burrow.DOWN, Burrow.POUNDING, Burrow.UP]:
			moved = 1.6 * dt
	else:
		_cling(dt)
	if leap >= Tuning.LEAP_WIND:
		moved = 0.0 # its feet are off the ground
	if body.walk(minf(moved, 0.5), dt, state in [S.CHASE, S.RAMPAGE, S.SMASH, S.HAVOC] or (state == S.FRENZY and leap >= 0.0) or (state == S.INVESTIGATE and game.escaping) or (burrow.on() and state not in [S.STUN, S.DOCILE]), state == S.STALK):
		_stomp()
	if body.snapped and state == S.CHASE and randf() < 0.4:
		Sfx.play_at("snap", self, mouth_pos(), -3.0, 14.0, randf_range(0.8, 1.1))
