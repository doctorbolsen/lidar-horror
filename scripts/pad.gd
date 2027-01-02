extends Node
## Playing with a controller. Autoloaded as Pad.
##
## In the run its buttons set off the same actions as the keys: see PADS in Settings. In
## menus, at a panel and at the office board it speaks the keyboard's language instead: the
## D-pad and the left stick are the arrows, and the buttons Enter, Esc and a few others, so
## that no screen has to know about controllers. Whichever was used last, this or the
## keyboard and mouse, decides what the prompts say.

enum Mode { PLAY, MENU, HACK, TYPING }

const DEAD := 0.16 ## how far a stick has to go before it counts
const FLICK := Vector2(0.60, 0.40) ## pushed this far it is an arrow key, and let go here
const PULL := 0.45 ## the same for a trigger
const REPEAT := Vector2(0.40, 0.12) ## seconds before an arrow repeats, and then between them
const TURN := Vector2(3.3, 2.1) ## radians a second at full tilt, across and up
const HOLD := 0.4 ## seconds: shorter is a tap
const ARROWS := {JOY_BUTTON_DPAD_UP: KEY_UP, JOY_BUTTON_DPAD_DOWN: KEY_DOWN, JOY_BUTTON_DPAD_LEFT: KEY_LEFT, JOY_BUTTON_DPAD_RIGHT: KEY_RIGHT}
const MENU_KEYS := {JOY_BUTTON_A: KEY_ENTER, JOY_BUTTON_B: KEY_ESCAPE, JOY_BUTTON_BACK: KEY_TAB}

## What the buttons are called: on most, on a PlayStation's, and on a Nintendo's, where
## the same places have other letters.
const NAMES := {
	JOY_BUTTON_A: ["A", "Cross", "B"], JOY_BUTTON_B: ["B", "Circle", "A"], JOY_BUTTON_X: ["X", "Square", "Y"], JOY_BUTTON_Y: ["Y", "Triangle", "X"],
	JOY_BUTTON_BACK: ["View", "Share", "-"], JOY_BUTTON_GUIDE: ["Guide", "PS", "Home"], JOY_BUTTON_START: ["Menu", "Options", "+"],
	JOY_BUTTON_LEFT_STICK: ["L3", "L3", "L stick in"], JOY_BUTTON_RIGHT_STICK: ["R3", "R3", "R stick in"],
	JOY_BUTTON_LEFT_SHOULDER: ["LB", "L1", "L"], JOY_BUTTON_RIGHT_SHOULDER: ["RB", "R1", "R"],
	JOY_BUTTON_DPAD_UP: ["D-pad up", "D-pad up", "D-pad up"], JOY_BUTTON_DPAD_DOWN: ["D-pad down", "D-pad down", "D-pad down"],
	JOY_BUTTON_DPAD_LEFT: ["D-pad left", "D-pad left", "D-pad left"], JOY_BUTTON_DPAD_RIGHT: ["D-pad right", "D-pad right", "D-pad right"]}
const TRIGGERS := {JOY_AXIS_TRIGGER_LEFT: ["LT", "L2", "ZL"], JOY_AXIS_TRIGGER_RIGHT: ["RT", "R2", "ZR"]}

var game: Game ## tells us which screen is up
var active := false ## the controller was used last
var device := 0
var make := 0 ## which of the NAMES
var crouched := false ## a tap crouches, and another stands up again
var sprinting := false ## a tap, until you let go of the stick or crouch
var _pulled := {} ## trigger -> whether it is in
var _way := Vector2i.ZERO ## where the left stick points, as an arrow
var _arrow := KEY_NONE ## the one being held
var _again := 0.0
var _down := -1.0 ## how long the one that also puts the objectives away has been down; below 0 if that is done
var _talking := false ## what comes in now are our own keys

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Input.joy_connection_changed.connect(_plugged)

func _plugged(id: int, there: bool) -> void:
	if there or id != device or not active:
		return
	_use(false)
	# Nobody should be caught because a battery went flat
	if game and game.state == Game.State.PLAY and not game.co_op() and not game.paused and not game.player.busy and game.kill_clock < 0.0:
		game.set_paused(true)

func _use(on: bool, id := 0) -> void:
	if on and (not active or id != device):
		device = id
		var called := Input.get_joy_name(id).to_lower()
		make = 1 if ["ps3", "ps4", "ps5", "playstation", "dualshock", "dualsense", "sony"].any(func(s: String) -> bool: return s in called) else \
			2 if ["nintendo", "switch", "joy-con"].any(func(s: String) -> bool: return s in called) else 0
	if active == on:
		return
	active = on
	calm()

## Nothing is held any more: a new run, or the keyboard has taken over.
func calm() -> void:
	crouched = false
	sprinting = false
	_arrow = KEY_NONE
	_down = -1.0

# --- What is on the screen ---

func mode() -> Mode:
	if game == null:
		return Mode.MENU
	if game.warning.visible or game.options.page != OptionsUI.Page.NONE:
		return Mode.MENU
	if game.address.visible or _speller():
		return Mode.TYPING
	if game.state != Game.State.PLAY or game.paused or game.tips.holding() or game.board.visible:
		return Mode.MENU
	return Mode.HACK if game.hack.visible else Mode.PLAY

## Where a name is being written, if one is: the player's, or a saved building's.
func _speller() -> Node:
	if game.customise.typing():
		return game.customise
	return game.custom_ui.presets.line if game.custom_ui.presets.typing() else null

# --- What comes in ---

func _input(e: InputEvent) -> void:
	if _talking:
		return
	if e is InputEventKey or e is InputEventMouseButton:
		_use(false)
	elif e is InputEventMouseMotion:
		if e.relative.length() > 6.0: # not a knock against the table
			_use(false)
	elif e is InputEventJoypadButton:
		if e.pressed:
			_use(true, e.device)
		if _button(e.button_index, e.pressed):
			get_viewport().set_input_as_handled()
	elif e is InputEventJoypadMotion:
		# One of these arrives for every hair it moves. What listens wants to hear of it once.
		get_viewport().set_input_as_handled()
		_axis(e)

## True if nobody else is to hear of it.
func _button(b: JoyButton, down: bool) -> bool:
	var now := mode()
	if ARROWS.has(b) and (now != Mode.PLAY or not down and _arrow == ARROWS[b]):
		_hold(ARROWS[b] if down else KEY_NONE)
		return true
	if b == JOY_BUTTON_START:
		if down:
			var away: bool = now in [Mode.PLAY, Mode.HACK] or game and game.state == Game.State.PLAY and not game.tips.holding()
			press(KEY_ESCAPE if away else KEY_ENTER)
		return true
	if now == Mode.PLAY and b == JOY_BUTTON_BACK and game.job.any():
		_view(down)
		return true
	if now == Mode.PLAY:
		if down:
			_tapped(Settings.pad_button(b))
		return false
	if down:
		if now == Mode.TYPING and b in [JOY_BUTTON_X, JOY_BUTTON_Y]:
			if _speller():
				_speller().extra(b == JOY_BUTTON_X)
			else:
				_paste()
		elif now == Mode.HACK and b == JOY_BUTTON_A:
			press(KEY_SPACE)
		elif b in [JOY_BUTTON_X, JOY_BUTTON_Y]:
			_extra(b)
		elif MENU_KEYS.has(b):
			press(MENU_KEYS[b])
	return true

## Held, this button slides the objectives of the run in or out (see JobUI), so that what it
## is there for otherwise has to wait until it is let go.
func _view(down: bool) -> void:
	var tapped := _down >= 0.0 and not down
	_down = 0.0 if down else -1.0
	var action := Settings.pad_button(JOY_BUTTON_BACK)
	if not tapped or action == "":
		return
	_tapped(action)
	for on: bool in [true, false]:
		var tell := InputEventAction.new()
		tell.action = action
		tell.pressed = on
		_say(tell)

## Copy and the friend's code in the lobby; skipping the cards about the tools.
func _extra(b: JoyButton) -> void:
	if game == null or game.options.page != OptionsUI.Page.NONE:
		return
	if game.state == Game.State.LOBBY:
		press(KEY_C if b == JOY_BUTTON_X else KEY_R)
	elif game.tips.holding() and not game.paused:
		press(KEY_BACKSPACE if b == JOY_BUTTON_X else KEY_N)

func _axis(e: InputEventJoypadMotion) -> void:
	if TRIGGERS.has(e.axis):
		var was: bool = _pulled.get(e.axis, false)
		var now := e.axis_value > (PULL * 0.7 if was else PULL)
		if now == was:
			return
		_pulled[e.axis] = now
		if now:
			_use(true, e.device)
		if mode() not in [Mode.PLAY, Mode.HACK]:
			return
		var action := Settings.pad_button(Settings.trigger(e.axis))
		if action == "":
			return
		if now and mode() == Mode.PLAY:
			_tapped(action)
		var tell := InputEventAction.new()
		tell.action = action
		tell.pressed = now
		_say(tell)
		return
	if absf(e.axis_value) > 0.35:
		_use(true, e.device)
	if e.axis not in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y] or e.device != device:
		return
	var at := stick(JOY_AXIS_LEFT_X, e)
	var to := Vector2i.ZERO
	var most := maxf(absf(at.x), absf(at.y))
	if most > (FLICK.y if _way != Vector2i.ZERO else FLICK.x):
		to = Vector2i(int(signf(at.x)), 0) if absf(at.x) > absf(at.y) else Vector2i(0, int(signf(at.y)))
	if to == _way:
		return
	_way = to
	# At a panel the stick is for turning dials, unless the lock wants one step at a time
	if mode() == Mode.PLAY or mode() == Mode.HACK and game.hack.kind not in [HackUI.Kind.MEMORY, HackUI.Kind.CIRCUIT]:
		_hold(KEY_NONE)
		return
	_hold({Vector2i.UP: KEY_UP, Vector2i.DOWN: KEY_DOWN, Vector2i.LEFT: KEY_LEFT, Vector2i.RIGHT: KEY_RIGHT}.get(to, KEY_NONE))

## Crouching and sprinting: nobody can hold a stick down and steer with it.
func _tapped(action: String) -> void:
	if action == "crouch":
		crouched = not crouched
		sprinting = false
	elif action == "sprint":
		sprinting = not sprinting
		crouched = false

func _process(dt: float) -> void:
	if sprinting and stick(JOY_AXIS_LEFT_X).length() < 0.3 and not Input.is_action_pressed("sprint"):
		sprinting = false
	if _down >= 0.0:
		_down += dt
		if mode() != Mode.PLAY:
			_down = -1.0
		elif _down >= HOLD:
			_down = -1.0
			game.job_ui.toggle()
	if _arrow == KEY_NONE:
		return
	if mode() in [Mode.PLAY, Mode.HACK]:
		_arrow = KEY_NONE
		return
	_again -= dt
	if _again <= 0.0:
		_again = REPEAT.y
		_arrowed()

func _hold(k: Key) -> void:
	_arrow = k
	_again = REPEAT.x
	if k != KEY_NONE:
		_arrowed()

func _arrowed() -> void:
	if mode() == Mode.TYPING and _speller():
		_speller().spell(_arrow)
	elif mode() == Mode.TYPING:
		_spell(_arrow)
	else:
		press(_arrow)

# --- Keys of our own ---

func press(k: Key) -> void:
	for down: bool in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		_say(e)

func _say(e: InputEvent) -> void:
	_talking = true
	get_viewport().push_input(e)
	_talking = false

# --- A code, one letter at a time ---

## Up and down change the last letter, right goes on to the next, left takes it away.
func _spell(k: Key) -> void:
	var plain := ""
	for l in game.address.text.to_upper():
		if l in Reach.LETTERS:
			plain += l
	var last := Reach.LETTERS.find(plain.right(1)) if plain else -1
	match k:
		KEY_RIGHT:
			if plain.length() < 12:
				plain += Reach.LETTERS[0]
		KEY_LEFT:
			plain = plain.left(-1)
		_:
			var step := 1 if k == KEY_DOWN else -1
			plain = plain.left(-1) + Reach.LETTERS[posmod(last + step, Reach.LETTERS.length()) if last >= 0 else 0]
	_show_code(plain)
	MenuRows.tick(game)

func _show_code(plain: String) -> void:
	var parts := PackedStringArray()
	for i in range(0, plain.length(), 4):
		parts.append(plain.substr(i, 4))
	game.address.text = "-".join(parts)
	game.address.caret_column = game.address.text.length()

func _paste() -> void:
	var had := DisplayServer.clipboard_get().strip_edges().left(game.address.max_length)
	if had:
		game.address.text = had
		game.address.caret_column = had.length()
		MenuRows.tick(game, "key")

# --- Sticks ---

## Where a stick is, without the play round the middle. Give the event if there is one: it
## is news that Input may not have yet.
func stick(x_axis: JoyAxis, e: InputEventJoypadMotion = null) -> Vector2:
	var at := Vector2(Input.get_joy_axis(device, x_axis), Input.get_joy_axis(device, (x_axis + 1) as JoyAxis))
	if e:
		at[int(e.axis - x_axis)] = e.axis_value
	var far := at.length()
	return at / far * clampf(inverse_lerp(DEAD, 0.96, far), 0.0, 1.0) if far > DEAD else Vector2.ZERO

## How far to turn in this frame, in radians. Gentle near the middle, for aiming.
func turn(dt: float) -> Vector2:
	if not active:
		return Vector2.ZERO
	var at := stick(JOY_AXIS_RIGHT_X)
	return at * at.length() * TURN * Settings.stick * dt

## A button is down right now, whatever it is bound to.
func held(b: JoyButton) -> bool:
	return active and Input.is_joy_button_pressed(device, b)

# --- Words ---

func name_of(b: JoyButton) -> String:
	return NAMES[b][make] if NAMES.has(b) else "Button %d" % b

## The same sentence for whatever is in your hands: [Enter] is [A] on a controller.
func says(text: String) -> String:
	if not active:
		return text
	for w: Array in [["Arrows or mouse", "D-pad or stick"], ["[Enter] or click a line", "[Enter] on a line"], ["Press any key", "Press any button"], ["change its key", "change its button"], ["[Space] / click", "[Space]"],
			["[Enter]", JOY_BUTTON_A], ["[Space]", JOY_BUTTON_A], ["[Esc]", JOY_BUTTON_B], ["[Tab]", JOY_BUTTON_BACK], ["[C]", JOY_BUTTON_X], ["[R]", JOY_BUTTON_Y], ["[Backspace]", JOY_BUTTON_X], ["[N]", JOY_BUTTON_Y]]:
		text = text.replace(w[0], w[1] if w[1] is String else "[%s]" % name_of(w[1]))
	return text
