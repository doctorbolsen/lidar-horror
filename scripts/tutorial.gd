class_name Tutorial
extends Node
## The lesson: one step at a time, and each waits until you have really done it.
## The entity is on a lead throughout: it cannot find you except in the two steps
## marked `threat`, and if it catches you there you only go back a little.

## Colours of the title screen
const RED := Color(0.75, 0.1, 0.07)
const PALE := Color(0.68, 0.76, 0.86)
const AMBER := Color(1.0, 0.75, 0.4)
const WIDE := 640.0

## [name, what to do, why]. Words in braces turn into the keys bound to that action.
const STEPS := [
	["look", "Move the mouse to look around.", "There is no light in here. That is normal."],
	["move", "Walk with {forward} {left} {back} {right}.", ""],
	["scan", "Hold {use_tool} to scan the room.", "Your lidar leaves a dot on whatever it hits. {spread_up} and {spread_down} change how wide it scans."],
	["crank", "Hold {crank} to wind the lidar up again.", "It runs down as you use it. Winding it makes a noise."],
	["leave", "The blast door is open. Scan for it and go through.", ""],
	["crouch", "Hold {crouch} and walk along the hallway.", "The entity is blind. It listens. Crouched, you make no sound, and its clicks find you less easily."],
	["wall", "Now walk into a wall, on purpose.", "Watch the noise bar, bottom right. Touching anything can be heard."],
	["sprint", "Hold {sprint} and run.", "Running is loud, and only lasts until your stamina is gone."],
	["puddle", "Step into the puddle, halfway along the hallway.", "Water is loud even if you crouch. Go round it when you can."],
	["battery", "Pick up the battery: walk up to it and press {interact}.", "Your radar is flat. It is the only tool that needs batteries."],
	["radar", "Take out the radar with {tool_radar}, then hold {use_tool} for a whole turn.", "It marks everything with a heartbeat. {tool_lidar} brings the lidar back."],
	["office", "Go to the security office.", "That red mark was the entity, waiting in the hallway you need."],
	["board", "Press {interact} to use the security board.", ""],
	["speaker", "Press [1] to switch on the speaker at the far end.", "Loud speakers draw the entity in."],
	["wait", "Wait. It is on its way to the speaker.", ""],
	["pen", "It is there. Press [2] to shut the blast door behind it.", "It can break a door down, but that takes time."],
	["panel", "Press {interact} to close the board, then find the lockdown panel.", "The hallway is clear now. Press {interact} at the panel to break in."],
	["hack", "Break the lock.", "If you run out of time, the panel screams and everything hears it."],
	["bypass", "It heard you. Take out the emergency bypass board with {tool_flash}.", ""],
	["stun", "It is coming. Press {use_tool}!", "Every light and speaker in the building goes off at once. That stuns it, wherever it is."],
	["clear", "It is stunned. Get away from it: the way on is open.", "When it comes round it is furious, so never stay to watch."],
	["last", "Break the last panel.", "Then the lockdown lifts and the exit opens."],
	["run", "RUN! Hold {sprint} and follow the EXIT mark.", "It is coming for the exit as well."],
]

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
	game.player.global_position = game.facility.cell_pos(TutorialMap.START)
	game.player.rotation.y = -PI * 0.75
	page.layer = 2 # over the board, and clear of the tunnel vision
	add_child(page)
	page.add_child(paper)
	paper.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paper.draw.connect(_draw_page)
	_enter(0)

func _exit_tree() -> void:
	game.unseen = false

func now() -> String:
	return STEPS[step][0]

func threat() -> bool:
	return now() in ["stun", "run"]

# --- The steps ---

func _enter(i: int) -> void:
	step = i
	since = 0.0
	amount = 0.0
	hint = ""
	var p := game.player
	var f := game.facility
	start = p.global_position
	_yaw = p.rotation.y
	_last = p.global_position
	_point(Vector3.INF)
	if i > 0:
		Sfx.play("pickup", -16.0, 1.3)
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
			start = f.cell_pos(Vector2i(15, 19))
		"clear":
			_gate(TutorialMap.Door.STORES)
			_point(f.cell_pos(Vector2i(13, TutorialMap.LAST)) + Vector3.UP, "THIS WAY")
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
		"last": return game.escaping
	return false

func _physics_process(dt: float) -> void:
	if game.state != Game.State.PLAY or game.kill_clock >= 0.0:
		return
	var p := game.player
	since += dt
	var moved := Vector2(p.global_position.x - _last.x, p.global_position.z - _last.z).length()
	_last = p.global_position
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
		"sprint":
			amount += moved if p.velocity.length() > Tuning.WALK_SPEED + 0.6 else 0.0
		"radar": # never leave anybody stuck with a flat one
			p.radar.battery = maxf(p.radar.battery, 0.2)
	_scanned = p.lidar.next
	for panel in game.facility.panels: # a slip here should not cost a long wait
		if panel.cooldown > 4.0:
			panel.cooldown = 4.0
			hint = "That failed, and it screamed. It opens again in a moment."
	_lead()
	if step < STEPS.size() - 1 and _done():
		_enter(step + 1)

var _scanned := 0
var _hunting := false ## its head start in the escape is over

func _entity_marked() -> bool:
	return game.player.radar.contacts.any(func(c: Dictionary) -> bool: return c.label == "" and Vector2(c.pos.x - game.monster.global_position.x, c.pos.z - game.monster.global_position.z).length() < 4.0)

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
	if game.escaping: # it comes after you, rather than sitting down in front of the exit
		if m.state in [Monster.S.TO_EXIT, Monster.S.CAMP]:
			_hunting = true
		if _hunting and m.state != Monster.S.CHASE:
			m.state = Monster.S.INVESTIGATE
			m.target = game.player.global_position
			m.aggression = 0.5
			m.timer = 1.0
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
	if step > STEPS.size() - 3:
		here = TutorialMap.BEHIND
	elif now() == "clear":
		here = game.facility.cell_of(m.global_position)
	elif game.facility.speakers[0].dead:
		here = TutorialMap.FAR
	m.target = game.facility.cell_pos(here)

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
		m.global_position = game.facility.cell_pos(TutorialMap.BEHIND)
		m.state = Monster.S.SEARCH
		m.target = m.global_position
		m.timer = Tuning.ESCAPE_STUN + 2.0
		hint = "It caught you. Out there, that is the end. Do not stop: run straight for the exit."
	else:
		m.global_position = game.facility.cell_pos(TutorialMap.FAR)
		p.flash_charge = 1.0
		hint = "It caught you. Out there, that is the end. Do not wait for it: press {use_tool} now."

# --- What you read ---

## The keys an action is bound to at the moment, as you would say them.
static func key(action: String) -> String:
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
	for action in InputMap.get_actions():
		var mark := "{%s}" % action
		if text.contains(mark):
			text = text.replace(mark, key(action))
	return text

func _process(_dt: float) -> void:
	paper.queue_redraw()

func _draw_page() -> void:
	var font := paper.get_theme_default_font()
	if game.state == Game.State.WON:
		_draw_end(font)
		return
	if game.state != Game.State.PLAY or game.paused or game.kill_clock >= 0.0:
		return
	var what := words(STEPS[step][1])
	var why := words(hint if hint != "" else STEPS[step][2])
	var wide := minf(WIDE, paper.size.x - 60.0)
	var inner := wide - 36.0
	var h := 38.0 + font.get_multiline_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, inner, 22).y
	if why != "":
		h += 4.0 + font.get_multiline_string_size(why, HORIZONTAL_ALIGNMENT_LEFT, inner, 16).y
	var soft := clampf(since * 3.0, 0.0, 1.0)
	var r := Rect2((paper.size.x - wide) / 2, paper.size.y - h - 56 if game.board.visible else 18.0, wide, h)
	paper.draw_rect(r, Color(0.0, 0.005, 0.015, 0.86))
	var lit := Color(RED, 0.42 + 0.4 * (1.0 - soft))
	paper.draw_polygon([r.position, r.position + Vector2(wide, 0), r.end, r.position + Vector2(0, h)], [lit, Color(RED, 0), Color(RED, 0), lit])
	paper.draw_rect(Rect2(r.position, Vector2(4, h)), Color(1.0, 0.28, 0.2))
	var o := r.position + Vector2(20, 0)
	paper.draw_string(font, o + Vector2(0, 19), "TUTORIAL   %d / %d" % [step + 1, STEPS.size()], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(PALE, 0.75))
	paper.draw_multiline_string(font, o + Vector2(0, 28 + font.get_ascent(22)), what, HORIZONTAL_ALIGNMENT_LEFT, inner, 22, -1, Color.WHITE)
	if why != "":
		var y := 32 + font.get_multiline_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, inner, 22).y
		paper.draw_multiline_string(font, o + Vector2(0, y + font.get_ascent(16)), why, HORIZONTAL_ALIGNMENT_LEFT, inner, 16, -1, AMBER if hint != "" else PALE)

func _draw_end(font: Font) -> void:
	var soft := clampf((game.hud.end_time - 2.0) / 1.5, 0.0, 1.0)
	var w := paper.size.x
	var y := paper.size.y
	for line: Array in [[0.70, "TUTORIAL COMPLETE", 48], [0.77, "The real facility is bigger, different every time, and it does not let you try again.", 18], [0.84, "Enter or Esc for the menu", 16]]:
		paper.draw_string_outline(font, Vector2(0, y * line[0]), line[1], HORIZONTAL_ALIGNMENT_CENTER, w, line[2], 4 + line[2] / 8, Color(0, 0.01, 0.03, 0.8 * soft))
		paper.draw_string(font, Vector2(0, y * line[0]), line[1], HORIZONTAL_ALIGNMENT_CENTER, w, line[2], Color(1, 1, 1, soft))
