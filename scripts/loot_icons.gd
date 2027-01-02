class_name LootIcons
## Small pictures of the valuables, one function for each, named like its id. They draw in a
## square from -20 to 20, as FeatIcons does, and the notes about them at the end of a run.

const INK := Color(0.74, 0.73, 0.67)
const HOT := Color(0.94, 0.60, 0.20)

static func draw(on: CanvasItem, id: String, at: Vector2, px: float, shade := 1.0) -> void:
	on.draw_set_transform(at, 0.0, Vector2.ONE * px / 40.0)
	var me: GDScript = load("res://scripts/loot_icons.gd")
	me.call(id, on, Color(INK, shade), Color(HOT, shade))
	on.draw_set_transform(Vector2.ZERO)

static func documents(c: CanvasItem, i: Color, h: Color) -> void:
	FeatIcons._line(c, [[-6, -7], [-6, -12], [6, -12], [6, -7]], i, 3.0)
	FeatIcons._box(c, -17, -7, 34, 21, i, 3.0)
	FeatIcons._line(c, [[-17, 2], [17, 2]], i, 2.0)
	FeatIcons._box(c, -3, -1, 6, 6, h)

static func blood(c: CanvasItem, i: Color, h: Color) -> void:
	for x: float in [-11, 0, 11]:
		FeatIcons._box(c, x - 3.5, -4, 7, 17, h)
		FeatIcons._box(c, x - 4.5, -14, 9, 7, i)
	FeatIcons._line(c, [[-18, 4], [18, 4]], i, 2.5)
	FeatIcons._line(c, [[-18, 15], [18, 15]], i, 3.0)

static func blueprints(c: CanvasItem, i: Color, h: Color) -> void:
	FeatIcons._fill(c, [[-17, 8], [11, -17], [17, -10], [-11, 15]], i)
	FeatIcons._line(c, [[-10, 2], [-4, 9]], h, 3.0)
	FeatIcons._line(c, [[4, -10], [10, -3]], h, 3.0)

static func interface(c: CanvasItem, i: Color, h: Color) -> void:
	FeatIcons._arc(c, 0, 2, 17, 180, 360, i, 3.0)
	FeatIcons._box(c, -18, 0, 36, 11, i, 3.0)
	FeatIcons._dot(c, -8, 5.5, 6, h)
	FeatIcons._dot(c, 8, 5.5, 6, h)

static func coolant(c: CanvasItem, i: Color, h: Color) -> void:
	FeatIcons._box(c, -8, -7, 16, 24, i)
	FeatIcons._dot(c, 0, -7, 8, i)
	FeatIcons._box(c, -8, 0, 16, 7, h)
	FeatIcons._line(c, [[0, -12], [0, -18]], i, 3.0)
	FeatIcons._line(c, [[-8, -18], [8, -18]], i, 3.0)

static func tapes(c: CanvasItem, i: Color, h: Color) -> void:
	FeatIcons._arc(c, 0, 0, 16, 0, 360, i, 3.0)
	FeatIcons._dot(c, 0, 0, 4, h)
	for k in 3:
		var a := Vector2.from_angle(-PI / 2 + k * TAU / 3) * 9.5
		FeatIcons._dot(c, a.x, a.y, 3.5, i)

static func usb(c: CanvasItem, i: Color, h: Color) -> void:
	FeatIcons._box(c, -8, -4, 16, 21, i)
	FeatIcons._box(c, -5, -15, 10, 9, i, 2.5)
	FeatIcons._box(c, -4, 4, 8, 5, h)

static func pda(c: CanvasItem, i: Color, h: Color) -> void:
	FeatIcons._line(c, [[-11, -17], [5, -17], [11, -10], [11, 17], [-11, 17], [-11, -18]], i, 3.0)
	FeatIcons._line(c, [[8, -11], [0, -6], [3, 0], [-6, 7]], h, 2.0)
	FeatIcons._line(c, [[-5, 12], [5, 12]], i, 2.5)

static func drive(c: CanvasItem, i: Color, h: Color) -> void:
	FeatIcons._box(c, -17, -11, 34, 23, i, 3.0)
	for x: float in [-11, -4, 3]:
		FeatIcons._box(c, x, -5, 4, 11, i)
	FeatIcons._dot(c, 12, 5, 2.5, h)

static func collar(c: CanvasItem, i: Color, h: Color) -> void:
	FeatIcons._arc(c, 0, -2, 14, 115, 425, i, 5.0)
	FeatIcons._box(c, -6, -20, 12, 10, h)

# --- At the end ---

const SIDE := 22.0
const NAMED := 30.0 ## where the names begin, past the pictures
const MORE := "More under ACHIEVEMENTS"
const ROW := 27.0

## Where the sheet about them goes: at the bottom right, no bigger than it has to be.
static func sheet(size: Vector2, ids: Array[String], fresh: Dictionary) -> Rect2:
	var news := ids.any(func(id: String) -> bool: return fresh.has(id))
	var wide := MenuRows.width(MORE, Style.SMALL) + 10.0 if news else 0.0
	for id in ids:
		wide = maxf(wide, MenuRows.width(Loot.name_of(id), Style.SMALL) + (48.0 if fresh.has(id) else 0.0))
	var all := Vector2(wide + NAMED + SIDE * 2, ROW * ids.size() + Style.PAD + (Style.LINE if news else 0.0))
	return Rect2(size - all - Vector2.ONE * Style.MARGIN, all)

## What was brought out, by name. `fresh` has those that were found for the first time.
static func notes(on: CanvasItem, size: Vector2, ids: Array[String], fresh: Dictionary) -> void:
	if ids.is_empty():
		return
	var r := sheet(size, ids, fresh)
	Style.panel(on, r, 0.42, 11)
	for i in ids.size():
		var at := r.position + Vector2(SIDE, Style.PAD / 2.0 + ROW * i)
		draw(on, ids[i], at + Vector2(9, ROW / 2), 20.0)
		MenuRows.words(on, at + Vector2(NAMED, 18), Loot.name_of(ids[i]), Style.SMALL, MenuRows.PALE)
		if fresh.has(ids[i]):
			MenuRows.words(on, Vector2(r.end.x - SIDE - MenuRows.width("NEW", 13, Style.HEAD), at.y + 18), "NEW", 13, MenuRows.AMBER, Style.HEAD)
	if ids.any(func(id: String) -> bool: return fresh.has(id)):
		MenuRows.words(on, Vector2(r.position.x + SIDE + NAMED, r.end.y - 14), MORE, Style.SMALL, MenuRows.DIM)
