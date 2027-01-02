class_name FeatNote
extends Control
## The small plate that says you have achieved something, at the top right. One at a time,
## and never over the opening, a death, or a screen that needs all of your attention. If it
## opens something on the customise page, it says what.

const TALL := 66.0
const LEAST := 290.0
const STAYS := 5.0
const SLIDE := 0.22

var game: Game
var id := ""
var age := 0.0

func _ready() -> void:
	visible = false

## Not now.
func held() -> bool:
	return game.state == Game.State.INTRO or game.warning.visible or game.board.visible or game.hack.visible or game.wake_clock >= 0.0 \
		or game.kill_clock >= 0.0 and game.kill_clock < Tuning.KILL_TIME + 0.6 or game.drown_clock >= 0.0 and game.drown_clock < Tuning.DROWN_TIME

func _process(dt: float) -> void:
	if held():
		visible = false # and it waits its turn again
		return
	if id == "":
		visible = false
		if Feats.waiting.is_empty():
			return
		id = Feats.waiting.pop_front()
		age = 0.0
		_ring()
	elif not visible and age > SLIDE:
		age = minf(age, STAYS / 2.0)
	visible = true
	age += dt
	if age > STAYS + SLIDE * 2.0:
		id = ""
	queue_redraw()

func _ring() -> void:
	var p := AudioStreamPlayer.new() # like MenuRows.tick: the game may be paused
	p.stream = Sfx.stream("feat")
	p.bus = "interface"
	p.volume_db = -15.0
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

## What it opens, in few words, or "": "Unlocks ELECTRIC BLUE", "Unlocks GLOW name and trail".
static func unlocks(what: String) -> String:
	var out := ""
	var last := ""
	for a in Profiles.granted_by(what):
		var effect := a.get_slice(" ", 0) # the same one for a name and a trail is said once
		out += a if out == "" else " and " + (a.trim_prefix(effect + " ") if effect == last else a)
		last = effect
	return "Unlocks " + out if out else ""

## Where it is now, from the edge of the screen in and back again.
func plate() -> Rect2:
	var words := maxf(MenuRows.width(Achievements.title(id), 18, Style.HEAD), MenuRows.width(unlocks(id), Style.SMALL))
	var wide := maxf(LEAST, TALL + 6.0 + words + Style.PAD)
	var away := 1.0 - smoothstep(0.0, SLIDE, age) + smoothstep(STAYS + SLIDE, STAYS + SLIDE * 2.0, age)
	return Rect2(size.x - (wide + Style.MARGIN) * (1.0 - away), Style.MARGIN, wide, TALL)

func _draw() -> void:
	if id == "":
		return
	var r := plate()
	Style.plate(self, r, 0.42, 21, false, true)
	Style.bolts(self, Rect2(r.end.x - 24, r.position.y, 24, r.size.y), 11.0, 9.0)
	FeatIcons.well(self, Rect2(r.position + Vector2(9, 9), Vector2.ONE * (TALL - 18)), id, true)
	var at := r.position + Vector2(TALL + 6, 0)
	var more := unlocks(id)
	MenuRows.words(self, at + Vector2(0, 19 if more else 25), "ACHIEVEMENT", 12 if more else 13, MenuRows.AMBER, Style.HEAD)
	Style.stencil(self, at + Vector2(0, 38 if more else 49), Achievements.title(id), 18, Style.BONE, Color(0.2, 0.2, 0.19))
	if more:
		MenuRows.words(self, at + Vector2(0, 56), more, Style.SMALL, MenuRows.PALE)
