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

## The hatch, from the other end of the building.
func lifted() -> void:
	Sfx.play("power_down", 0.0, 0.6)
	Sfx.play("hatch_groan", -9.0, 0.6)

## A lock that screams gets an answer.
func answered() -> void:
	_later(1.1, func() -> void:
		if game.state == Game.State.PLAY and not game.escaping and game.monster.state != Monster.S.STUN:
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
