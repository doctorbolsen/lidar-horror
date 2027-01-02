class_name Loot
extends Node
## Valuables: where they lie, who has them, and which were brought out. The host decides who
## gets one, as with the tracker.

var game: Game

## Host only, before a run: which to ask for in a building with these rules. Either
## {any = how many, of whatever there is} or {one = id}.
static func draw(_rules: Dictionary, _people: int) -> Dictionary:
	return {}

static func words(_goal: Dictionary) -> String:
	return ""

## Lay them out, the same on every computer. Uses its own random numbers, never the global
## ones, and runs after the building is finished: maps must not change because of it.
## `goals` are all of this run's, since a challenge can rule places out.
func begin(_goals: Dictionary, _map_seed: int) -> void:
	pass

func clear() -> void:
	pass

func state() -> Job.State:
	return Job.State.OPEN

func progress() -> String:
	return ""
