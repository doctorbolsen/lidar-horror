class_name NameTag
## A player's name as they want it written: in their colour and with one of the effects in
## Profiles.guises. Everything that writes a name on the screen does it here.

## Write it. `at` is where the baseline begins, as in draw_string. For an effect that moves,
## whoever calls this has to redraw every frame. `edge` is how wide a dark rim it gets, for
## where there is no telling what is behind it.
static func write(on: CanvasItem, font: Font, at: Vector2, text: String, px: int, col: Color, guise := "", edge := 0) -> void:
	if edge > 0:
		on.draw_string_outline(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, edge, Color(0, 0, 0, col.a))
	on.draw_string(font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
