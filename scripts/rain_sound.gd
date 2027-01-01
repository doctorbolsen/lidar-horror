class_name RainSound
extends Node
## What the sprinklers sound like, for as long as they are on: water on a hard floor, all
## through the building. It goes by game.raining and game.rain_age alone, and everybody
## plays their own. It lies over every other sound in the world, which also gets a little
## quieter (see Sfx.mask). What is in your own hands does not.

const FILL := 9.0 ## seconds until all the pipes are running
const SETTLE := Vector2(30.0, 75.0) ## between these ages it sinks into the background...
const SETTLED := -4.0 ## ...by this many decibels
const MASK := -3.5 ## what it takes off everything else in the world
## The layers, and how loud: the whole building, and the floor around you.
const WASH := -19.0
const FLOOR := -19.5
## How much that changes over a catwalk, where the floor is far below, and in a tunnel.
const OVER_DEPTH := Vector2(1.5, -7.0)
const IN_TUNNEL := Vector2(-1.0, -6.0)
## In the maintenance tunnels it drums on the floor overhead, and the seams drip.
const BELOW := Vector2(4.0, -30.0)
const BELOW_HZ := 420.0
const BELOW_DRIP := -24.0
## Heads dripping near by: a few, which move along with you.
const DRIPS := 3
const DRIP := -25.0
const DRIP_TIME := Vector2(7.0, 15.0)
const DRIP_FAR := 13.0
const DRIP_FADE := 1.2
const BUSY := -4.0 ## while you listen to a lock
const HUNTED := -4.0 ## and while it comes after somebody this close to you, in metres:
const HUNTED_NEAR := 18.0
const KILLED := -14.0 ## the entity has you: that is all there is to hear
const OUTSIDE := 14.0 ## metres past the hatch until it cannot be heard at all

var game: Game
var level := 0.0 ## 0 silent, 1 raining as hard as it will
var _wash: AudioStreamPlayer
var _floor: AudioStreamPlayer
var _place := Vector2.ZERO ## what the place you are in does to the two layers
var _dip := 0.0
var _drips: Array[AudioStreamPlayer3D] = []
var _left: Array[float] = [] ## seconds each of those has to go
var _loud: Array[float] = [] ## 0 to 1
var _dice := RandomNumberGenerator.new() ## the game's own must not notice

func _ready() -> void:
	_wash = _layer("rain_wash")
	_floor = _layer("rain_floor")
	for i in DRIPS:
		var d := Sfx.loop_at("rain_drip", self, -80.0, DRIP_FAR + 3.0)
		d.bus = Sfx.RAIN
		_drips.append(d)
		_left.append(0.0)
		_loud.append(0.0)
	_apply()

func _exit_tree() -> void:
	Sfx.mask(0.0)
	Sfx.muffle(Sfx.RAIN, 0.0, Sfx.CLEAR)
	Sfx.rain_level(0.0)

func _layer(id: String) -> AudioStreamPlayer:
	var p := Sfx.loop(id, self, -80.0)
	p.bus = Sfx.RAIN
	return p

## 0 to 1: how much of it there ought to be for whoever is listening.
func wanted() -> float:
	if not game.raining or game.state != Game.State.PLAY:
		return 0.0
	var ear := _ear()
	var past := ear.z - Facility.GH * Facility.CELL if ear != Vector3.INF else 0.0
	if game.hush > 0.0: # the pipes have run dry
		return 0.0
	return smoothstep(0.0, FILL, game.rain_age) * (1.0 - smoothstep(0.0, OUTSIDE, past))

func _process(dt: float) -> void:
	var want := wanted()
	# Quickly enough to follow, but never a step. Gone within two seconds of the end.
	# But it stops short with the last panel, and comes back with the alarm.
	level = move_toward(level, want, dt * (1.6 if game.lifted() and game.state == Game.State.PLAY else 0.5))
	if level <= 0.0:
		if _wash.playing:
			_wash.stop()
			_floor.stop()
			for d in _drips:
				d.stop()
			_apply()
		return
	if not _wash.playing:
		_wash.play(_dice.randf() * 16.0)
		_floor.play(_dice.randf() * 12.0)
	var place := Vector2.ZERO
	var ear := _ear()
	var c := game.facility.cell_of(ear) if ear != Vector3.INF else Vector2i.ZERO
	if Crawlways.inside(ear):
		place = BELOW
	elif game.facility.tunnels.has(c):
		place = IN_TUNNEL
	elif game.facility.is_catwalk(game.facility.kind_at(c)):
		place = OVER_DEPTH
	_place = _place.move_toward(place, dt * (60.0 if place == BELOW or _place.y < OVER_DEPTH.y else 9.0))
	var dip := 0.0
	if game.kill_clock >= 0.0:
		dip = KILLED
	elif game.player.busy:
		dip = BUSY
	elif game.monster.state == Monster.S.CHASE and ear.distance_to(game.monster.global_position) < HUNTED_NEAR:
		dip = HUNTED
	_dip = move_toward(_dip, dip, dt * (90.0 if game.kill_clock >= 0.0 else 12.0))
	_wash.volume_db = WASH + _place.x
	_floor.volume_db = FLOOR + _place.y
	for i in DRIPS:
		_drip(i, ear, dt)
	_apply()

func _apply() -> void:
	# In the echo test chamber nothing of it is left, like everything else in the world
	# and as hard as at first when the alarm turns it on again
	var settled := SETTLED * smoothstep(SETTLE.x, SETTLE.y, game.facility.alarm_for if game.escaping else game.rain_age)
	var hush := 1.0 - maxf(maxf(game.quiet, game.stillness), game.held_breath)
	Sfx.rain_level(level * hush * db_to_linear(settled + _dip))
	var below := Sfx.tube.below if Sfx.tube else 0.0
	Sfx.muffle(Sfx.RAIN, 0.0, Sfx.CLEAR * pow(BELOW_HZ / Sfx.CLEAR, below))
	Sfx.mask(MASK * level * (1.0 - below))

## Fades out where it is, and in again somewhere else near you.
func _drip(i: int, ear: Vector3, dt: float) -> void:
	var d := _drips[i]
	_left[i] -= dt
	var far := not d.playing or ear == Vector3.INF or d.global_position.distance_to(ear) > DRIP_FAR or Crawlways.inside(d.global_position) != Crawlways.inside(ear)
	var on := not far and _left[i] > 0.0
	_loud[i] = move_toward(_loud[i], 1.0 if on else 0.0, dt / DRIP_FADE)
	d.volume_db = linear_to_db(maxf(_loud[i] * (level if d.bus != Sfx.RAIN else 1.0), 0.0001)) + DRIP + (Sfx.tube.room if Sfx.tube else 0.0)
	if on or _loud[i] > 0.0:
		return
	var fac := game.facility
	if Crawlways.inside(ear):
		var near: Array = fac.crawl.bore.keys().filter(func(b: Vector2i) -> bool: return Crawlways.foot(b).distance_to(ear) < DRIP_FAR - 3.0) if fac.crawl else []
		if near.is_empty() or fac.crawl.flooded():
			d.stop()
			return
		d.bus = Sfx.bus("rain_drip") + "~"
		d.max_db = BELOW_DRIP # you crawl right past them
		_start_drip(i, Crawlways.foot(near[_dice.randi_range(0, near.size() - 1)]) + Vector3(_dice.randf_range(-0.5, 0.5), 0.8, _dice.randf_range(-0.5, 0.5)))
		return
	var c := fac.cell_of(ear) if ear != Vector3.INF else Vector2i.ZERO
	c += Vector2i(_dice.randi_range(-2, 2), _dice.randi_range(-2, 2))
	if ear == Vector3.INF or not fac.room_of.has(c) or fac.tunnels.has(c) or fac.dead_air(fac.cell_pos(c)) or fac.is_catwalk(fac.kind_at(c)):
		d.stop() # not here: another try in a moment
		return
	d.bus = Sfx.RAIN
	d.max_db = 3.0
	_start_drip(i, fac.cell_pos(c) + Vector3(_dice.randf_range(-1.2, 1.2), 0.1, _dice.randf_range(-1.2, 1.2)))

func _start_drip(i: int, at: Vector3) -> void:
	var d := _drips[i]
	d.global_position = at
	_left[i] = _dice.randf_range(DRIP_TIME.x, DRIP_TIME.y)
	d.pitch_scale = _dice.randf_range(0.9, 1.1)
	d.play(_dice.randf() * 10.0)

func _ear() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam else Vector3.INF
