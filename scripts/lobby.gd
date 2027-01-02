class_name Lobby
extends Control
## The co-op lobby: the code, who is here, and what the host has chosen.
##
## Left and right change the row that has the arrows beside it, which is how hard it will be
## unless you went up or down to another. [Enter] starts, wherever you are, but on CHANGE.

const LEFT := 626.0 ## how wide the choices are
const RIGHT := 214.0 ## and the names
const AREA := 224.0 ## how tall both are
const TOP := 92.0
const BETWEEN := 38.0
const SMALL := 560.0 ## the cabinet, while there is nobody to show and nothing to choose
const TALL := 32.0
const SLOT := AREA / Game.MAX_PLAYERS

var game: Game
var age := 0.0
var on := "level" ## the row that left and right change: one of rows()
var here: Array[int] = [] ## peer ids: the host, and then everybody in the order they came

func _process(dt: float) -> void:
	age += dt
	visible = game.state == Game.State.LOBBY and not game.custom_ui.visible
	if game.state == Game.State.LOBBY:
		_count()
	else:
		on = "level"
		here.clear()
	queue_redraw()

func hosting() -> bool:
	return game.multiplayer.is_server() and game.reach.way != Reach.Way.NONE

## In a game, as the host or as a guest who has got through.
func joined() -> bool:
	return hosting() or game.multiplayer.multiplayer_peer is ENetMultiplayerPeer and not game.multiplayer.get_peers().is_empty()

## Who is here. Nobody changes places when somebody comes or goes.
func _count() -> void:
	var now: Array[int] = []
	if joined():
		now.append(1)
		now.append_array(game.multiplayer.get_peers())
		now.append(game.multiplayer.get_unique_id())
	here = here.filter(func(id: int) -> bool: return id in now)
	for id in now:
		if id not in here:
			here.append(id)
	if here and here[0] != 1:
		here.erase(1)
		here.push_front(1)

# --- Choosing ---

## What the host can change at the moment, from the top down.
func rows() -> Array:
	return ["mode", "level"] + (Game.WANTS.keys() if game.mode == Game.Mode.CONTRACTED else []) + (["custom"] if game.level == Levels.CUSTOM else [])

func row() -> String:
	return on if on in rows() else "level"

func _change(by: int) -> void:
	if by == 0:
		return
	match row():
		"mode":
			MenuRows.tick(self)
			game.choose_mode(game.mode + by)
		"level":
			MenuRows.tick(self)
			game.choose_level(game.level + by)
		"custom": pass
		_:
			if game.wants[row()] != (by > 0):
				_flip(row())

func _flip(id: String) -> void:
	MenuRows.tick(self, "key")
	var to := game.wants.duplicate()
	to[id] = not to[id]
	game.choose_wants(to)

func _unhandled_input(e: InputEvent) -> void:
	if game.state != Game.State.LOBBY or game.title.covered():
		return
	if game.address.visible: # the keys are for the code, unless it has lost them
		if e.is_action_pressed("pause"):
			get_viewport().set_input_as_handled()
			game.close_address()
		return
	if MenuRows.click(e):
		if hosting():
			_clicked(MenuRows.pointer)
		return
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	var way := MenuRows.way(e)
	if e.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		game.to_menu()
	elif e.keycode == KEY_C and game.reach.code:
		get_viewport().set_input_as_handled()
		DisplayServer.clipboard_set(game.reach.code)
		game.menu_note = "Copied"
	elif not hosting():
		return
	elif e.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		get_viewport().set_input_as_handled()
		if row() == "custom":
			MenuRows.tick(self, "key")
			game.custom_ui.open()
		else:
			game.start()
	elif e.keycode == KEY_R and game.reach.way in [Reach.Way.OPEN, Reach.Way.KNOCK, Reach.Way.SHUT]:
		get_viewport().set_input_as_handled()
		game.menu_note = ""
		game.ask_address()
	elif way.x != 0:
		get_viewport().set_input_as_handled()
		_change(way.x)
	elif way.y != 0:
		get_viewport().set_input_as_handled()
		var all := rows()
		on = all[clampi(all.find(row()) + way.y, 0, all.size() - 1)]
		MenuRows.tick(self)

func _clicked(at: Vector2) -> void:
	for i in Title.MODES.size():
		if mode_plate(i).has_point(at):
			get_viewport().set_input_as_handled()
			on = "mode"
			_change(i - game.mode)
	for i in Levels.CUSTOM + 1:
		if level_plate(i).has_point(at):
			get_viewport().set_input_as_handled()
			on = "level"
			_change(i - game.level)
			return # or CHANGE would be there the moment CUSTOM is
	for id: String in rows():
		if id == "custom" and change_plate().has_point(at):
			get_viewport().set_input_as_handled()
			MenuRows.tick(self, "key")
			game.custom_ui.open()
		elif id in Game.WANTS and want_plate(Game.WANTS.keys().find(id)).has_point(at):
			get_viewport().set_input_as_handled()
			on = id
			_flip(id)

# --- Where things are ---

func _box() -> Rect2:
	var px := Vector2(LEFT + BETWEEN + RIGHT + Style.PAD * 2.0, _tall())
	if not joined():
		px.x = SMALL
	return Rect2(((size - px) / 2).floor(), px)

func _tall() -> float:
	return (TOP + AREA + 18.0 if joined() else 126.0) + (82.0 if _well() else 0.0) + _lines().size() * 24.0 + (52.0 if game.address.visible else 0.0) \
		+ (26.0 if hosting() else 0.0) + 26.0 + Style.PAD

func _well() -> bool:
	return hosting() or game.reach.code != ""

func _from() -> Vector2:
	return _box().position + Vector2(Style.PAD, TOP)

func mode_plate(i: int) -> Rect2:
	return Rect2(_from() + Vector2(i * 210, 0), Vector2(204, TALL))

func level_plate(i: int) -> Rect2:
	return Rect2(_from() + Vector2(i * 126, 44), Vector2(120, TALL))

func want_plate(i: int) -> Rect2:
	return Rect2(_from() + Vector2(0, 124 + i * 35), Vector2(268, 29))

func change_plate() -> Rect2:
	return Rect2(_from() + Vector2(4 * 126, 124), Vector2(120, 29))

## Where the names stand, one below the other.
func _slot(i: int) -> Vector2:
	return _from() + Vector2(LEFT + BETWEEN, (i + 0.5) * SLOT)

# --- Drawing ---

func _lines() -> Array[String]:
	var reach := game.reach
	if hosting():
		if game.address.visible:
			return ["The code your friend sees:"]
		match reach.way:
			Reach.Way.HOME:
				return ["No internet. Friends on this network can still join."]
			Reach.Way.SHUT:
				return ["This network is closed to the outside.", "Friends elsewhere need Tailscale, or UDP port %d open." % reach.port]
			Reach.Way.OPEN, Reach.Way.KNOCK:
				return ["Friends type this in under CO-OP, JOIN.", Pad.says("If one of them is shown a code, press [R].")]
	elif reach.code:
		return ["No answer yet. Tell the host this code.", "They press [R] and type it in."]
	return []

## Waiting for the others: a cabinet with the code in its window.
func _draw() -> void:
	if game.state != Game.State.LOBBY:
		return
	var reach := game.reach
	var host := hosting()
	var typing := game.address.visible
	var r := _box()
	Style.panel(self, r)
	Style.stencil(self, r.position + Vector2(Style.PAD + 4, Style.PAD + 38), "CO-OP", MenuRows.HEAD_PX, Style.BONE, Color(0.22, 0.22, 0.21))
	var y := 126.0
	if joined():
		_choices(host)
		_names()
		if game.menu_note:
			Style.tape(self, r.position + Vector2(210, Style.PAD + 8), game.menu_note, 16)
		y = TOP + AREA + 18.0
	else:
		_centred(r, 112, game.menu_note, 20, Style.BONE)
	if _well():
		var glass := Rect2(r.position + Vector2((r.size.x - 440) / 2, y), Vector2(440, 58))
		draw_rect(glass, Color(0.02, 0.022, 0.02))
		Style.bevel(self, glass, true, 1.5)
		var shown := reach.code
		if shown == "":
			shown = "- - - -" if reach.way == Reach.Way.HOME else ". . . .".left(1 + int(age * 3.0) % 4 * 2)
		draw_string(Style.DIAL, glass.position + Vector2(0, 41), shown, HORIZONTAL_ALIGNMENT_CENTER, glass.size.x, 38, Color(0.66, 0.74, 0.60))
		y += 82.0
	for l in _lines():
		y += 24.0
		_centred(r, y - 6.0, l, 17, Style.BONE)
	if typing:
		game.address.position = r.position + Vector2((r.size.x - 320) / 2, y + 6.0)
		y += 52.0
	if host:
		_centred(r, y + 20.0, "This network:  " + "   ".join(_addresses().slice(0, 3)), Style.SMALL, MenuRows.PALE)
	_centred(r, r.size.y - Style.PAD + 2, Pad.says("     ".join(_keys(host, typing))), 17, Color(0.88, 0.36, 0.25))

func _keys(host: bool, typing: bool) -> PackedStringArray:
	var code := game.reach.code
	if typing:
		return ["D-pad: letters", "[C] Paste", "[Enter] Let them in", "[Esc] Back"] if Pad.active else ["[Enter] Let them in", "[Esc] Back"]
	var keys := PackedStringArray()
	if host:
		keys.append("[Enter] Change" if row() == "custom" else "[Enter] Start")
	if code:
		keys.append("[C] Copy")
	if host and code:
		keys.append("[R] Friend's code")
	keys.append("[Esc] Cancel" if host else "[Esc] Leave")
	return keys

## What is to be played: the host's to choose, and everybody's to see.
func _choices(host: bool) -> void:
	for i in Title.MODES.size():
		MenuRows.row(self, mode_plate(i), Title.MODES[i], i == game.mode, "", -1.0, 18)
	for i in Levels.CUSTOM + 1:
		var at := level_plate(i)
		MenuRows.row(self, at, Levels.name_of(i), i == game.level, "", -1.0, 17)
		MenuRows.words(self, at.position + Vector2(MenuRows.IN, 49), Levels.note_of(i), Style.SMALL, MenuRows.PALE)
		var best := Title.best_of(game, i, true)
		if best > 0.0:
			MenuRows.words(self, at.position + Vector2(MenuRows.IN, 66), "best " + Levels.clock(best), Style.SMALL, MenuRows.PALE)
	if game.mode == Game.Mode.CONTRACTED:
		for i in Title.WANTS.size():
			var id: String = Game.WANTS.keys()[i]
			MenuRows.row(self, want_plate(i), Title.WANTS[i], false, "", -1.0, 18)
			MenuRows.switch(self, want_plate(i), game.wants[id], host and row() == id)
	if host and game.level == Levels.CUSTOM:
		MenuRows.row(self, change_plate(), Title.CHANGE, row() == "custom", "", -1.0, 17)
	if not host or game.address.visible:
		return
	# Two arrows beside what left and right will change
	var all := Rect2(mode_plate(0).position, mode_plate(2).end - mode_plate(0).position)
	if row() == "level":
		all = Rect2(level_plate(0).position, level_plate(4).end - level_plate(0).position)
	elif row() == "custom":
		return # its lamp will do
	elif row() != "mode":
		all = want_plate(Game.WANTS.keys().find(row()))
	for side: float in [-1.0, 1.0]:
		var tip := Vector2(all.get_center().x + side * (all.size.x / 2 + 15), all.get_center().y)
		draw_colored_polygon([tip, tip + Vector2(-side * 9, -7), tip + Vector2(-side * 9, 7)], Color(0.88, 0.36, 0.25))

## Everybody who is in it, each with a lamp, and dark ones for the places that are left.
func _names() -> void:
	for i in Game.MAX_PLAYERS:
		var at := _slot(i)
		Style.lamp(self, at, 1.0 if i < here.size() else 0.0, 7.0, Color(0.25, 0.5, 0.2))
		if i < here.size():
			sign_for(self, game, at + Vector2(20, 6), here[i], 18, RIGHT - 20)
	var count := "%d / %d" % [here.size(), Game.MAX_PLAYERS]
	draw_string(Style.DIAL, Vector2(_slot(0).x, _from().y - 26), count, HORIZONTAL_ALIGNMENT_RIGHT, RIGHT, 20, Style.BONE)

## Somebody's name in their own colour, readable on steel, and never wider than `wide`.
static func sign_for(to: CanvasItem, g: Game, p: Vector2, peer: int, px: int, wide: float) -> void:
	var called := g.profiles.name_of(peer)
	if Style.wide_of(called, px) > wide:
		while called and Style.wide_of(called + "..", px) > wide:
			called = called.left(-1)
		called = called.strip_edges() + ".."
	to.draw_string_outline(Style.BODY, p, called, HORIZONTAL_ALIGNMENT_LEFT, -1, px, 4, Color(0, 0, 0, 0.85))
	to.draw_string(Style.BODY, p, called, HORIZONTAL_ALIGNMENT_LEFT, -1, px, g.profiles.colour_of(peer))

func _centred(r: Rect2, y: float, text: String, px: int, col: Color) -> void:
	draw_string(Style.BODY, r.position + Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, px, col)

## Addresses other computers are likely to be able to reach.
func _addresses() -> PackedStringArray:
	var out := PackedStringArray()
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254."):
			out.append(a if game.reach.port == Reach.PORT else "%s:%d" % [a, game.reach.port])
	return out
