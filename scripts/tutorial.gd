class_name Tutorial
extends Node
## The lesson: one step at a time, and each waits until you have really done it.
## The entity is on a lead throughout: it cannot find you except in the two steps
## marked `threat`, and if it catches you there you only go back a little.

## Colours of the title screen
const AMBER := Color(1.0, 0.75, 0.4)
const WIDE := 540.0

## [name, what to do, why]. Words in braces turn into the keys bound to that action.
const STEPS := [
	["look", "Look around with the mouse.", "There is no lighting."],
	["move", "Walk with {forward} {left} {back} {right}.", ""],
	["scan", "Hold {use_tool} to scan.", "Each dot is something solid. {spread_up} {spread_down} set the width."],
	["crank", "Hold {crank} to wind the lidar.", "It runs down. Winding can be heard."],
	["leave", "The blast door is open. Find it and go through.", ""],
	["crouch", "Hold {crouch} and walk on.", "The occupant is blind. It clicks, and listens. Crouched, you are quieter and harder to find."],
	["breath", "Stop, and hold {breath}.", "You will hear it coming. By a wall, with your breath held, it can walk right past."],
	["wall", "Walk into a wall.", "The noise gauge, bottom right, shows what can be heard."],
	["sprint", "Hold {sprint} and run.", "Loud, and it tires you."],
	["puddle", "Step into the puddle halfway along.", "Water is loud, even crouched. Go round."],
	["battery", "Take the battery with {interact}.", "The radar is flat. Nothing else uses batteries."],
	["radar", "Select the radar, {tool_radar}, hold {use_tool}, and turn until the scope finds something.", "It only hears what you point it at. Whatever moves comes back bright. {tool_lidar} is the lidar."],
	["office", "Go to the security office.", "The red mark was the occupant. It is in your way."],
	["board", "Use the security board with {interact}.", ""],
	["speaker", "Press [1] to switch on the far speaker.", "It goes to loud speakers."],
	["wait", "Wait, and watch the plan.", "The red stain is where it last moved, a moment ago. What keeps still does not show."],
	["pen", "Press [2] to shut the door behind it.", "Doors hold it for a while, not for good."],
	["panel", "Step away with {interact} and find the lockdown panel.", "{interact} at the panel to start."],
	["hack", "Break the lock.", "Out of time, and the panel sounds an alarm."],
	["bypass", "It heard. Select the emergency bypass board, {tool_flash}.", ""],
	["stun", "Press {use_tool} when it comes.", "Every lamp and siren in the building. It is stunned wherever it is."],
	["clear", "Leave. The way on is open.", "It wakes angry."],
	["last", "Break the last panel.", "The exit opens when the last one is down."],
	["hush", "Get out of this room, and ready to run.", "Dark and quiet, for a few seconds. Then the alarm."],
	["run", "RUN. Hold {sprint}. Follow the EXIT mark.", "It is going there too, and it hears you."],
]

## What to say instead to somebody with a controller, before the names of the buttons go in.
const PAD_WORDS := [["with the mouse", "with the right stick"], ["{forward} {left} {back} {right}", "the left stick"], ["Hold {crouch} and walk on", "Press {crouch} to crouch, and walk on"],
	["Hold {crouch} to go quietly", "Press {crouch} to go quietly"], ["Hold {sprint}", "Press {sprint}"],
	["Press [1] to switch on the far speaker", "Choose the far speaker, 1, with the D-pad and press [Enter]"], ["Press [2] to shut the door", "Choose the door, 2, and press [Enter] to shut it"],
	["shut it behind it", "shut it behind the occupant"], ["Step away with {interact}", "Step away with [Esc]"]]

var game: Game
var step := 0
var since := 0.0 ## seconds into this step
var amount := 0.0 ## how much of it is done, for steps that count something
var hint := "" ## why you are back here
var start := Vector3.ZERO ## where you go back to if it catches you
var page := CanvasLayer.new()
var paper := Control.new()
var _yaw := 0.0
var _last := Vector3.ZERO
var _mark := Vector3.INF

func _ready() -> void:
	game.message_left = 0.0
	game.events.process_mode = Node.PROCESS_MODE_DISABLED # nothing goes wrong by chance
	_stand()
	page.layer = 2 # over the board, and clear of the tunnel vision
	add_child(page)
	page.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.draw.connect(_draw_page)
	_enter(0)

func _exit_tree() -> void:
	game.unseen = false

func _stand() -> void:
	game.player.global_position = game.facility.cell_pos(TutorialMap.START)
	game.player.rotation.y = -PI * 0.75

## What AdvancedTutorial has its own of: these, and everything about its steps.
func steps() -> Array:
	return STEPS

func heading() -> String:
	return "TUTORIAL"

func ending() -> Array[String]:
	return ["INDUCTION COMPLETE", "The site is larger. The layout varies."]

## Where the entity waits before the run to the exit.
func behind() -> Vector2i:
	return TutorialMap.BEHIND

func now() -> String:
	return steps()[step][0]

func threat() -> bool:
	return now() in ["stun", "run"]

# --- The steps ---

func _enter(i: int) -> void:
	step = i
	since = 0.0
	amount = 0.0
	hint = ""
	var p := game.player
	start = p.global_position
	_yaw = p.rotation.y
	_last = p.global_position
	_point(Vector3.INF)
	if i > 0:
		Sfx.play("pickup", -16.0, 1.3)
	_begin_step()

func _begin_step() -> void:
	var p := game.player
	var f := game.facility
	match now():
		"crank":
			p.lidar.charge = minf(p.lidar.charge, 0.2)
		"leave":
			_gate(TutorialMap.Door.LAB)
		"puddle":
			_point(f.cell_pos(TutorialMap.PUDDLE) + Vector3.UP * 0.2, "PUDDLE")
		"battery":
			p.radar.battery = 0.0
			_gate(TutorialMap.Door.PLANT)
			_point(f.batteries[0].global_position, "BATTERY")
		"office", "board":
			_point(f.boards[0].global_position, "OFFICE")
		"panel":
			_gate(TutorialMap.Door.HALL)
			_point(f.panels[0].global_position, "PANEL")
		"stun":
			p.flash_charge = 1.0
			start = f.cell_pos(TutorialMap.O + Vector2i(15, 19))
		"clear":
			_gate(TutorialMap.Door.STORES)
			_point(f.cell_pos(TutorialMap.O + Vector2i(13, 20)) + Vector3.UP, "THIS WAY")
		"last":
			_point(f.panels[1].global_position, "PANEL")

func _done() -> bool:
	var p := game.player
	var f := game.facility
	match now():
		"look": return amount > 1.5
		"move": return amount > 3.0
		"scan": return amount > 260.0
		"crank": return p.lidar.charge >= 0.95
		"leave": return f.cell_of(p.global_position).x >= 6
		"crouch": return amount > 4.0
		"breath": return amount > 2.5
		"wall": return p.bump_cool > 0.0
		"sprint": return amount > 5.0
		"puddle": return since > 1.5 and f.in_puddle(p.global_position)
		"battery": return f.batteries[0] == null
		"radar": return since > 1.0 and _entity_marked()
		"office": return f.in_office(p.global_position)
		"board": return game.board.visible
		"speaker": return f.speakers[0].on or f.speakers[0].dead
		"wait": return f.cell_of(game.monster.global_position).x <= TutorialMap.FAR.x + 1
		"pen": return f.blast_doors[TutorialMap.Door.PEN].closed
		"panel": return game.hack.visible
		"hack": return f.panels[0].dead
		"bypass": return p.tool == Player.Tool.FLASH and p.swap_left <= 0.0
		"stun": return game.overload_left > 0.0
		"clear": return f.cell_of(p.global_position).y >= TutorialMap.LAST and _shut_behind()
		"last": return game.lifted()
		"hush": return game.escaping
	return false

func _physics_process(dt: float) -> void:
	if game.state != Game.State.PLAY or game.kill_clock >= 0.0:
		return
	var p := game.player
	since += dt
	var moved := Vector2(p.global_position.x - _last.x, p.global_position.z - _last.z).length()
	_last = p.global_position
	_count(dt, moved)
	_scanned = p.lidar.next
	for panel in game.facility.panels: # a slip here should not cost a long wait
		if panel.cooldown > 4.0:
			panel.cooldown = 4.0
			hint = "Failed. The panel reopens in a moment."
	_lead()
	if step < steps().size() - 1 and _done():
		_enter(step + 1)

func _count(_dt: float, moved: float) -> void:
	var p := game.player
	match now():
		"look":
			amount += absf(angle_difference(_yaw, p.rotation.y))
			_yaw = p.rotation.y
		"move":
			amount += moved
		"scan":
			amount += p.lidar.next - _scanned
		"crouch":
			amount += moved if p.crouching else 0.0
		"breath":
			amount = p.held
		"sprint":
			amount += moved if p.velocity.length() > Tuning.WALK_SPEED + 0.6 else 0.0
		"radar": # never leave anybody stuck with a flat one
			p.radar.battery = maxf(p.radar.battery, 0.2)

var _scanned := 0
var _hunting := false ## its head start in the escape is over

func _entity_marked() -> bool:
	return game.player.radar.shows(game.monster.global_position, 4.0)

func _gate(index: int) -> void:
	game.move_door(index, false)

## The last gate comes down once you are past it, with the entity on the far side.
func _shut_behind() -> bool:
	var gate := game.facility.blast_doors[TutorialMap.Door.STORES]
	if not gate.closed and not game.move_door(gate.index, true):
		return false
	game.monster.global_position = game.facility.cell_pos(TutorialMap.BEHIND)
	return true

## A mark on the HUD at the thing the step is about.
func _point(p: Vector3, label := "") -> void:
	var r := game.player.radar
	r.contacts = r.contacts.filter(func(c: Dictionary) -> bool: return c.pos != _mark)
	_mark = p
	if p != Vector3.INF:
		r.mark(p, 1e6, AMBER, label)

# --- The entity ---

## Keep it where the lesson needs it.
func _lead() -> void:
	var m := game.monster
	game.unseen = not threat()
	# As mild as it gets, and no grace period. But to reach you it must break the pen door.
	m.threat_set = Tuning.THREAT_DOORS if now() == "stun" else 0.0
	if m.state in [Monster.S.KILL, Monster.S.STUN]:
		return
	if game.escaping:
		_hunt()
		return
	m.stalk_rest = 60.0
	m.leap_wait = maxf(m.leap_wait, 3.0) # no leaping at beginners
	if now() == "stun":
		if m.state != Monster.S.CHASE:
			m.state = Monster.S.INVESTIGATE
			m.target = game.player.global_position
			m.aggression = 0.2
		return
	if m.state in [Monster.S.LURED, Monster.S.SMASH]:
		return
	m.rage = 0.0
	m.aggression = 0.0
	m.scanned = 0.0
	m.state = Monster.S.WANDER
	var here: Vector2i = TutorialMap.LURK
	if now() in ["last", "hush", "run"]:
		here = TutorialMap.BEHIND
	elif now() == "clear":
		here = game.facility.cell_of(m.global_position)
	elif game.facility.speakers[0].dead:
		here = TutorialMap.FAR
	m.target = game.facility.cell_pos(here)

## It comes after you, rather than wrecking the place.
func _hunt() -> void:
	var m := game.monster
	if m.state in [Monster.S.HAVOC, Monster.S.FRENZY]:
		_hunting = true
	if _hunting and m.state != Monster.S.CHASE:
		m.state = Monster.S.INVESTIGATE
		m.target = game.player.global_position
		m.aggression = 0.5
		m.timer = 1.0

## It got you, and the scene has played. Back a little, with some advice.
func put_back() -> void:
	var m := game.monster
	var p := game.player
	p.global_position = start
	p.velocity = Vector3.ZERO
	since = 0.0
	m.leap = -1.0
	m.rage = 0.0
	if game.escaping:
		_hunting = false
		m.global_position = game.facility.cell_pos(behind())
		m.state = Monster.S.SEARCH
		m.target = m.global_position
		m.timer = Tuning.ESCAPE_STUN + 2.0
		hint = "Caught. Do not stop: straight to the exit."
	else:
		m.global_position = game.facility.cell_pos(TutorialMap.FAR)
		p.flash_charge = 1.0
		hint = "Caught. Press {use_tool} sooner."

# --- What you read ---

## The keys an action is bound to at the moment, as you would say them.
static func key(action: String) -> String:
	if Pad.active and Settings.DEFAULTS.has(action):
		return "[%s]" % Settings.pad_name(action)
	for e in InputMap.action_get_events(action):
		if e is InputEventKey:
			var code: Key = e.keycode
			if code == KEY_NONE and DisplayServer.get_name() != "headless":
				code = DisplayServer.keyboard_get_keycode_from_physical(e.physical_keycode)
			return "[%s]" % OS.get_keycode_string(code if code != KEY_NONE else e.physical_keycode)
		if e is InputEventMouseButton:
			var names := {MOUSE_BUTTON_LEFT: "left mouse", MOUSE_BUTTON_RIGHT: "right mouse", MOUSE_BUTTON_MIDDLE: "middle mouse", MOUSE_BUTTON_WHEEL_UP: "wheel up", MOUSE_BUTTON_WHEEL_DOWN: "wheel down"}
			return "[%s]" % names.get(e.button_index, "mouse %d" % e.button_index)
	return "[not bound]"

static func words(text: String) -> String:
	if Pad.active:
		for w: Array in PAD_WORDS:
			text = text.replace(w[0], w[1])
		text = Pad.says(text)
	for action in InputMap.get_actions():
		var mark := "{%s}" % action
		if text.contains(mark):
			text = text.replace(mark, key(action))
	return text

func _process(_dt: float) -> void:
	game.message_left = 0.0 # the page has said it, and lies over where that would be
	paper.queue_redraw()

func _draw_page() -> void:
	var font := Style.BODY
	if game.state == Game.State.WON:
		_draw_end()
		return
	if game.state != Game.State.PLAY or game.paused or game.kill_clock >= 0.0:
		return
	var what := words(steps()[step][1])
	var why := words(hint if hint != "" else steps()[step][2])
	var wide := minf(WIDE, paper.size.x - 60.0)
	var inner := wide - Style.PAD * 2.0
	var first := font.get_multiline_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, inner, 19).y
	var h := 52.0 + first
	if why != "":
		h += 5.0 + font.get_multiline_string_size(why, HORIZONTAL_ALIGNMENT_LEFT, inner, 16).y
	var new := clampf(since / 0.08, 0.0, 1.0) # each one is slapped up over the last
	var r := Rect2((paper.size.x - wide) / 2, BoardUI.log_middle(paper.size) - h / 2 if game.board.visible else Style.MARGIN - 10.0 * (1.0 - new), wide, h)
	Style.plate(paper, r, 0.42, 11 + step, false, true)
	Style.bolts(paper, r, 11.0, 9.0)
	Style.lamp(paper, r.position + Vector2(Style.PAD + 7, 22), 1.0 if since < 0.7 or hint != "" else 0.0, 5.0)
	var o := r.position + Vector2(Style.PAD, 0)
	MenuRows.words(paper, o + Vector2(22, 27), "%s   %d / %d" % [heading(), step + 1, steps().size()], 14, MenuRows.PALE, Style.HEAD)
	paper.draw_multiline_string(font, o + Vector2(0, 36 + font.get_ascent(19)), what, HORIZONTAL_ALIGNMENT_LEFT, inner, 19, -1, Color(0.90, 0.88, 0.81))
	if why != "":
		paper.draw_multiline_string(font, o + Vector2(0, 41 + first + font.get_ascent(16)), why, HORIZONTAL_ALIGNMENT_LEFT, inner, 16, -1, MenuRows.AMBER if hint != "" else MenuRows.PALE)

func _draw_end() -> void:
	var soft := clampf((game.hud.end_time - 2.0) / 1.5, 0.0, 1.0)
	var w := paper.size.x
	var y := paper.size.y
	Style.banner(paper, y * 0.71, w, ending()[0], 66, Color(0.86, 0.85, 0.80, soft), Color(0.05, 0.06, 0.09))
	Style.typed(paper, y * 0.78, w, ending()[1], 19, Color(0.82, 0.81, 0.76, soft))
	Style.typed(paper, y * 0.85, w, Pad.says("[Enter] Menu"), 17, Color(0.72, 0.71, 0.66, soft))
