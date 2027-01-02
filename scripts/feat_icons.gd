class_name FeatIcons
## The pictures of the achievements, one function for each, named like its id. They draw in a
## square from -20 to 20 with two paints: `i` for most of it, `h` for the one thing that matters.

const BONE := Color(0.80, 0.79, 0.73)
const DARK := Color(0.27, 0.28, 0.28) ## not earned yet
const RED := Color(0.86, 0.20, 0.12)
const AMBER := Color(0.92, 0.62, 0.20)
const TEAL := Color(0.40, 0.82, 0.78)
const GREEN := Color(0.45, 0.85, 0.50)
const HOT := {"certified": GREEN, "mawson": TEAL, "overstimulated": AMBER, "smell": GREEN, "cooling": TEAL, "progress": AMBER, "plan": TEAL, "blueprints": TEAL,
	"back": GREEN, "keep": AMBER, "tundra": TEAL, "undetected": TEAL, "echolocation": TEAL, "ethical": AMBER, "o2": TEAL} ## the rest are red

## A dark recess with the picture in it.
static func well(on: CanvasItem, r: Rect2, id: String, earned: bool) -> void:
	on.draw_rect(r, Color(0.022, 0.024, 0.023))
	on.draw_set_transform(r.get_center(), 0.0, Vector2.ONE * r.size.x / 46.0)
	var me: GDScript = load("res://scripts/feat_icons.gd")
	me.call(id, on, BONE if earned else DARK, HOT.get(id, RED) if earned else DARK * 1.25)
	on.draw_set_transform(Vector2.ZERO)
	Style.bevel(on, r, true, 1.5)

# --- Strokes ---

static func _line(c: CanvasItem, pts: Array, col: Color, w := 2.5) -> void:
	c.draw_polyline(PackedVector2Array(pts.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]))), col, w, true)

static func _fill(c: CanvasItem, pts: Array, col: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array(pts.map(func(p: Array) -> Vector2: return Vector2(p[0], p[1]))), col)

static func _box(c: CanvasItem, x: float, y: float, w: float, h: float, col: Color, line := 0.0) -> void:
	if line > 0.0:
		c.draw_rect(Rect2(x, y, w, h), col, false, line)
	else:
		c.draw_rect(Rect2(x, y, w, h), col)

static func _dot(c: CanvasItem, x: float, y: float, r: float, col: Color) -> void:
	c.draw_circle(Vector2(x, y), r, col, true, -1.0, true)

static func _arc(c: CanvasItem, x: float, y: float, r: float, from: float, to: float, col: Color, w := 2.5) -> void:
	c.draw_arc(Vector2(x, y), r, deg_to_rad(from), deg_to_rad(to), 28, col, w, true)

static func _oval(c: CanvasItem, x: float, y: float, rx: float, ry: float, col: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array(range(24).map(func(k: int) -> Vector2: return Vector2(x + cos(TAU * k / 24.0) * rx, y + sin(TAU * k / 24.0) * ry))), col)

## The lidar from the side, pointing left, its grip at (x, y).
static func _scanner(c: CanvasItem, x: float, y: float, col: Color) -> void:
	_box(c, x - 13, y - 9, 24, 9, col)
	_box(c, x - 17, y - 7, 3, 5, col)
	_fill(c, [[x + 1, y + 1], [x + 7, y + 1], [x + 9, y + 11], [x + 3, y + 11]], col)
	_line(c, [[x - 4, y + 1], [x - 4, y + 5], [x + 1, y + 5]], col, 1.5)
	_box(c, x - 6, y - 12, 10, 2, col)

# --- The pictures ---

## A certificate with a seal
static func certified(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -17, -14, 34, 24, i, 2.5)
	for k in 3:
		_box(c, -12, -8 + k * 5, [24, 18, 10][k], 2, i)
	_fill(c, [[6, 8], [9, 19], [11, 16], [13, 19], [15, 8]], h)
	_dot(c, 10.5, 6, 6, h)

## A nought under a small roof
static func zero(c: CanvasItem, i: Color, h: Color) -> void:
	_line(c, [[-19, -6], [0, -18], [19, -6]], i, 3.0)
	var ring := PackedVector2Array(range(29).map(func(k: int) -> Vector2: return Vector2(cos(TAU * k / 28.0) * 7.5, 5 + sin(TAU * k / 28.0) * 11.0)))
	c.draw_polyline(ring, h, 5.0, true)

## A snow crystal
static func mawson(c: CanvasItem, i: Color, h: Color) -> void:
	for k in 6:
		var d := Vector2.UP.rotated(TAU * k / 6.0)
		c.draw_line(Vector2.ZERO, d * 18, i, 2.5, true)
		for s: float in [-0.9, 0.9]:
			c.draw_line(d * 10, d * 10 + d.rotated(s) * 6, i, 2.0, true)
	_dot(c, 0, 0, 4, h)

## A crank on its wheel
static func progress(c: CanvasItem, i: Color, h: Color) -> void:
	for k in 8:
		var d := Vector2.UP.rotated(TAU * k / 8.0)
		c.draw_line(Vector2(-4, 4) + d * 9, Vector2(-4, 4) + d * 14, i, 5.0)
	_arc(c, -4, 4, 9, 0, 360, i, 4.0)
	_line(c, [[-4, 4], [12, -12]], h, 4.0)
	_dot(c, -4, 4, 3.5, h)
	_dot(c, 13, -13, 5, h)

## A great many rooms, and one of you
static func alone(c: CanvasItem, i: Color, h: Color) -> void:
	for x in 4:
		for y in 4:
			if Vector2i(x, y) == Vector2i(2, 1):
				continue
			_box(c, -18 + x * 9.4, -18 + y * 9.4, 7.6, 7.6, i)
	_dot(c, 4.6, -4.8, 3.6, h)

## Lightning, with five strokes under it
static func overstimulated(c: CanvasItem, i: Color, h: Color) -> void:
	_fill(c, [[4, -19], [-9, 1], [-1, 1], [-4, 12], [9, -7], [1, -7]], h)
	for k in 5:
		_box(c, -15 + k * 7, 15, 3, 5, i)

## Something rises from it
static func smell(c: CanvasItem, i: Color, h: Color) -> void:
	for k in 3:
		var pts := PackedVector2Array()
		for s in 15:
			pts.append(Vector2(-10 + k * 10 + sin(s * 0.75 + k) * 2.6, 5 - s * 1.65))
		c.draw_polyline(pts, h, 2.5, true)
	_fill(c, [[-17, 10], [17, 10], [12, 18], [-12, 18]], i) # a jaw, and its teeth
	for k in 5:
		_fill(c, [[-15 + k * 6.4, 11], [-10.6 + k * 6.4, 11], [-12.8 + k * 6.4, 4.5]], i)

## A horn with a crack through it
static func address(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -18, -5, 8, 10, i)
	_fill(c, [[-9, -5], [8, -15], [8, 15], [-9, 5]], i)
	_line(c, [[-2, -18], [3, -7], [-4, 0], [4, 7], [-1, 18]], Color(0.022, 0.024, 0.023), 6.0)
	_line(c, [[-2, -18], [3, -7], [-4, 0], [4, 7], [-1, 18]], h, 2.5)
	_line(c, [[13, -8], [19, -12]], i, 2.0)
	_line(c, [[14, 0], [20, 0]], i, 2.0)
	_line(c, [[13, 8], [19, 12]], i, 2.0)

## A thermometer, low
static func cooling(c: CanvasItem, i: Color, h: Color) -> void:
	_arc(c, -5, -13, 5, 180, 360, i)
	_line(c, [[-10, -13], [-10, 5]], i)
	_line(c, [[0, -13], [0, 5]], i)
	_arc(c, -5, 11, 8, -50, 230, i)
	_dot(c, -5, 11, 5, h)
	_box(c, -6.5, 0, 3, 10, h)
	for k in 3:
		_box(c, 5, -13 + k * 7, [11, 7, 11][k], 2.2, i)

## A rat
static func ratman(c: CanvasItem, i: Color, h: Color) -> void:
	_oval(c, 2, 4, 12, 8, i)
	_fill(c, [[-4, -3], [-19, 7], [-17, 10], [-4, 11]], i)
	_dot(c, -6, -4, 4.5, i)
	_line(c, [[13, 7], [19, 4], [18, -5], [12, -10]], i, 2.0)
	for x: float in [-7, 7]:
		_line(c, [[x, 10], [x - 2, 15], [x - 5, 15]], i, 2.0)
	_dot(c, -11, 4, 1.9, h)

## A heart with a door in it
static func love(c: CanvasItem, i: Color, h: Color) -> void:
	_heart(c, Vector2(0, 0), 1.0, h)
	_box(c, -5, -3, 10, 12, Color(0.022, 0.024, 0.023))
	_box(c, -3.5, -1.5, 7, 10.5, i)
	_dot(c, 1.6, 4, 1.1, Color(0.022, 0.024, 0.023))

static func _heart(c: CanvasItem, at: Vector2, s: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 32:
		var a := TAU * k / 32.0
		pts.append(at + Vector2(16 * pow(sin(a), 3), -(13 * cos(a) - 5 * cos(2 * a) - 2 * cos(3 * a) - cos(4 * a))) * s * 1.1)
	c.draw_colored_polygon(pts, col)

## Every room filled in
static func plan(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -18, -16, 36, 32, h * Color(1, 1, 1, 0.35))
	_box(c, -18, -16, 36, 32, i, 2.5)
	_line(c, [[-4, -16], [-4, -4]], i)
	_line(c, [[-18, 3], [-8, 3]], i)
	_line(c, [[-4, 16], [-4, 3], [6, 3]], i)
	_line(c, [[18, -3], [8, -3], [8, -16]], i)
	for p: Array in [[-11, -7], [2, -9], [13, -9], [-11, 10], [7, 10]]:
		_dot(c, p[0], p[1], 2.0, h)

## An old sheet with next to nothing on it
static func blueprints(c: CanvasItem, i: Color, h: Color) -> void:
	_line(c, [[-16, -18], [7, -18], [16, -9], [16, 18], [-16, 18], [-16, -18]], i)
	_line(c, [[7, -18], [7, -9], [16, -9]], i)
	_box(c, -10, 5, 9, 8, h)
	for k in 3:
		_box(c, 2 + k * 4.5, 8, 2.5, 2, i)
		_box(c, -6.5, 1 - k * 4.5, 2, 2.5, i)

## Somebody in the tank
static func back(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -13, -19, 26, 5, i)
	_box(c, -13, 14, 26, 5, i)
	_line(c, [[-10, -14], [-10, 14]], i)
	_line(c, [[10, -14], [10, 14]], i)
	_dot(c, 0, -7, 3.6, h)
	_fill(c, [[-5, -2], [5, -2], [3.2, 6], [3, 13], [-3, 13], [-3.2, 6]], h)

## A collar with its tag
static func cecil(c: CanvasItem, i: Color, h: Color) -> void:
	var ring := PackedVector2Array(range(33).map(func(k: int) -> Vector2: return Vector2(cos(TAU * k / 32.0) * 16, -6 + sin(TAU * k / 32.0) * 9)))
	c.draw_polyline(ring, i, 5.0, true)
	for a: float in [0.35, 0.95, 2.2, 2.8]:
		c.draw_circle(Vector2(cos(a) * 16, -6 + sin(a) * 9), 1.4, Color(0.022, 0.024, 0.023))
	_line(c, [[0, 3], [0, 8]], i, 2.0)
	_dot(c, 0, 13, 6.2, h)
	_box(c, -2.5, 12.2, 5, 1.8, Color(0.022, 0.024, 0.023))

## The lidar on its cradle
static func keep(c: CanvasItem, i: Color, h: Color) -> void:
	_scanner(c, 2, -5, h)
	_line(c, [[-15, 4], [-11, 9], [13, 9], [17, 4]], i, 3.0)
	_line(c, [[1, 9], [1, 17]], i, 4.0)
	_line(c, [[-10, 18], [12, 18]], i, 3.0)

## A battery with a heart
static func radaro(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -12, -13, 24, 32, i, 3.0)
	_box(c, -5, -19, 10, 5, i)
	_heart(c, Vector2(0, 3), 0.5, h)

## The way out, open, and the wind in it
static func tundra(c: CanvasItem, i: Color, h: Color) -> void:
	_line(c, [[-16, 18], [-16, -17], [1, -17], [1, 18]], i, 3.0)
	_fill(c, [[1, -17], [11, -12], [11, 19], [1, 18]], i)
	for k in 3:
		var y := -9.0 + k * 9
		_line(c, [[-20, y + 1], [-12, y - 2], [-5, y + 1], [-1, y - 1]], h, 2.0)

## The lidar, struck out
static func undetected(c: CanvasItem, i: Color, h: Color) -> void:
	_scanner(c, 3, 2, i)
	_line(c, [[-17, 15], [17, -15]], Color(0.022, 0.024, 0.023), 6.0)
	_line(c, [[-17, 15], [17, -15]], h, 2.5)

## An ear
static func echolocation(c: CanvasItem, i: Color, h: Color) -> void:
	_arc(c, -4, -6, 11, 150, 395, i, 3.5)
	_line(c, [[5, 1], [1, 8], [0, 14], [-5, 18], [-10, 15]], i, 3.5)
	_arc(c, -4, -5, 5, 170, 380, i, 2.5)
	_arc(c, 2, -3, 11, -45, 35, h, 2.5)
	_arc(c, 2, -3, 16.5, -45, 35, h, 2.5)

## Scales
static func ethical(c: CanvasItem, i: Color, h: Color) -> void:
	_line(c, [[0, -17], [0, 16]], i, 3.0)
	_line(c, [[-9, 17], [9, 17]], i, 3.0)
	_line(c, [[-14, -11], [14, -11]], i, 2.5)
	for s: float in [-1.0, 1.0]:
		_line(c, [[s * 14 - 5, 4], [s * 14, -11], [s * 14 + 5, 4]], i, 1.5)
		_fill(c, [[s * 14 - 6, 4], [s * 14 + 6, 4], [s * 14 + 3, 9], [s * 14 - 3, 9]], h)

## Lungs
static func o2(c: CanvasItem, i: Color, h: Color) -> void:
	_line(c, [[0, -19], [0, -7]], i, 4.0)
	_line(c, [[-5, 0], [0, -7], [5, 0]], i, 2.5)
	for s: float in [-1.0, 1.0]:
		_fill(c, [[s * 4, -6], [s * 10, -11], [s * 16, -2], [s * 18, 10], [s * 15, 17], [s * 5, 12], [s * 4, 4]], h)

# --- To be drawn ---

static func hired(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -14, -14, 28, 28, i, 2.5)
	_dot(c, 0, 0, 5, h)

static func contractor(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -14, -14, 28, 28, i, 2.5)
	_dot(c, 0, 0, 5, h)

static func spyware(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -14, -14, 28, 28, i, 2.5)
	_dot(c, 0, 0, 5, h)

static func collector(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -14, -14, 28, 28, i, 2.5)
	_dot(c, 0, 0, 5, h)

static func unaided(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -14, -14, 28, 28, i, 2.5)
	_dot(c, 0, 0, 5, h)

static func itsme(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -14, -14, 28, 28, i, 2.5)
	_dot(c, 0, 0, 5, h)

static func nobody(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -14, -14, 28, 28, i, 2.5)
	_dot(c, 0, 0, 5, h)

static func forbidden(c: CanvasItem, i: Color, h: Color) -> void:
	_box(c, -14, -14, 28, 28, i, 2.5)
	_dot(c, 0, 0, 5, h)
