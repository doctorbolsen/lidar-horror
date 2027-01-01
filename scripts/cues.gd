class_name Cues
extends Node
## What the building does when something changes, instead of telling you in words.
## Everybody plays their own, so nothing here may matter to the rules.
## The entity's voice comes from no particular place: where it is, is the radar's job.

var game: Game
var hum := 1.0 ## pitch of the room tone, which sags with every panel lost
var rest := 0.0 ## one thing at a time

func _process(dt: float) -> void:
	rest -= dt
	var down := 1.0 - float(game.panels_left) / maxi(1, game.facility.panels.size())
	hum = move_toward(hum, 1.0 - 0.3 * down, dt * 0.05)
	game.room_tone.pitch_scale = hum

func _exit_tree() -> void:
	game.room_tone.pitch_scale = 1.0

func _later(secs: float, what: Callable) -> void:
	var t := create_tween()
	t.tween_interval(secs)
	t.tween_callback(what)

## It has learned something new: 0 for its first stirring, up to 3. Nearer each time.
func worse(level: int) -> void:
	Sfx.play("far_screech%d" % (level % 3 + 1), -15.0 + level * 4.0, 0.9 - level * 0.05)
	if level > 0:
		_later(0.3, game.facility.flicker)
		game.jolt = maxf(game.jolt, 0.08 * level)

## A breaker drops out somewhere, and the lights feel it.
func panel_down() -> void:
	rest = 3.0
	Sfx.play("breaker", -3.0, 0.8)
	Sfx.play("power_dip", -7.0)
	game.facility.flicker()

# The hush between the last panel and the alarm: see Tuning.HUSH_TIME.

const DROPS: Array[float] = [0.9, 1.2, 1.6, 2.15, 2.8, 3.7, 4.5] ## when the last of the water comes off the heads
var _hushed := 0.0 ## seconds into it, a frame ago

func hushed() -> void:
	_hushed = 0.0
	Sfx.play("breaker", -2.0, 0.7)
	Sfx.play("power_down", 0.0, 0.6)

func hush_on(since: float) -> void:
	var due := func(when: float) -> bool: return _hushed < when and since >= when
	if game.raining:
		for i in DROPS.size():
			if due.call(DROPS[i]):
				_drop("last_drop%d" % (i % 3 + 1), -3.0 - i * 0.8)
	elif due.call(1.9): # nothing to drip: the ducts tick as they settle
		_drop("creak2", -12.0)
	if due.call(Tuning.HUSH_SCREAM):
		Sfx.play("far_screech1", -5.0, 0.86)
	if due.call(Tuning.HUSH_DARK):
		Sfx.play("power_up", -5.0)
	_hushed = since

func _drop(id: String, db: float) -> void:
	var from := game.player.cam.global_position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * randf_range(2.0, 5.5)
	from.y = 0.1 + game.floor_under(from).y
	Sfx.play_at(id, game.world, from, db, 22.0, randf_range(0.92, 1.08))

## The hatch, from the other end of the building.
func hatch() -> void:
	Sfx.play("hatch_groan", -6.0, 0.6)

func lifted() -> void:
	Sfx.play("power_down", -2.0, 0.6)
	game.jolt = maxf(game.jolt, 0.25)

## A lock that screams gets an answer.
func answered() -> void:
	_later(1.1, func() -> void:
		if game.state == Game.State.PLAY and not game.lifted() and game.monster.state != Monster.S.STUN:
			Sfx.play("far_screech2", -9.0))

func broke(kind: String) -> void:
	match kind:
		"sprinklers":
			Sfx.play("pipe_hammer", -5.0) # the mains fill, near and then far
			_later(1.3, func() -> void: Sfx.play("pipe_hammer", -14.0, 0.8))
		"ventilation":
			Sfx.play("vent_fail", -7.0)
		"lights":
			Sfx.play("relay", -9.0)
			game.facility.flicker()
		"doors":
			Sfx.play("relay", -7.0, 0.8)
			Sfx.play("hatch_groan", -15.0, 1.3)
			for d in game.facility.blast_doors:
				if d.airlock < 0 and not d.broken:
					sparks(d.global_position + Vector3.UP * 2.5)

## Something will not move, and only its relay says so.
func refused(at: Vector3) -> void:
	Sfx.play_at("relay", game.world, at + Vector3.UP * 1.6, 2.0, 30.0)

func sparks(at: Vector3) -> void:
	var s := CPUParticles3D.new()
	s.amount = 30
	s.lifetime = 0.7
	s.one_shot = true
	s.explosiveness = 0.6
	s.direction = Vector3.DOWN
	s.spread = 60.0
	s.initial_velocity_min = 0.5
	s.initial_velocity_max = 3.0
	s.gravity = Vector3(0, -9.0, 0)
	var dot := BoxMesh.new()
	dot.size = Vector3.ONE * 0.012
	dot.material = Looks.glow(Color(1.0, 0.72, 0.3))
	s.mesh = dot
	game.world.add_child(s)
	s.global_position = at
	s.finished.connect(s.queue_free)
	s.emitting = true
