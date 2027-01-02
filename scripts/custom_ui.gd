class_name CustomUI
extends Control
## Where the custom difficulty is put together. Opened from the title and, by the host, from
## the lobby. Changes go through Game.choose_custom, which keeps and shares them.

var game: Game

func _ready() -> void:
	visible = false

func open() -> void:
	pass # until it is built

func close() -> void:
	visible = false
