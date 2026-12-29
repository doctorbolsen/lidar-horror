extends Node
## Anything that makes a sound the entity could hear goes through here.
signal noise_made(pos: Vector3, radius: float, by_player: bool)

func emit_noise(pos: Vector3, radius: float, by_player := false) -> void:
	noise_made.emit(pos, radius, by_player)
