class_name Ambience
extends Node
## The building talking to itself. Only for show: the entity ignores all of it,
## and each computer plays its own. You never quite know which noises are real.
var game: Game
var timer := 14.0

const SOUNDS := [
	# name, loudness, nearest and farthest distance, how likely
	# The screeches are rare: they should make you wonder, not pass for the entity.
	["far_screech1", -10.0, 26.0, 40.0, 1], ["far_screech2", -10.0, 26.0, 40.0, 1], ["far_screech3", -14.0, 26.0, 40.0, 1],
	["wall_bang1", 2.0, 5.0, 20.0, 6], ["wall_bang2", 3.0, 8.0, 24.0, 4], ["wall_bang3", 4.0, 8.0, 24.0, 4],
	["creak1", -5.0, 5.0, 18.0, 12], ["creak2", -5.0, 5.0, 18.0, 12], ["machinery", -5.0, 9.0, 26.0, 11],
	["pipe_knock", -6.0, 4.0, 16.0, 11],
]

func _process(dt: float) -> void:
	if game.state != Game.State.PLAY or game.kill_clock >= 0.0 or game.hush > 0.0:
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
	var below := Crawlways.inside(from)
	if below:
		from.y = 1.6 # it is still the building that talks, overhead
	Sfx.play_at(s[0], game.world, from, s[1], 70.0, randf_range(0.82, 1.12))
	if (s[0] as String).begins_with("wall_bang") and far < 10.0 and not below:
		game.jolt = 0.35 # you feel that one
