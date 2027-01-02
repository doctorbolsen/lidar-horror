class_name JobUI
extends Control
## The objectives of a CONTRACTED run on the screen: a small plate with a star for each. It
## is there at the start, for a moment when something changes, and for as long as you hold
## the key; also beside the pause menu, and over the map at the end. Nobody hears it but you.

const ROW := 27.0
const IN := 16.0
const STRIP := 34.0 ## the lamps for the panels are above it: see Gauges
const PX := 16
const STAR := 8.5
const AT_FIRST := 9.0 ## seconds
const NEWS := 3.5
const BRASS := Color(0.78, 0.62, 0.26)
const MAP_STEP := 10 ## percent: the building is mapped bit by bit all the time, and not every bit is news

var game: Game
var first := 0.0 ## seconds left of showing all of it at the start
var news := {} ## kind -> seconds left of showing that line
var _was := {} ## kind -> [state, progress]
var _run := 0
var _in := 0.0 ## 1 when it is all there

func _ready() -> void:
	visible = false

## Somebody is holding the key for it.
static func looking() -> bool:
	return Input.is_physical_key_pressed(KEY_TAB) or Pad.held(JOY_BUTTON_BACK)

## Your hands or your eyes are elsewhere, and whatever there is to say can wait.
func _held() -> bool:
	return game.board.visible or game.hack.visible or game.tips.holding() or game.kill_clock >= 0.0 or game.drown_clock >= 0.0 or game.wake_clock >= 0.0

func _process(dt: float) -> void:
	if not game.job.any() or game.state not in [Game.State.PLAY, Game.State.WON]:
		visible = false
		return
	if _run != game.world.get_instance_id():
		_run = game.world.get_instance_id()
		first = AT_FIRST
		news.clear()
		_was.clear()
	if game.state == Game.State.PLAY:
		_listen()
		if not _held() and not game.still():
			first = maxf(0.0, first - dt)
			for kind: String in news.keys():
				news[kind] -= dt
				if news[kind] <= 0.0:
					news.erase(kind)
	var on := not lines().is_empty()
	_in = move_toward(_in, 1.0 if on else 0.0, dt * 6.0)
	visible = on # it goes at once: what it said is old by then
	modulate.a = _in
	if on:
		queue_redraw()

## What is new since the last frame.
func _listen() -> void:
	for r in game.job.results():
		var before: Array = _was.get(r.kind, [])
		_was[r.kind] = [r.state, r.progress]
		if before.is_empty() or before == _was[r.kind]:
			continue
		if before[0] != r.state:
			news[r.kind] = NEWS
			if r.state != Job.State.OPEN:
				_sound(r.state == Job.State.DONE)
		elif r.kind != "contract" or game.job.goals.contract.id != "map" or int(r.progress) / MAP_STEP != int(before[1]) / MAP_STEP:
			news[r.kind] = NEWS

func _sound(good: bool) -> void:
	Sfx.play("relay" if good else "power_dip", -20.0)

## What to show now: some of Job.results().
func lines() -> Array[Dictionary]:
	var all := game.job.results()
	if game.state == Game.State.WON:
		return all if game.recap.visible else ([] as Array[Dictionary])
	if game.paused:
		return all if game.options.page == OptionsUI.Page.NONE else ([] as Array[Dictionary])
	if game.kill_clock >= 0.0 or game.drown_clock >= 0.0 or game.wake_clock >= 0.0:
		return []
	if looking():
		return all
	if _held():
		return []
	return all if first > 0.0 else all.filter(func(r: Dictionary) -> bool: return news.has(r.kind))

## On the left during a run. With a menu or the map there, on the other side.
func plate() -> Rect2:
	var show := lines()
	var wide := 0.0
	for r in show:
		wide = maxf(wide, MenuRows.width(r.text, PX) + (18.0 + MenuRows.width(r.progress, PX, Style.DIAL) if r.progress else 0.0))
	var extent := Vector2(ceilf(wide) + IN * 2 + STAR * 2 + 12, ROW * show.size() + 17)
	if game.paused or game.state == Game.State.WON: # under where an achievement would come in
		return Rect2(Vector2(size.x - Style.MARGIN - extent.x, Style.MARGIN + FeatNote.TALL + 12), extent)
	return Rect2(Vector2(Style.MARGIN, Style.MARGIN + STRIP), extent)

func _draw() -> void:
	var show := lines()
	var r := plate()
	Style.plate(self, r, 0.36, 17, false, true)
	for i in show.size():
		var line := show[i]
		var y := r.position.y + 8.0 + ROW * (i + 0.5)
		var gone: bool = line.state == Job.State.FAILED
		var late := game.state == Game.State.WON
		star(self, Vector2(r.position.x + IN + STAR, y), STAR, _kindly(line.state) if late else line.state)
		var at := Vector2(r.position.x + IN + STAR * 2 + 12, y + 6)
		MenuRows.words(self, at, line.text, PX, Style.FADED if gone else Color(0.88, 0.86, 0.79))
		if gone and not late:
			draw_rect(Rect2(at.x - 3, y + 0.5, MenuRows.width(line.text, PX) + 6, 1.5), Color(MenuRows.RED, 0.85))
		if line.progress:
			MenuRows.words(self, Vector2(r.end.x - IN - MenuRows.width(line.progress, PX, Style.DIAL), y + 6), line.progress, PX, Style.FADED if gone else MenuRows.AMBER, Style.DIAL)
	if first > 0.0 and not game.paused and game.state == Game.State.PLAY: # how to see it again
		var key := Pad.name_of(JOY_BUTTON_BACK) if Pad.active else "Tab"
		Gauges.cap(self, Vector2(r.position.x + 2, r.end.y + 8), key, 12, 0.85)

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
