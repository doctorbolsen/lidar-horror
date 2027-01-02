class_name PracticeHud
extends Control
## What practice puts on the screen: a strip of keys with a lamp for each, and markers on
## whatever the switches show.

const WIDE := 148.0
const LINE := 19.0
const HEAD := 27.0
const FOLDED := Vector2(WIDE, 25)
const CAP_PX := 10
const MARK_PX := 13
const FADES := Vector2(10.0, 70.0) ## metres from which a marker gets fainter, and to where
const FAINT := Vector2(0.45, 0.75) ## how faint: in the dark, and with the lights on
const LOOKED_AT := 70.0 ## pixels from the middle of the screen: what you aim at says what it is, however far off
const RED := Color(1.0, 0.36, 0.25)
const AMBER := Color(1.0, 0.72, 0.28)
const GREEN := Color(0.5, 1.0, 0.6)
const PALE := Color(0.80, 0.86, 0.90)
const DIM := Color(0.58, 0.66, 0.72)
## What it is up to, in the order of Monster.S.
const DOING: Array[String] = ["WANDERING", "INVESTIGATING", "SEARCHING", "CHASING", "LURED", "ENRAGED", "SMASHING", "RUNNING WILD", "STALKING", "KILLING", "STUNNED",
	"SNIFFING", "DRAGGING", "HANGING", "CHEWING", "RUNNING WILD", "FREEZING", "LISTENING", "TRACKING", "CUTTING OFF"]
const ROOMS: Array[Facility.Kind] = [Facility.Kind.SECURITY, Facility.Kind.CLONING, Facility.Kind.RANGING, Facility.Kind.ANECHOIC, Facility.Kind.COOLANT, Facility.Kind.CONTAINMENT]

var game: Game
var strip := Control.new()
var _shown := -1 ## what the strip was last painted for

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	strip.mouse_filter = MOUSE_FILTER_IGNORE
	strip.position = Vector2(Style.MARGIN, Style.MARGIN + 22.0 + Style.GAP) # under the lamps of the panels
	strip.draw.connect(_draw_strip)
	add_child(strip)
	visible = false

func _process(_dt: float) -> void:
	visible = game.practice.active() and game.state == Game.State.PLAY and game.player != null and not game.paused and not game.board.visible and game.kill_clock < 0.0 and game.wake_clock < 0.0
	if not visible:
		return
	queue_redraw()
	# Steel costs more to paint than to show
	var now := game.practice.bits() | int(game.practice.folded) << 10 | int(Pad.active) << 11 | int(multiplayer.is_server()) << 12
	if now != _shown:
		_shown = now
		strip.size = FOLDED if game.practice.folded else Vector2(WIDE, HEAD + Practice.NAMES.size() * LINE + 5.0)
		strip.queue_redraw()

func _draw_strip() -> void:
	var it := game.practice
	Style.plate(strip, Rect2(Vector2.ZERO, strip.size), 0.30, 27, false, true, false)
	var fold := Pad.name_of(JOY_BUTTON_START) if Pad.active else "F10"
	Gauges.cap(strip, Vector2(strip.size.x - 7.0 - Gauges.cap_width(fold, CAP_PX), 4), fold, CAP_PX, 0.8)
	if it.folded:
		for i in Practice.NAMES.size():
			Style.lamp(strip, Vector2(11.0 + i * 11.0, 12.5), float(it.is_on(i)), 3.0, Gauges.AMBER)
		return
	_words(Vector2(9, 18), "PRACTICE", 14, Style.BONE)
	for i in Practice.NAMES.size():
		var y := HEAD + i * LINE
		var on := it.is_on(i)
		var x := 9.0
		if not Pad.active: # a controller has no such keys: see PracticePage
			Gauges.cap(strip, Vector2(x, y), "F%d" % (i + 1), CAP_PX, 1.0 if multiplayer.is_server() else 0.35)
			x += 25.0
		_words(Vector2(x, y + 12.5), Practice.NAMES[i], 12, Style.BONE if on else Gauges.UNDER)
		Style.lamp(strip, Vector2(strip.size.x - 12.0, y + 8.0), float(on), 3.5, Gauges.AMBER)

func _words(p: Vector2, text: String, px: int, col: Color) -> void:
	strip.draw_string(Style.HEAD, p + Vector2(0, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, Color(0, 0, 0, 0.7))
	strip.draw_string(Style.HEAD, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, px, col)

# --- Markers ---

## Everything the switches show: where, what it is called, its colour, and from how near it
## says so. Whatever comes first gets its place on the screen first.
func marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var it := game.practice
	var f := game.facility
	if it.entity:
		var m := game.monster
		out.append({pos = m.global_position + Vector3.UP * (1.0 if Crawlways.inside(m.global_position) else 2.9), text = "ENTITY", col = RED, near = INF, under = DOING[m.state] + (", BELOW" if Crawlways.inside(m.global_position) else "")})
	var me := game.player.cam.global_position
	var closer := func(a: Dictionary, b: Dictionary) -> bool: return me.distance_squared_to(a.pos) < me.distance_squared_to(b.pos)
	if it.panels:
		var up := f.panels.filter(func(p: Panel3D) -> bool: return not p.dead).map(func(p: Panel3D) -> Dictionary: return _mark(p.global_position, "PANEL", AMBER, INF))
		up.sort_custom(closer)
		out.append_array(up)
	if not it.places:
		return out
	if not game.escaping: # then it has one of its own
		out.append(_mark(f.cell_pos(f.exit_cell) + Vector3(0, 1.5, 2), "EXIT", GREEN, INF))
	if game.tracker:
		out.append(_mark(game.tracker.global_position, "TRACKER", GREEN, 60.0))
	for r in f.rooms:
		if r.kind in ROOMS and not (r.rect.has_point(f.cell_of(me)) and not Crawlways.inside(me)): # you can see that you are there
			out.append(_mark((f.cell_pos(r.rect.position) + f.cell_pos(r.rect.end - Vector2i.ONE)) / 2 + Vector3.UP * 1.5, Facility.SIGNS[r.kind], PALE, 60.0))
	var small: Array[Dictionary] = []
	for a in f.airlocks:
		small.append(_mark(f.cell_pos(a[0]) + Vector3.UP * 1.5, "AIRLOCK", DIM, 25.0))
	if f.crawl: # from where you are: the lids, or the ladders
		for h: CrawlHatch in f.crawl.ladders if Crawlways.inside(me) else f.crawl.hatches:
			small.append(_mark(h.global_position + Vector3.UP * 0.4, "HATCH", DIM, 25.0))
	for b in f.batteries:
		if b != null:
			small.append(_mark(b.global_position, "BATTERY", GREEN, 18.0))
	small.sort_custom(closer)
	return out + small

func _mark(pos: Vector3, text: String, col: Color, near: float) -> Dictionary:
	return {pos = pos, text = text, col = col, near = near, under = ""}

## Where they go on the glass: {at, words, rect, col, under}. The words give way: first to
## the other side of the mark, then over and under it, and then they are left out.
func laid_out() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var cam := game.player.cam
	var taken: Array[Rect2] = [Rect2(strip.position, strip.size), Rect2(size / 2 - Vector2(14, 14), Vector2(28, 28))]
	for m in marks():
		if cam.is_position_behind(m.pos):
			continue
		var at := cam.unproject_position(m.pos)
		if not Rect2(Vector2.ZERO, size).has_point(at):
			continue
		var far := cam.global_position.distance_to(m.pos)
		var chief: bool = m.under != ""
		if not chief and out.any(func(o: Dictionary) -> bool: return o.at.distance_to(at) < 11.0):
			continue # right behind another one
		var over := out.any(func(o: Dictionary) -> bool: return o.words != "" and o.rect.has_point(at))
		if over and m.near < INF:
			continue
		var got := {at = at, words = "", under = "", rect = Rect2(), col = Color(m.col, 1.0 if chief else lerpf(1.0, FAINT.y if game.bright else FAINT.x, smoothstep(FADES.x, FADES.y, far)))}
		if not over and (far < m.near or at.distance_to(size / 2) < LOOKED_AT):
			var words := "%s %dM" % [m.text, roundi(far)]
			var wide := maxf(_wide(words), _wide(m.under))
			var tall := 31.0 if chief else 16.0
			for off: Vector2 in [Vector2(13, -8), Vector2(-13 - wide, -8), Vector2(-wide / 2, -11 - tall), Vector2(-wide / 2, 11)]:
				var r := Rect2(at + off, Vector2(wide, tall))
				if Rect2(Vector2.ZERO, size).encloses(r) and not taken.any(func(t: Rect2) -> bool: return t.grow(3.0).intersects(r)):
					got.merge({words = words, under = m.under, rect = r}, true)
					taken.append(r)
					break
		taken.append(Rect2(at - Vector2(7, 7), Vector2(14, 14)))
		out.append(got)
	return out

static func _wide(text: String) -> float:
	return Style.wide_of(text, MARK_PX, Style.DIAL)

func _draw() -> void:
	if game.player == null or game.facility == null:
		return
	for m in laid_out():
		var full: bool = m.words != ""
		if full:
			for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var arms := PackedVector2Array([m.at + Vector2(corner.x * 7.0, corner.y * 2.5), m.at + corner * 7.0, m.at + Vector2(corner.x * 2.5, corner.y * 7.0)])
				draw_polyline(arms, Color(0, 0, 0, m.col.a), 4.0)
				draw_polyline(arms, m.col, 1.5)
		draw_rect(Rect2(m.at - Vector2.ONE * 2.5, Vector2.ONE * 5), Color(0, 0, 0, m.col.a))
		draw_rect(Rect2(m.at - Vector2.ONE * 1.5, Vector2.ONE * 3), m.col)
		if full:
			_label(m.rect.position + Vector2(0, 12), m.words, m.col)
			if m.under != "":
				_label(m.rect.position + Vector2(0, 27), m.under, m.col)

func _label(p: Vector2, text: String, col: Color) -> void:
	draw_string_outline(Style.DIAL, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, MARK_PX, 6, Color(0, 0, 0, col.a))
	draw_string(Style.DIAL, p, text, HORIZONTAL_ALIGNMENT_LEFT, -1, MARK_PX, col)
