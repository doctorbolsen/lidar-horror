class_name Style
## How words and plates look on the screen: stencilled steel, a worn typewriter,
## and instrument displays. The fonts are free; their licences are beside them.

const HEAD := preload("res://fonts/SairaStencilOne-Regular.ttf") ## titles, buttons, labels on gear
const BODY := preload("res://fonts/SpecialElite-Regular.ttf") ## anything to be read as a sentence
const DIAL := preload("res://fonts/ShareTechMono-Regular.ttf") ## numbers and readouts

const BONE := Color(0.74, 0.73, 0.68) ## worn white paint
const FADED := Color(0.46, 0.46, 0.43)
const RUST := Color(0.42, 0.20, 0.09)
const BLOOD := Color(0.56, 0.09, 0.06) ## the only strong colour, for what matters
const TAPE := Color(0.60, 0.565, 0.44) ## old masking tape, written on

## Distances every screen keeps to.
const MARGIN := 20.0 ## from the edge of the window
const PAD := 26.0 ## from the edge of a sheet to what is on it
const GAP := 6.0 ## between two plates of a menu
const ASIDE := 14.0 ## between a thing and what belongs to it
const LINE := 20.0 ## from one line of small print to the next
const SMALL := 14 ## the smallest a sentence is ever written

const TEX := preload("res://ui/steel.png") ## dark sheets
const PAINT := preload("res://ui/paint.png") ## bare plates, to write on
const SHEEN := preload("res://ui/sheen.png") ## the light lying across them
const RIM := preload("res://ui/edge_small.png")
const RIM_BIG := preload("res://ui/edge_big.png")
const WEAR := preload("res://ui/wear.png")
const BOLT := preload("res://ui/bolt.png")

static var _rims := {}

## A sheet of worn steel. `tone` is how light it is; `sunk` ones are pushed in.
## The same `kind` always gets the same scratches.
static func plate(on: CanvasItem, r: Rect2, tone := 0.8, kind := 0, sunk := false, big := false, lit := true) -> void:
	if on.texture_repeat != CanvasItem.TEXTURE_REPEAT_ENABLED:
		on.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	if not sunk:
		on.draw_rect(Rect2(r.position + Vector2(1, 2), r.size + Vector2(1, 1)), Color(0, 0, 0, 0.6))
		on.draw_rect(Rect2(r.position + Vector2(3, 5), r.size), Color(0, 0, 0, 0.35))
	var from := Vector2((kind * 379) % 1024, (kind * 613 + 90) % 1024)
	on.draw_texture_rect_region(TEX if big else PAINT, r, Rect2(from, r.size * 2.0), Color(tone, tone, tone))
	if lit:
		shine(on, r, minf(0.62, tone * (0.42 if sunk else 0.75)))
	var rim := RIM_BIG if big else RIM
	if sunk: # its edge is under the others: only a shadow falls on it
		on.draw_rect(Rect2(r.position, Vector2(r.size.x, 7)), Color(0, 0, 0, 0.35))
		bevel(on, r, true)
		return
	if not _rims.has(rim):
		var box := StyleBoxTexture.new()
		box.texture = rim
		box.set_texture_margin_all(64.0 if big else 22.0)
		box.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		box.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE_FIT
		_rims[rim] = box
	on.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * 0.5) # twice as fine, for big screens
	on.draw_style_box(_rims[rim], Rect2(r.position * 2.0, r.size * 2.0))
	on.draw_set_transform(Vector2.ZERO)
	bevel(on, r)
	if lit: # the pressed edge catches the same light, only harder
		shine(on, Rect2(r.position, Vector2(r.size.x, 1.5)), minf(1.0, tone * 1.6))

## The light lying across a plate. It belongs to the room and not to the plate, so it
## runs on from one to the next; and it slides a little as you move the mouse.
static func shine(on: CanvasItem, r: Rect2, much: float) -> void:
	var from := Vector2(r.position.x * 0.8 + r.position.y * 0.35 - MenuRows.pointer.x * 0.10, r.position.y * 2.0)
	on.draw_texture_rect_region(SHEEN, r, Rect2(from, r.size * Vector2(0.8, 2.0)), Color(1, 1, 1, much))

## A pressed edge: a hard line of light along the top and left, dark along the others,
## and a softer slope inside it. Or the other way about.
static func bevel(on: CanvasItem, r: Rect2, sunk := false, wide := 1.5) -> void:
	var lit := Color(0.92, 0.97, 1.0, 0.30)
	var dark := Color(0, 0, 0, 0.7)
	var a := dark if sunk else lit
	var b := Color(lit, 0.16) if sunk else dark
	for step in 2:
		on.draw_rect(Rect2(r.position, Vector2(r.size.x, wide)), a)
		on.draw_rect(Rect2(r.position + Vector2(0, wide), Vector2(wide, r.size.y - wide)), Color(a, a.a * 0.7))
		on.draw_rect(Rect2(r.position.x, r.end.y - wide, r.size.x, wide), b)
		on.draw_rect(Rect2(r.end.x - wide, r.position.y, wide, r.size.y - wide), Color(b, b.a * 0.8))
		r = r.grow(-wide)
		a.a *= 0.3
		b.a *= 0.35

## `px` across, in every corner. The picture is bigger: it has the stain round it.
static func bolts(on: CanvasItem, r: Rect2, inset := 13.0, px := 12.0) -> void:
	px *= 1.75
	for x: float in [r.position.x + inset, r.end.x - inset]:
		for y: float in [r.position.y + inset, r.end.y - inset]:
			on.draw_texture_rect(BOLT, Rect2(x - px / 2, y - px / 2, px, px), false)

## A cabinet door: what a whole menu is mounted on.
static func panel(on: CanvasItem, r: Rect2, tone := 0.42, kind := 3) -> void:
	plate(on, r, tone, kind, false, true)
	var seam := r.grow(-7.0)
	on.draw_rect(seam, Color(0, 0, 0, 0.45), false, 1.5)
	on.draw_rect(Rect2(seam.position + Vector2.ONE * 1.5, seam.size), Color(0.9, 0.95, 1, 0.09), false, 1.0)
	bolts(on, r, 14.0)

## The steel round a screen, drawn before what is on it.
static func housing(on: CanvasItem, r: Rect2, wide := 18.0) -> void:
	var out := r.grow(wide)
	plate(on, out, 0.6, 5, false, true)
	bolts(on, out, wide * 0.5 - 1.0, 10.0)
	on.draw_rect(r.grow(3.0), Color(0.02, 0.02, 0.02))
	bevel(on, r.grow(3.0), true, 1.5)

## Letters sprayed through a stencil, a long time ago. `under` is what shows where
## the paint has gone.
static func stencil(on: CanvasItem, p: Vector2, text: String, px := 26, col := BONE, under := Color(0.2, 0.2, 0.2), kind := 0) -> void:
	if col.get_luminance() < 0.2: # cut into the steel: the lower lip of each letter shines
		on.draw_string(HEAD, p + Vector2(0.5, 1.2), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.9, 0.95, 1.0, 0.45))
	on.draw_string(HEAD, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)
	var s := HEAD.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px)
	under.a *= clampf((px - 10) / 38.0, 0.12, 1.0) # small letters have to stay readable
	_scar(on, Rect2(p.x, p.y - px * 0.78, s.x, px * 0.84), under, kind + text.length() * 7)

static func _scar(on: CanvasItem, r: Rect2, under: Color, kind: int) -> void:
	if on.texture_repeat != CanvasItem.TEXTURE_REPEAT_ENABLED:
		on.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	on.draw_texture_rect_region(WEAR, r, Rect2(Vector2((kind * 131) % 512, (kind * 77) % 512), r.size * 1.6), Color(under * 2.0, under.a))

## Big stencilled words across the middle of the screen.
static func banner(on: CanvasItem, y: float, wide: float, text: String, px: int, col: Color, under := Color.BLACK) -> void:
	var x := (wide - wide_of(text, px, HEAD)) / 2
	on.draw_string_outline(HEAD, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 6 + px / 8, Color(0, 0, 0, col.a * 0.8))
	stencil(on, Vector2(x, y), text, px, col, Color(under, col.a * 0.85), px)

## A sentence in the middle of the screen, typed.
static func typed(on: CanvasItem, y: float, wide: float, text: String, px: int, col: Color) -> void:
	on.draw_string_outline(BODY, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, wide, px, 8, Color(0, 0, 0, col.a * 0.8))
	on.draw_string(BODY, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, wide, px, col)

static func wide_of(text: String, px: int, font: Font = BODY) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x

## A strip of masking tape with something written on it.
static func tape(on: CanvasItem, p: Vector2, text: String, px := 15) -> void:
	var w := wide_of(text, px) + 22.0
	var h := px + 9.0
	var pts := PackedVector2Array([p + Vector2(2, 0), p + Vector2(w - 3, 1.5), p + Vector2(w, 5), p + Vector2(w - 3, h * 0.45), p + Vector2(w, h * 0.7), p + Vector2(w - 2, h + 1.5), p + Vector2(0, h), p + Vector2(3, h * 0.6), p + Vector2(0, h * 0.3)])
	on.draw_colored_polygon(Transform2D(0, Vector2(2, 3)) * pts, Color(0, 0, 0, 0.5))
	on.draw_colored_polygon(pts, TAPE)
	_scar(on, Rect2(p + Vector2(4, 2), Vector2(w - 8, h - 2)), Color(0.23, 0.215, 0.17, 0.35), text.length())
	on.draw_string(BODY, p + Vector2(11, h * 0.5 + px * 0.36), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0.07, 0.06, 0.05))

## A little indicator behind a steel ring.
static func lamp(on: CanvasItem, c: Vector2, lit: float, r := 6.0, col := BLOOD) -> void:
	if lit > 0.0:
		for i in 4:
			on.draw_circle(c, r * (1.6 + i * 0.7), Color(col, 0.11 * lit))
	on.draw_circle(c, r + 2.0, Color(0.03, 0.03, 0.03))
	on.draw_circle(c, r, Color(0.12, 0.035, 0.03).lerp(col * 1.5, lit))
	on.draw_circle(c - Vector2(r, r) * 0.3, r * 0.28, Color(1, 0.8, 0.7, 0.12 + 0.5 * lit))

## A mechanical fader: a slot, marks at every quarter, and a grip to push along.
static func fader(on: CanvasItem, t: Rect2, v: float, chosen: bool) -> void:
	for i in 21:
		var x := t.position.x + t.size.x * i / 20.0
		var long := 7.0 if i % 5 == 0 else 3.5
		on.draw_rect(Rect2(x - 0.75, t.get_center().y - 6 - long, 1.5, long), Color(0.04, 0.04, 0.035, 0.9) if not chosen else Color(BONE, 0.75))
	on.draw_rect(t.grow_individual(5, 1, 5, 1), Color(0.02, 0.02, 0.02))
	bevel(on, t.grow_individual(5, 1, 5, 1), true, 1.0)
	on.draw_rect(Rect2(t.position + Vector2(0, 1), Vector2(t.size.x * v, t.size.y - 2)), Color(BLOOD, 0.9) if chosen else Color(0.34, 0.35, 0.35))
	var grip := Rect2(t.position.x + t.size.x * v - 6, t.get_center().y - 11, 12, 22)
	plate(on, grip, 0.95 if chosen else 0.7, 2)
	for x: float in [-3.0, 3.0]:
		on.draw_rect(Rect2(grip.get_center().x + x - 0.75, grip.position.y + 4, 1.5, grip.size.y - 8), Color(0, 0, 0, 0.55))
	on.draw_rect(Rect2(grip.get_center().x - 1, grip.position.y + 2, 2, grip.size.y - 4), BLOOD * 1.4 if chosen else Color(0.05, 0.05, 0.05))

## A breaker: the lever lies to the right when it is on.
static func breaker(on: CanvasItem, r: Rect2, closed: bool, chosen: bool) -> void:
	on.draw_rect(r, Color(0.03, 0.03, 0.03))
	bevel(on, r, true, 2.0)
	var half := r.size.x / 2
	var lever := Rect2(r.position + Vector2(half if closed else 3.0, 3), Vector2(half - 3, r.size.y - 6))
	var bare := Rect2(r.position + Vector2(3.0 if closed else half, 3), lever.size)
	var word := "ON" if closed else "OFF"
	on.draw_string(HEAD, Vector2(bare.position.x, bare.get_center().y + 5), word, HORIZONTAL_ALIGNMENT_CENTER, bare.size.x, 14, Color(0.80, 0.20, 0.13) if closed else FADED)
	plate(on, lever, 0.9 if chosen else 0.65, 4)
	for i in 3:
		on.draw_rect(Rect2(lever.get_center().x - 7 + i * 6, lever.position.y + 4, 2, lever.size.y - 8), Color(0, 0, 0, 0.5))

static func keycap_wide(text: String, h: float, px: int) -> float:
	return maxf(h, wide_of(text, px, DIAL) + px * 1.1)

## The cap of a key. Returns how wide it came out.
static func keycap(on: CanvasItem, p: Vector2, text: String, h := 26.0, px := 16, col := Color(0.02, 0.02, 0.02), tone := 1.1) -> float:
	var w := keycap_wide(text, h, px)
	on.draw_rect(Rect2(p, Vector2(w, h)), Color(0.025, 0.025, 0.025))
	plate(on, Rect2(p + Vector2(1.5, 0), Vector2(w - 3, h - 4)), tone, text.length() + 1, false)
	on.draw_string(DIAL, p + Vector2(0, (h - 4) / 2 + px * 0.34), text, HORIZONTAL_ALIGNMENT_CENTER, w, px, col)
	return w

## A dark slot to type into.
static func entry(line: LineEdit) -> void:
	var well := StyleBoxFlat.new()
	well.bg_color = Color(0.02, 0.022, 0.02)
	well.border_color = Color(0, 0, 0)
	well.set_border_width_all(2)
	well.border_width_bottom = 1
	well.set_content_margin_all(8)
	for id: String in ["normal", "focus", "read_only"]:
		line.add_theme_stylebox_override(id, well)
	line.add_theme_font_override("font", DIAL)
	line.add_theme_font_size_override("font_size", 20)
	line.add_theme_color_override("font_color", BONE)
	line.add_theme_color_override("font_placeholder_color", FADED)
	line.add_theme_color_override("caret_color", BLOOD * 1.6)
