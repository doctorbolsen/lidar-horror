class_name RandomEvents
extends Node
## Every so often, something goes wrong somewhere.
var game: Game
var timer := Tuning.EVENT_MAX

func _physics_process(dt: float) -> void:
	if game.state != Game.State.PLAY or game.escaping:
		return
	timer -= dt
	if timer <= 0.0:
		timer = randf_range(Tuning.EVENT_MIN, Tuning.EVENT_MAX)
		trigger(["radio", "radio", "clang", "ghost", "glitch"].pick_random())

func trigger(kind: String) -> void:
	var spot := game.facility.cell_pos(game.facility.random_cell()) + Vector3.UP
	match kind:
		"radio": # a radio bursts into static; anything nearby comes to look
			Sfx.play_at("radio", game.facility, spot, 6.0, 70.0)
			NoiseBus.emit_noise(spot, Tuning.NOISE_RADIO)
		"clang": # only frightening, quieter than a radio
			Sfx.play_at("smash", game.facility, spot, 0.0, 60.0, 0.6)
			NoiseBus.emit_noise(spot, 20.0)
		"ghost": # false radar echo close to the player
			var near := game.facility.random_cell_near(game.facility.cell_of(game.player.global_position), 2)
			game.player.radar.ping(game.facility.cell_pos(near))
		"glitch":
			game.player.lidar.corrupt(Tuning.LIDAR_CORRUPT_DOTS * 2)
