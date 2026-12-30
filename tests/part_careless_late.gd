extends RefCounted
## See part_careless.gd.

static func run(t: Node) -> void:
	await preload("res://tests/part_careless.gd").late(t)
