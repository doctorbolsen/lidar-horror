extends RefCounted
## The other half of part_breath.
static func run(t: Node) -> void:
	await load("res://tests/part_breath.gd").pacing(t)
