class_name CustomiseUI
extends Control
## A player's own name, the colour of it, and the trail on the map at the end. Opened from
## the title. What they chose is in Settings: called, hue and trail.

var game: Game

func _ready() -> void:
	visible = false

func open() -> void:
	pass # until it is built

func close() -> void:
	visible = false
