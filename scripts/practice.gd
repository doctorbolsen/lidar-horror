class_name Practice
extends Node
## Practice: the function keys and what they switch on. Only in Game.Mode.PRACTICE.

var game: Game

## A run begins, or is over: everything off.
func clear() -> void:
	pass

## True if the key was used.
func key(_k: Key) -> bool:
	return false
