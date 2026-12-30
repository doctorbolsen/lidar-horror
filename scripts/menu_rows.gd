class_name MenuRows
## What every menu shares: how a row looks, and how the keyboard gets about.

const WHITE := Style.BONE
const PALE := Color(0.72, 0.71, 0.65)
const NOTE := Color(0.70, 0.69, 0.63)
const DIM := Color(0.62, 0.62, 0.57)
const RED := Color(0.78, 0.18, 0.11)
const AMBER := Color(0.80, 0.55, 0.22)
const INK := Color(0.012, 0.012, 0.011)
const PRESS := 0.07 ## seconds a plate takes to go in

static var pointer := Vector2.ZERO ## where the mouse is, from its own events; the options page keeps it
static var _moved := 0 ## when the choice last changed, in ticks

## How far in the chosen plate is, 0 to 1.
static func pushed() -> float:
	return clampf((Time.get_ticks_msec() - _moved) / 1000.0 / PRESS, 0.0, 1.0)

## One line of a menu: a steel plate, exactly as big as `r`. The chosen one is pushed
## in and its lamp is lit. A note goes on tape beside it, or on the plate at note_x.
static func row(on: CanvasItem, r: Rect2, text: String, chosen: bool, note := "", note_x := -1.0, px := 26) -> void:
	var kind := int(r.position.y) + text.length()
	var at := r.position + Vector2(20, r.size.y / 2 + px * 0.35)
	if chosen:
		var give := pushed()
		on.draw_rect(r, Color(0.01, 0.01, 0.01))
		Style.plate(on, r.grow(-2.0 * give), lerpf(0.8, 0.27, give), kind, true)
		var lamp := minf(8.0, r.size.y * 0.16)
		Style.lamp(on, r.position + Vector2(20, r.size.y / 2 + 1), 1.0 if give >= 1.0 else 0.0, lamp)
		Style.stencil(on, at + Vector2(18 * give, give), text, px, Color(0.86, 0.84, 0.77), Color(0.14, 0.13, 0.12), kind)
		if note != "" and note_x < 0.0:
			Style.tape(on, Vector2(r.end.x + 14, r.get_center().y - 13), note)
	else:
		Style.plate(on, r, 0.8, kind)
		Style.stencil(on, at, text, px, Color(0.045, 0.045, 0.04), Color(0.42, 0.42, 0.40), kind)
	if note != "" and note_x >= 0.0:
		on.draw_string(Style.BODY, r.position + Vector2(note_x, r.size.y / 2 + 6), note, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink(chosen))

## What to write with on a plate.
static func ink(chosen: bool) -> Color:
	return WHITE if chosen else Color(0.06, 0.06, 0.055)

static func words(on: CanvasItem, p: Vector2, text: String, px := 15, col := DIM, font: Font = Style.BODY) -> void:
	on.draw_string(font, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

static func width(text: String, px: int, font: Font = Style.BODY) -> float:
	return Style.wide_of(text, px, font)

## A cabinet door for a menu to hang on, and the dark round it.
static func door(on: CanvasItem, size: Vector2, x: float, wide: float, dark := 0.72) -> void:
	on.draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, dark))
	Style.panel(on, Rect2(x - 30, 18, wide + 60, size.y - 36))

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
	if id == "tick":
		_moved = Time.get_ticks_msec()
	var p := AudioStreamPlayer.new()
	p.stream = Sfx.stream(id)
	p.bus = "interface"
	p.volume_db = -16.0 if id == "tick" else -8.0
	p.pitch_scale = 0.8 if id == "tick" else 1.0
	by.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
