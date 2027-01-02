class_name FeatsUI
extends Control
## Everything there is to achieve, in two columns, with what you have lit up. Opened from
## the title. It scrolls by whole rows if there are more than fit. The plates at the top, or
## Tab, turn to its other page: the items, which ItemsUI sees to.

enum Page { FEATS, ITEMS }

const CELL := Vector2(524, 48)
const PITCH := 54.0
const ICON := 40.0
const TEXT := 58.0 ## where the words begin on a plate
const COLUMNS := 2
const BELOW := 74.0 ## for what the game says about it, and the last row
const BACK := Vector2(160, 28)
const BAR := 8.0 ## the scroll bar
const PAGES: Array[String] = ["ACHIEVEMENTS", "ITEMS"]
const PAGE_PX := 24
const PAGE_TALL := 42.0

var game: Game
var choice := 0
var top := 0 ## the first row that shows
var page := Page.FEATS
var items := ItemsUI.new()
var _mouse := Vector2.ZERO

func _ready() -> void:
	visible = false
	add_child(items)
	items.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

func open() -> void:
	visible = true
	page = Page.FEATS
	choice = 0
	top = 0
	_mouse = MenuRows.pointer

func close() -> void:
	visible = false
	items.close()

func turn_to(p: Page) -> void:
	if p == page:
		return
	page = p
	if page == Page.ITEMS:
		items.open()
		items.sync(_inner())
	else:
		items.close()
	_mouse = MenuRows.pointer
	_point()
	MenuRows.tick(self, "key")

## How many rows there are, and how many of them fit.
static func rows() -> int:
	return ceili(Achievements.ALL.size() / float(COLUMNS))

func shown() -> int:
	return clampi(int((size.y - Style.MARGIN * 2 - Style.PAD * 2 - MenuRows.HEAD_TALL - 14 - BELOW) / PITCH), 1, rows())

func _sheet() -> Rect2:
	return MenuRows.sheet(size, MenuRows.left(size), Vector2(CELL.x * COLUMNS + Style.GAP * 2 + (BAR + Style.GAP if shown() < rows() else 0.0), MenuRows.HEAD_TALL + 14 + shown() * PITCH + BELOW))

## The plate of a page, where others have their name.
func _plate(p: int) -> Rect2:
	var at := _sheet().position + Vector2(Style.PAD, Style.PAD)
	for i in p:
		at.x += _plate_wide(i) + Style.GAP
	return Rect2(at, Vector2(_plate_wide(p), PAGE_TALL))

func _plate_wide(p: int) -> float:
	return MenuRows.width(PAGES[p], PAGE_PX, Style.HEAD) + MenuRows.IN * 2 + MenuRows.IN_LIT

## What is left for a page between the plates and the last row.
func _inner() -> Rect2:
	var on := _sheet()
	var from := on.position + Vector2(Style.PAD, Style.PAD + MenuRows.HEAD_TALL)
	return Rect2(from, Vector2(on.end.x - Style.PAD - from.x, _row(Achievements.ALL.size()).position.y - 12 - from.y))

func _is_back(i: int) -> bool:
	return i == Achievements.ALL.size()

## Where a plate is; with no size while it is scrolled away.
func _row(i: int) -> Rect2:
	var on := _sheet()
	if _is_back(i):
		return Rect2(Vector2(on.position.x + Style.PAD, on.end.y - Style.PAD - BACK.y + 4), BACK)
	var at := i / COLUMNS - top
	if at < 0 or at >= shown():
		return Rect2()
	return Rect2(on.position + Vector2(Style.PAD + i % COLUMNS * (CELL.x + Style.GAP * 2), Style.PAD + MenuRows.HEAD_TALL + 14 + at * PITCH), CELL)

func _process(_dt: float) -> void:
	if not visible:
		return
	if game.state != Game.State.MENU:
		close()
		return
	if MenuRows.pointer != _mouse:
		_mouse = MenuRows.pointer
		_point()
	if page == Page.ITEMS:
		items.sync(_inner())
	queue_redraw()

func _point() -> void:
	if page == Page.ITEMS:
		if _row(Achievements.ALL.size()).has_point(_mouse) and not items.reading:
			items.move_to(items.back())
		else:
			items.point(_mouse)
		return
	for i in Achievements.ALL.size() + 1:
		if _row(i).has_point(_mouse) and i != choice:
			_move_to(i)

func _move_to(i: int) -> void:
	if i == choice:
		return
	choice = i
	if not _is_back(i):
		top = clampi(top, i / COLUMNS - shown() + 1, i / COLUMNS)
	MenuRows.tick(self)

func _step(d: Vector2i) -> void:
	var n := Achievements.ALL.size()
	if d.x != 0:
		var across := choice % COLUMNS + d.x
		if not _is_back(choice) and across >= 0 and across < COLUMNS and choice + d.x < n:
			_move_to(choice + d.x)
	elif _is_back(choice):
		_move_to(0 if d.y > 0 else (rows() - 1) * COLUMNS)
	elif choice + d.y * COLUMNS < 0:
		_move_to(n)
	elif choice / COLUMNS + d.y >= rows():
		_move_to(n)
	else:
		_move_to(mini(choice + d.y * COLUMNS, n - 1))

func _scroll(by: int) -> void:
	top = clampi(top + by, 0, rows() - shown())
	_mouse = MenuRows.pointer
	_point()

func _unhandled_input(e: InputEvent) -> void:
	if not visible or not (e is InputEventKey or e is InputEventMouseButton):
		return
	get_viewport().set_input_as_handled() # nothing behind this page hears of it
	var n := Achievements.ALL.size()
	var on_back := items.reading != "" or items.choice == items.back() if page == Page.ITEMS else _is_back(choice)
	if e.is_action_pressed("pause") or MenuRows.enter(e) and on_back or MenuRows.click(e) and _row(n).has_point(MenuRows.pointer):
		if items.reading:
			items.put_down()
			return
		MenuRows.tick(self, "key")
		close()
	elif items.reading:
		items.hear(e)
	elif e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_TAB:
		turn_to(Page.FEATS if page == Page.ITEMS else Page.ITEMS)
	elif MenuRows.click(e) and range(PAGES.size()).any(func(p: int) -> bool: return _plate(p).has_point(MenuRows.pointer)):
		turn_to(Page.FEATS if _plate(Page.FEATS).has_point(MenuRows.pointer) else Page.ITEMS)
	elif page == Page.ITEMS:
		items.hear(e)
	elif e is InputEventMouseButton and e.pressed and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		_scroll(1 if e.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1)
	elif MenuRows.way(e) != Vector2i.ZERO:
		_step(MenuRows.way(e))

## What it opens, in few words. Empty for most.
static func opens(id: String) -> String:
	var all := Profiles.granted_by(id)
	return "Opens " + " and ".join(all) if all else ""

func _draw() -> void:
	var on := _sheet()
	var there := page == Page.ITEMS
	MenuRows.door(self, size, on, Loot.name_of(items.reading).to_upper())
	if not items.reading:
		for p in PAGES.size():
			_draw_plate(p)
		var tally := "%d / %d" % ([ItemsUI.found(), items.back()] if there else [Feats.count(), Achievements.ALL.size()])
		MenuRows.words(self, Vector2(on.end.x - Style.PAD - MenuRows.width(tally, 28, Style.DIAL), on.position.y + Style.PAD + 32), tally, 28, MenuRows.PALE, Style.DIAL)
	var back := _row(Achievements.ALL.size())
	var help := "Arrows or mouse to look     [Tab] items     [Esc] back"
	if items.reading:
		help = "[Esc] back" if items.lines.size() <= items.fits() else "Arrows or wheel to read on     [Esc] back"
	elif there:
		help = "Arrows or mouse to look     [Tab] achievements     [Esc] back"
		if ItemsUI.found() < items.back():
			var where := "Only on CONTRACTED runs"
			MenuRows.words(self, Vector2(on.end.x - Style.PAD - MenuRows.width(where, Style.SMALL), back.end.y - 9), where, Style.SMALL, MenuRows.NOTE)
	else:
		_draw_list(on, back)
	MenuRows.row(self, back, "Back", items.reading != "" or items.choice == items.back() if there else _is_back(choice), "", -1.0, 17)
	MenuRows.words(self, Vector2(back.end.x + Style.PAD, back.end.y - 9), Pad.says(help), Style.SMALL, MenuRows.NOTE)

## The page that is open is pushed in, with its lamp lit.
func _draw_plate(p: int) -> void:
	var r := _plate(p)
	var at := r.position + Vector2(MenuRows.IN, r.size.y / 2 + PAGE_PX * 0.35)
	if p == page:
		draw_rect(r, Color(0.01, 0.01, 0.01))
		Style.plate(self, r.grow(-2.0), 0.30, p + 2, true)
		Style.lamp(self, r.position + Vector2(MenuRows.IN + 2, r.size.y / 2), 1.0, 6.0)
		Style.stencil(self, at + Vector2(MenuRows.IN_LIT, 1), PAGES[p], PAGE_PX, Style.BONE, Color(0.14, 0.13, 0.12), p)
	else:
		Style.plate(self, r, 0.95 if r.has_point(MenuRows.pointer) else 0.79, p + 2)
		Style.stencil(self, at + Vector2(MenuRows.IN_LIT / 2, 0), PAGES[p], PAGE_PX, Color(0.03, 0.03, 0.03), Color(0.5, 0.51, 0.52), p)

func _draw_list(on: Rect2, back: Rect2) -> void:
	for i in Achievements.ALL.size():
		if _row(i).has_area():
			_cell(_row(i), i)
	if shown() < rows():
		var bar := Rect2(on.end.x - Style.PAD - BAR, _row(top * COLUMNS).position.y, BAR, shown() * PITCH - Style.GAP)
		draw_rect(bar, Color(0.02, 0.02, 0.02))
		Style.bevel(self, bar, true, 1.0)
		Style.plate(self, Rect2(bar.position + Vector2(0, bar.size.y * top / rows()), Vector2(BAR, bar.size.y * shown() / rows())), 0.8, 2)
	if _is_back(choice):
		return
	var id: String = Achievements.ALL[choice][0]
	var said: String = Achievements.ALL[choice][3]
	var ink := MenuRows.AMBER if Feats.has(id) else MenuRows.PALE
	if Feats.has(id):
		said += "     " + Time.get_date_string_from_unix_time(Feats.done[id])
	MenuRows.words(self, Vector2(on.position.x + Style.PAD + 2, back.position.y - 13), said, 17, ink)
	var gift := opens(id)
	if gift:
		MenuRows.words(self, Vector2(on.end.x - Style.PAD - MenuRows.width(gift, 17), back.position.y - 13), gift, 17, ink)

## One that you have is bare steel with its lamp lit. The others are still in the dark.
func _cell(r: Rect2, i: int) -> void:
	var a := Achievements.ALL[i]
	var mine := Feats.has(a[0])
	var lit := i == choice
	Style.plate(self, r, 0.30 if lit else 0.79 if mine else 0.34, i * 5 + 1, lit)
	if lit:
		draw_rect(Rect2(r.position, Vector2(3, r.size.y)), Style.BLOOD * 1.4)
	FeatIcons.well(self, Rect2(r.position + Vector2(8, (r.size.y - ICON) / 2), Vector2.ONE * ICON), a[0], mine)
	var bright := lit or not mine
	Style.stencil(self, r.position + Vector2(TEXT, 21), a[1], 17, (Style.BONE if mine or lit else MenuRows.DIM) if bright else Color(0.03, 0.03, 0.03), Color(0.14, 0.13, 0.12) if bright else Color(0.5, 0.51, 0.52), i)
	if bright:
		MenuRows.words(self, r.position + Vector2(TEXT, 39), a[2], Style.SMALL, MenuRows.PALE if lit else MenuRows.DIM)
	else:
		MenuRows.etched(self, r.position + Vector2(TEXT, 39), a[2], Style.SMALL, false)
	Style.lamp(self, Vector2(r.end.x - 16, r.position.y + 15), 1.0 if mine else 0.0, 4.5, Color(0.25, 0.5, 0.2))
