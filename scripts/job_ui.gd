class_name JobUI
extends Control
## The objectives of a CONTRACTED run on the screen: a small plate with a star for each. It
## slides in as the run begins and stays, until the key for it puts it away or brings it
## back. Away, only a star that is earned or lost slides in, for a moment. It is also beside
## the pause menu, and over the map at the end. Nobody hears it but you.

const ROW := 21.0
const IN := 11.0
const STRIP := 22.0 + Style.GAP ## the lamps for the panels are above it: see Gauges
const PX := 14
const STAR := 6.5
const CAP_PX := 10
const NEWS := 4.0 ## seconds
const SLIDE := 0.25
const WAITS := 0.5 ## before it comes in at the start, so that it is seen to
const BRASS := Color(0.78, 0.62, 0.26)

var game: Game
var away := false ## put away with the key
var news := {} ## kind -> seconds left of showing that line, while the rest is away
var _was := {} ## kind -> its state
var _run := 0
var _wait := 0.0
var _in := 0.0 ## 1 when it is all there
var _kinds: Array = [] ## the lines on the plate, which it keeps until it is out of sight
var _sheet := Control.new() ## painted only when something on it changes: it is there all the time
var _painted := 0

func _ready() -> void:
	visible = false
	_sheet.mouse_filter = MOUSE_FILTER_IGNORE
	_sheet.draw.connect(_paint)
	add_child(_sheet)

## The scene in front of your eyes is all there is now.
func _gone() -> bool:
	return game.kill_clock >= 0.0 or game.drown_clock >= 0.0 or game.wake_clock >= 0.0

## Your hands or your eyes are elsewhere, and whatever there is to say can wait.
func _held() -> bool:
	return game.board.visible or game.hack.visible or game.tips.holding() or _gone()

## On the other side: beside a menu, or over the map at the end.
func _aside() -> bool:
	return game.paused or game.state == Game.State.WON

## The key for it.
func toggle() -> void:
	if not game.job.any() or game.state != Game.State.PLAY or game.paused or _held():
		return
	away = not away
	news.clear()
	MenuRows.tick(self)

func _unhandled_input(e: InputEvent) -> void:
	# With Shift, to sprint, it is another key to some systems; the place is the same
	if e is InputEventKey and e.pressed and not e.echo and not e.alt_pressed and KEY_TAB in [e.physical_keycode, e.keycode] and game.state == Game.State.PLAY and game.job.any():
		get_viewport().set_input_as_handled()
		toggle()

func _process(dt: float) -> void:
	if not game.job.any() or game.state not in [Game.State.PLAY, Game.State.WON]:
		visible = false
		return
	dt = minf(dt, 0.05) # a hitch must not swallow the slide
	if _run != game.world.get_instance_id():
		_run = game.world.get_instance_id()
		away = false
		_in = 0.0
		_wait = WAITS
		news.clear()
		_was.clear()
	if game.state == Game.State.PLAY:
		_listen()
		if not _held() and not game.still():
			_wait = maxf(0.0, _wait - dt)
			for kind: String in news.keys():
				news[kind] -= dt
				if news[kind] <= 0.0:
					news.erase(kind)
	if _aside():
		visible = not lines().is_empty()
	else:
		_slide(dt)
	if visible:
		var r := plate()
		_sheet.position = r.position
		_sheet.size = r.size
		var now := [lines() if _aside() else _listed(), r.size, _key(), _aside()].hash()
		if now != _painted:
			_painted = now
			_sheet.queue_redraw()

func _slide(dt: float) -> void:
	var want := lines().map(func(l: Dictionary) -> String: return l.kind)
	var all := want.size() == game.job.results().size()
	if _in <= 0.0 or all and not want.is_empty():
		_kinds = want
	elif _kinds.size() == game.job.results().size(): # put away: one line comes only after all of it has gone
		want = []
	else:
		for kind: String in want:
			if kind not in _kinds:
				_kinds.append(kind)
	if _gone():
		_in = 0.0
	else:
		_in = move_toward(_in, 0.0 if want.is_empty() else 1.0, dt / SLIDE)
	visible = _in > 0.0

## Which star has been earned or lost since the last frame.
func _listen() -> void:
	for r in game.job.results():
		var before: int = _was.get(r.kind, r.state)
		_was[r.kind] = r.state
		if before == r.state:
			continue
		if away:
			news[r.kind] = NEWS
		if r.state != Job.State.OPEN:
			_sound(r.state == Job.State.DONE)

func _sound(good: bool) -> void:
	Sfx.play("relay" if good else "power_dip", -20.0)

## What there is to show now: some of Job.results().
func lines() -> Array[Dictionary]:
	var all := game.job.results()
	var none: Array[Dictionary] = []
	if game.state == Game.State.WON:
		return all if game.recap.visible else none
	if game.paused:
		return all if game.options.page == OptionsUI.Page.NONE else none
	if _held() or _wait > 0.0:
		return none
	return all.filter(func(r: Dictionary) -> bool: return news.has(r.kind)) if away else all

## What is on the plate, be it on its way out.
func _listed() -> Array[Dictionary]:
	return game.job.results().filter(func(r: Dictionary) -> bool: return r.kind in _kinds)

## On the left during a run. With a menu or the map there, on the other side.
func plate() -> Rect2:
	var show := lines() if _aside() else _listed()
	var wide := 0.0
	for r in show:
		wide = maxf(wide, MenuRows.width(r.text, PX) + (14.0 + MenuRows.width(r.progress, PX, Style.DIAL) if r.progress else 0.0))
	var extent := Vector2(ceilf(wide) + IN * 2 + STAR * 2 + 9, ROW * show.size() + 11)
	if _aside(): # under where an achievement would come in
		return Rect2(Vector2(size.x - Style.MARGIN - extent.x, Style.MARGIN + FeatNote.TALL + 12), extent)
	return Rect2(Vector2(Style.MARGIN - (extent.x + Style.MARGIN + 4.0) * (1.0 - smoothstep(0.0, 1.0, _in)), Style.MARGIN + STRIP), extent)

## What the key for it is called. A controller's has another use when it is tapped.
func _key() -> String:
	return "Hold " + Pad.name_of(JOY_BUTTON_BACK) if Pad.active else "Tab"

func _paint() -> void:
	var show := lines() if _aside() else _listed()
	var r := Rect2(Vector2.ZERO, _sheet.size)
	if not _aside(): # hangs from the plate, and goes with it
		Gauges.cap(_sheet, Vector2(IN - 3, r.end.y + 3), _key(), CAP_PX, 0.85)
	Style.plate(_sheet, r, 0.36, 17, false, true)
	for i in show.size():
		var line := show[i]
		var y := 5.5 + ROW * (i + 0.5)
		var gone: bool = line.state == Job.State.FAILED
		var late := game.state == Game.State.WON
		star(_sheet, Vector2(IN + STAR, y), STAR, _kindly(line.state) if late else line.state)
		var at := Vector2(IN + STAR * 2 + 9, y + 5)
		MenuRows.words(_sheet, at, line.text, PX, Style.FADED if gone else Color(0.88, 0.86, 0.79))
		if gone and not late:
			_sheet.draw_rect(Rect2(at.x - 3, y, MenuRows.width(line.text, PX) + 6, 1.5), Color(MenuRows.RED, 0.85))
		if line.progress:
			MenuRows.words(_sheet, Vector2(r.end.x - IN - MenuRows.width(line.progress, PX, Style.DIAL), y + 5), line.progress, PX, Style.FADED if gone else MenuRows.AMBER, Style.DIAL)

# --- Stars ---

## Pressed out of brass: every arm has a side to the light and one in the shade. Until it is
## earned there is only the place for it, and that is struck out once it never will be.
static func star(on: CanvasItem, c: Vector2, r: float, how: Job.State, alpha := 1.0) -> void:
	var rim := _points(c, r + maxf(1.5, r * 0.10))
	on.draw_colored_polygon(rim, Color(0.015, 0.015, 0.013, alpha))
	var p := _points(c, r)
	if how == Job.State.DONE:
		for i in 10:
			var lit := 1.0 if i % 2 == 0 else 0.52
			lit *= 1.0 + 0.25 * (c - p[i]).normalized().dot(Vector2(0.5, 0.85)) # from above, like everything
			on.draw_colored_polygon(PackedVector2Array([c, p[i], p[(i + 1) % 10]]), Color(BRASS * lit, alpha))
		return
	on.draw_colored_polygon(p, Color(0.055, 0.055, 0.05, alpha))
	p.append(p[0])
	on.draw_polyline(p, Color(Style.FADED, alpha * (0.45 if how == Job.State.FAILED else 0.95)), maxf(1.2, r * 0.07), true)
	if how == Job.State.FAILED:
		var d := Vector2(1.0, -0.75) * r * 0.95
		on.draw_line(c - d, c + d, Color(0.015, 0.015, 0.013, alpha), maxf(4.0, r * 0.26), true)
		on.draw_line(c - d, c + d, Color(MenuRows.RED, alpha), maxf(1.8, r * 0.12), true)

## Whoever got out has not failed at anything: what they did not get is just not there.
static func _kindly(how: Job.State) -> Job.State:
	return Job.State.OPEN if how == Job.State.FAILED else how

static func _points(c: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 10:
		out.append(c + Vector2.UP.rotated(i * TAU / 10.0) * (r if i % 2 == 0 else r * 0.44))
	return out

## Under YOU GOT OUT, side by side, one after the other. `since` is the seconds since they were due.
static func verdict(on: Control, game: Game, y: float, since: float) -> void:
	var all := game.job.results()
	var apart := minf(330.0, (on.size.x - 60.0) / maxi(1, all.size()))
	for i in all.size():
		var soft := clampf((since - 0.45 * i) / 0.35, 0.0, 1.0)
		if soft <= 0.0:
			return
		var x := on.size.x / 2 + (i - (all.size() - 1) / 2.0) * apart
		star(on, Vector2(x, y), 21.0 * (1.0 + 0.5 * (1.0 - soft) * (1.0 - soft)), _kindly(all[i].state), soft)
		var text: String = all[i].text
		var col := Color(Color(0.80, 0.80, 0.76) if all[i].state == Job.State.DONE else Color(0.70, 0.70, 0.66), soft)
		var at := Vector2(x - apart / 2 + 8, y + 43)
		on.draw_multiline_string_outline(Style.BODY, at, text, HORIZONTAL_ALIGNMENT_CENTER, apart - 16, 15, 2, 7, Color(0, 0, 0, soft * 0.8))
		on.draw_multiline_string(Style.BODY, at, text, HORIZONTAL_ALIGNMENT_CENTER, apart - 16, 15, 2, col)
