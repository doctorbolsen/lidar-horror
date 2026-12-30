class_name MenuRows
## What every menu shares: how a row looks, and how the keyboard gets about.

const WHITE := Color(1, 1, 1)
const PALE := Color(0.62, 0.69, 0.78)
const NOTE := Color(0.75, 0.8, 0.88)
const DIM := Color(0.5, 0.56, 0.64)
const RED := Color(1.0, 0.28, 0.2)
const INK := Color(0.0, 0.005, 0.015)

## A line of a menu. The chosen one gets a red bar and a glow that fades to the right.
static func row(on: CanvasItem, r: Rect2, text: String, chosen: bool, note := "", soft := 1.0, note_x := 230.0, px := 26) -> void:
	var font := ThemeDB.fallback_font
	if chosen:
		var glow := Color(0.75, 0.1, 0.07, 0.42 * soft)
		var gone := Color(glow, 0.0)
		on.draw_polygon([r.position, r.position + Vector2(r.size.x, 0), r.end, r.position + Vector2(0, r.size.y)], [glow, gone, gone, glow])
		on.draw_rect(Rect2(r.position, Vector2(4, r.size.y)), Color(RED, soft))
		on.draw_string(font, r.position + Vector2(note_x, r.size.y * 0.66), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(NOTE, 0.85 * soft))
	on.draw_string(font, r.position + Vector2(20 if chosen else 12, r.size.y / 2 + px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(WHITE if chosen else PALE, soft))

static func words(on: CanvasItem, p: Vector2, text: String, px := 15, col := DIM) -> void:
	on.draw_string(ThemeDB.fallback_font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

static func width(text: String, px: int) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

## The dark behind a menu: solid on the left, where the words are.
static func shade(on: CanvasItem, size: Vector2, left := 0.94, right := 0.6) -> void:
	on.draw_polygon([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)], [Color(INK, left), Color(INK, right), Color(INK, right), Color(INK, left)])

## Which way a key press moves through a menu: the arrows, or whatever you walk with.
static func way(e: InputEvent) -> Vector2i:
	if not (e is InputEventKey and e.pressed):
		return Vector2i.ZERO
	for d: Array in [["forward", KEY_UP, Vector2i.UP], ["back", KEY_DOWN, Vector2i.DOWN], ["left", KEY_LEFT, Vector2i.LEFT], ["right", KEY_RIGHT, Vector2i.RIGHT]]:
		if e.keycode == d[1] or e.is_action_pressed(d[0], true):
			return d[2]
	return Vector2i.ZERO

static func enter(e: InputEvent) -> bool:
	return e is InputEventKey and e.pressed and not e.echo and e.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]

static func click(e: InputEvent) -> bool:
	return e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT

## Menu noises go on while the world is paused, unlike everything in Sfx.
static func tick(by: Node, id := "tick") -> void:
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.stream(id)
	p.volume_db = -16.0 if id == "tick" else -8.0
	p.pitch_scale = 0.8 if id == "tick" else 1.0
	by.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
