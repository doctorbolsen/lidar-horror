class_name WarningUI
extends Control
## What to know before the first picture that moves. Shown each time the game is started,
## until a key is pressed.

signal read

const SETTLE := 0.6 ## seconds before a key counts: one may still be down from starting it
const BOX := Vector2(620, 250)
const LINES: Array[String] = ["This game has flashing red lights. They may cause", "seizures in people with photosensitive epilepsy.", "It also has sudden loud noises, jumpscares and blood."]

var game: Game
var age := 0.0

func _ready() -> void:
	visible = false

func open() -> void:
	age = 0.0
	visible = true

func _process(dt: float) -> void:
	if visible:
		age += dt
		queue_redraw()

func _input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey or e is InputEventMouseButton or e is InputEventJoypadButton):
		return
	if e is InputEventKey and e.keycode == KEY_F11:
		return
	get_viewport().set_input_as_handled() # the title behind it hears nothing
	if e.is_pressed() and not e.is_echo() and age > SETTLE:
		visible = false
		MenuRows.tick(self, "key")
		read.emit()

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.BLACK)
	var r := Rect2(((size - BOX) / 2).floor(), BOX)
	Style.panel(self, r)
	Style.stencil(self, r.position + Vector2(Style.PAD + 4, Style.PAD + 38), "WARNING", MenuRows.HEAD_PX, MenuRows.AMBER, Color(0.2, 0.2, 0.19))
	for i in LINES.size():
		MenuRows.words(self, r.position + Vector2(Style.PAD + 4, 112 + i * 26 + (8 if i == 2 else 0)), LINES[i], 20, Style.BONE)
	if age > SETTLE:
		MenuRows.words(self, Vector2(r.position.x + Style.PAD + 4, r.end.y - Style.PAD), Pad.says("Press any key"), 17, Color(0.88, 0.36, 0.25))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, clampf(1.0 - age / 0.4, 0.0, 1.0)))
