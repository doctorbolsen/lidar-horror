class_name Brief
extends Control
## Before a CONTRACTED run (Game.State.BRIEF): what is asked for, and the contracts to choose
## from. Alone you pick one. In co-op everybody votes, and the host's computer counts.

var game: Game
var drawn := {} ## what Job.draw made: {valuables, challenge, offers}

func _ready() -> void:
	visible = false

## Host only.
func open(what: Dictionary) -> void:
	drawn = what
	game.launch({valuables = what.valuables, challenge = what.challenge, contract = what.offers[0] if what.offers else {}}) # until there is a screen

func close() -> void:
	visible = false
	drawn = {}
