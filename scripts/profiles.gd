class_name Profiles
extends Node
## Who everybody is: name, colour and trail, by peer id. Each computer tells the others
## about its own player; what comes in is checked before it is believed.

var game: Game

## What to call them. Never empty.
func name_of(peer: int) -> String:
	var p: Player = game.players.get(peer)
	return "Player %d" % (p.number if p else 1)

func colour_of(_peer: int) -> Color:
	return Color(0.45, 0.7, 1.0)

## One of the trail effects, or "" for none.
func trail_of(_peer: int) -> String:
	return ""
