extends Node
## What the player has chosen, kept between games in user://settings.cfg.
## Autoloaded as Settings. Read values straight off it; call save() after a change.
## It also owns the key bindings: key("crank") is the name of the key bound to it now,
## and "{crank}".format(Settings.names()) puts it in a sentence.

signal changed

const FILE := "user://settings.cfg"
const KEPT := ["fullscreen", "volumes", "mouse", "stick", "tips", "keys", "pads", "level", "gfx", "vsync", "best", "book", "mode", "wants", "custom", "called", "hue", "guise", "trail", "presets"]
## The volume controls, in the order to show them. Which sound is on which: Sfx.CHANNEL.
const CHANNELS := [["master", "Master"], ["ambience", "Ambience"], ["entity", "Entity"], ["tools", "Tools and player"], ["facility", "Facility"], ["interface", "Interface"], ["music", "Music"]]
const MOUSE_RANGE := Vector2(0.2, 3.0)
## Physical keys, or mouse buttons as negative numbers. The first can be changed; any
## others go on working too, unless something else is put on them.
const DEFAULTS := {
	"forward": [KEY_W, KEY_UP], "back": [KEY_S, KEY_DOWN], "left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT], "crouch": [KEY_CTRL, KEY_C], "breath": [KEY_SPACE], "interact": [KEY_E],
	"tool_lidar": [KEY_1], "tool_radar": [KEY_2], "tool_flash": [KEY_3], "tool_tracker": [KEY_4], "tool_pinger": [KEY_0], "tool_swap": [KEY_Q],
	"use_tool": [-MOUSE_BUTTON_LEFT], "crank": [KEY_R], "smack": [KEY_F], "spread_up": [-MOUSE_BUTTON_WHEEL_UP], "spread_down": [-MOUSE_BUTTON_WHEEL_DOWN],
}
## The same for a controller: buttons and triggers, as button() and trigger() number them.
## You always walk with the left stick and look with the right one.
const PADS := {
	"sprint": -100 - JOY_BUTTON_LEFT_STICK, "crouch": -100 - JOY_BUTTON_B, "breath": -100 - JOY_BUTTON_LEFT_SHOULDER, "interact": -100 - JOY_BUTTON_A,
	"tool_lidar": -100 - JOY_BUTTON_DPAD_LEFT, "tool_radar": -100 - JOY_BUTTON_DPAD_RIGHT, "tool_flash": -100 - JOY_BUTTON_Y, "tool_tracker": -100 - JOY_BUTTON_RIGHT_STICK,
	"tool_pinger": -100 - JOY_BUTTON_BACK, "tool_swap": -100 - JOY_BUTTON_RIGHT_SHOULDER,
	"use_tool": -200 - JOY_AXIS_TRIGGER_RIGHT, "crank": -200 - JOY_AXIS_TRIGGER_LEFT, "smack": -100 - JOY_BUTTON_X,
	"spread_up": -100 - JOY_BUTTON_DPAD_UP, "spread_down": -100 - JOY_BUTTON_DPAD_DOWN,
}
const WALK := {"forward": [JOY_AXIS_LEFT_Y, -1.0], "back": [JOY_AXIS_LEFT_Y, 1.0], "left": [JOY_AXIS_LEFT_X, -1.0], "right": [JOY_AXIS_LEFT_X, 1.0]}
## These always do the same thing.
const RESERVED := [KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER, KEY_TAB, KEY_F1, KEY_F2, KEY_F3, KEY_F4, KEY_F5, KEY_F6, KEY_F7, KEY_F8, KEY_F9, KEY_F10, KEY_F11]
const BUTTONS := {MOUSE_BUTTON_LEFT: "Left mouse", MOUSE_BUTTON_RIGHT: "Right mouse", MOUSE_BUTTON_MIDDLE: "Middle mouse", MOUSE_BUTTON_WHEEL_UP: "Wheel up", MOUSE_BUTTON_WHEEL_DOWN: "Wheel down", MOUSE_BUTTON_XBUTTON1: "Mouse 4", MOUSE_BUTTON_XBUTTON2: "Mouse 5"}

var fullscreen := false
var volumes := {} ## channel -> 0 to 1; every one of CHANNELS is always in it
var mouse := 1.0 ## times Tuning.MOUSE_SENS
var stick := 1.0 ## times Pad.TURN
var level: int = Levels.MEDIUM ## the difficulty last played
var mode: int = Game.Mode.ESCAPE ## and how it was played
var wants := Game.WANTS.duplicate() ## the optional objectives that are switched on for CONTRACTED
var custom := CustomRules.DEFAULTS.duplicate() ## the choices for Levels.CUSTOM
var called := "" ## the player's name; empty for none
var hue := "" ## the colour of it, and of their trail: an id, see Profiles; empty goes by the player's number
var guise := "" ## the effect on the name; empty for none
var trail := "" ## the effect on it; empty for none
var presets: Array = [] ## custom buildings that were saved: [name, choices], oldest first. See CustomRules.checked_presets
var gfx := Graphics.HIGH.duplicate() ## what the graphics card has to do: see Graphics
var vsync := true
var best := {} ## the quickest way out, in seconds: see best_time
var book := 2 ## how those are numbered
const TOGETHER := 100 ## the co-op ones begin here
var tips := true ## explain the tools at the start of a run
var keys := {} ## action -> its key, as in DEFAULTS, only where it differs from the default
var pads := {} ## the same for the controller, as in PADS
var persist := true ## the tests turn this off

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_check_volumes()
	if Array(OS.get_cmdline_args()).any(func(a: String) -> bool: return a.begins_with("res://tests/")):
		persist = false # never touch, or depend on, what the real player chose
		tips = false
	else:
		gfx = Graphics.suggested()
	load_file()
	apply()

func load_file(path := FILE) -> void:
	var f := ConfigFile.new()
	if (not persist and path == FILE) or f.load(path) != OK:
		return
	for id: String in KEPT:
		var v: Variant = f.get_value("settings", id, get(id))
		if typeof(v) == typeof(get(id)):
			set(id, v)
	# Nonsense in the file must not leave somebody unable to play
	if not f.has_section_key("settings", "volumes"): # from when there was only one
		volumes = {"master": f.get_value("settings", "volume", 1.0)}
	_check_volumes()
	mouse = clampf(mouse, MOUSE_RANGE.x, MOUSE_RANGE.y)
	stick = clampf(stick, MOUSE_RANGE.x, MOUSE_RANGE.y)
	level = clampi(level, 0, Levels.CUSTOM)
	mode = clampi(mode, 0, Game.Mode.size() - 1)
	wants = Game.checked_wants(wants)
	custom = CustomRules.checked(custom)
	presets = CustomRules.checked_presets(presets)
	gfx = Graphics.checked(gfx)
	if not f.has_section_key("settings", "book"): # from when there were three levels, and co-op came right after them
		for id in [3, 4, 5]:
			if best.has(id):
				best[id - 3 + TOGETHER] = best[id]
				best.erase(id)
	book = 2
	for id: Variant in best.keys():
		if not id is int or id < 0 or id % TOGETHER >= Levels.ALL.size() or id >= TOGETHER * 2 or not (best[id] is float) or not is_finite(best[id]) or best[id] <= 0.0:
			best.erase(id)
	var lost := []
	for action: Variant in keys.keys():
		if not DEFAULTS.has(action) or not keys[action] is int or not bindable(keys[action]):
			keys.erase(action)
			lost.append(action)
	# Tab, say, was not always taken. What has to give it up gets its own key back, or if that
	# went to something else meanwhile, one that is free
	for action: Variant in lost:
		if DEFAULTS.has(action):
			var used := DEFAULTS.keys().filter(func(a: String) -> bool: return a != action).map(main_code)
			var free: Array = ([action] + DEFAULTS.keys()).map(func(a: String) -> int: return DEFAULTS[a][0]).filter(func(code: int) -> bool: return code not in used)
			if free[0] != DEFAULTS[action][0]:
				keys[action] = free[0]
	for action: Variant in pads.keys():
		if not PADS.has(action) or not pads[action] is int or not pad_bindable(pads[action]):
			pads.erase(action)

## Every channel, and nothing else, with a sensible number in it.
func _check_volumes() -> void:
	var kept := {}
	for c: Array in CHANNELS:
		var v: Variant = volumes.get(c[0], 1.0)
		kept[c[0]] = clampf(v, 0.0, 1.0) if v is float or v is int else 1.0
	volumes = kept

func save(path := FILE) -> void:
	apply()
	changed.emit()
	if not persist and path == FILE:
		return
	var f := ConfigFile.new()
	for id: String in KEPT:
		f.set_value("settings", id, get(id))
	f.save(path)

func apply() -> void:
	for id: String in volumes:
		Sfx.set_volume(id, volumes[id])
	if fullscreen != is_full():
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)
	var sync := DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	if DisplayServer.window_get_vsync_mode() != sync and persist: # the tests measure without
		DisplayServer.window_set_vsync_mode(sync)
	for action: String in DEFAULTS:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action)
		for code in codes(action):
			InputMap.action_add_event(action, _event(code))
		InputMap.action_set_deadzone(action, Pad.DEAD if WALK.has(action) else Pad.PULL)
		if WALK.has(action):
			var push := InputEventJoypadMotion.new()
			push.device = -1 # whichever is in your hands
			push.axis = WALK[action][0]
			push.axis_value = WALK[action][1]
			InputMap.action_add_event(action, push)
		else:
			InputMap.action_add_event(action, _event(pad_code(action)))
	if not InputMap.has_action("pause"):
		InputMap.add_action("pause")
		InputMap.action_add_event("pause", _event(KEY_ESCAPE))

func is_full() -> bool:
	return DisplayServer.window_get_mode() in [DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]

## F11 works everywhere, whatever is on the screen.
func _input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_F11:
		get_viewport().set_input_as_handled()
		fullscreen = not fullscreen
		save()

# --- Best times ---

## Alone and with others are different things.
static func _which(how_hard: int, together: bool) -> int:
	return how_hard + (TOGETHER if together else 0)

## The quickest anybody got out on this computer, or 0.
func best_time(how_hard: int, together: bool) -> float:
	return best.get(_which(how_hard, together), 0.0)

## You got out in this time. True if that is the best yet.
func got_out(how_hard: int, together: bool, secs: float) -> bool:
	var had := best_time(how_hard, together)
	if secs <= 0.0 or had > 0.0 and secs >= had:
		return false
	best[_which(how_hard, together)] = secs
	save()
	return true

# --- Keys ---

func _event(code: int) -> InputEvent:
	if code <= -200:
		var t := InputEventJoypadMotion.new()
		t.device = -1
		t.axis = (-code - 200) as JoyAxis
		t.axis_value = 1.0
		return t
	if code <= -100:
		var j := InputEventJoypadButton.new()
		j.device = -1
		j.button_index = (-code - 100) as JoyButton
		return j
	if code < 0:
		var b := InputEventMouseButton.new()
		b.button_index = -code as MouseButton
		return b
	var k := InputEventKey.new()
	k.physical_keycode = code as Key
	return k

func main_code(action: String) -> int:
	return keys.get(action, DEFAULTS[action][0])

## Everything that sets off an action.
func codes(action: String) -> Array:
	var spare: Array = DEFAULTS[action].slice(1).filter(func(code: int) -> bool:
		return not DEFAULTS.keys().any(func(a: String) -> bool: return main_code(a) == code))
	return [main_code(action)] + spare

func bindable(code: int) -> bool:
	return BUTTONS.has(-code) if code < 0 else code > 0 and code not in RESERVED

## Put an action on a new key. Whatever was on it gets the old key instead, and is returned.
func bind(action: String, code: int) -> String:
	var old := main_code(action)
	var other := ""
	for a: String in DEFAULTS:
		if a != action and main_code(a) == code:
			other = a
	for change: Array in [[action, code], [other, old]]:
		if change[0] == "":
			continue
		if DEFAULTS[change[0]][0] == change[1]:
			keys.erase(change[0])
		else:
			keys[change[0]] = change[1]
	save()
	return other

# --- The controller's buttons ---

static func button(b: JoyButton) -> int:
	return -100 - b

static func trigger(a: JoyAxis) -> int:
	return -200 - a

func pad_code(action: String) -> int:
	return pads.get(action, PADS[action])

## What this button is for, or "".
func pad_button(code: int) -> String:
	if code >= 0: # a JoyButton as it is
		code = button(code as JoyButton)
	for action: String in PADS:
		if pad_code(action) == code:
			return action
	return ""

func pad_bindable(code: int) -> bool:
	return Pad.TRIGGERS.has(-code - 200) if code <= -200 else Pad.NAMES.has(-code - 100) and -code - 100 not in [JOY_BUTTON_START, JOY_BUTTON_GUIDE]

## Like bind(). There is a button for everything, so they always swap.
func bind_pad(action: String, code: int) -> String:
	var old := pad_code(action)
	var other := pad_button(code)
	if other == action:
		other = ""
	for change: Array in [[action, code], [other, old]]:
		if change[0] == "":
			continue
		if PADS[change[0]] == change[1]:
			pads.erase(change[0])
		else:
			pads[change[0]] = change[1]
	save()
	return other

func pad_name(action: String) -> String:
	if WALK.has(action):
		return "L stick"
	var code := pad_code(action)
	return Pad.TRIGGERS[-code - 200][Pad.make] if code <= -200 else Pad.name_of((-code - 100) as JoyButton)

func code_name(code: int) -> String:
	if code < 0:
		return BUTTONS.get(-code, "Mouse %d" % -code)
	var k := code as Key
	if DisplayServer.get_name() != "headless": # what is printed on this keyboard
		k = DisplayServer.keyboard_get_keycode_from_physical(k)
	return OS.get_keycode_string(k if k != KEY_NONE else code as Key)

func key(action: String) -> String:
	if Pad.active:
		return Pad.name_of(JOY_BUTTON_START) if action == "pause" else pad_name(action)
	return "Esc" if action == "pause" else code_name(main_code(action))

## Every action and its key in brackets, for String.format.
func names() -> Dictionary:
	var out := {}
	for action: String in DEFAULTS:
		out[action] = "[%s]" % key(action)
	return out
