class_name Ambience
extends Node
## The building talking to itself. Only for show: the entity ignores all of it,
## and each computer plays its own. You never quite know which noises are real.
var game: Game
var timer := 8.0

const SOUNDS := [
	# name, loudness, nearest and farthest distance, how likely
	["far_screech1", -5.0, 16.0, 34.0, 2], ["far_screech2", -5.0, 16.0, 34.0, 2], ["far_screech3", -8.0, 9.0, 24.0, 2],
	["wall_bang1", 2.0, 5.0, 20.0, 3], ["wall_bang2", 3.0, 8.0, 24.0, 2], ["wall_bang3", 4.0, 8.0, 24.0, 2],
	["creak1", -5.0, 5.0, 18.0, 4], ["creak2", -5.0, 5.0, 18.0, 4], ["machinery", -5.0, 9.0, 26.0, 3],
	["pipe_knock", -6.0, 4.0, 16.0, 3],
]

func _process(dt: float) -> void:
	if game.state != Game.State.PLAY or game.kill_clock >= 0.0:
		return
	timer -= dt
	if timer <= 0.0:
		timer = randf_range(Tuning.AMBIENT_MIN, Tuning.AMBIENT_MAX)
		sound(pick())

func pick() -> Array:
	var bag := []
	for s: Array in SOUNDS:
		for i: int in s[4]:
			bag.append(s)
	return bag.pick_random()

func sound(s: Array) -> void:
	var far := randf_range(s[2], s[3])
	var from := game.player.cam.global_position + Vector3.FORWARD.rotated(Vector3.UP, randf() * TAU) * far
	Sfx.play_at(s[0], game.world, from, s[1], 70.0, randf_range(0.82, 1.12))
	if (s[0] as String).begins_with("wall_bang") and far < 10.0:
		game.jolt = 0.35 # you feel that one
