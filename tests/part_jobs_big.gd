extends RefCounted
## Every contract and challenge, met and not met: see part_jobs.gd.

static func run(t: Node) -> void:
	await load("res://tests/part_jobs.gd").levels(t, [Levels.HARD, Levels.COMPLEX])
