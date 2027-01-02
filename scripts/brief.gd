class_name Brief
extends Control
## The first thing in a CONTRACTED run (Game.State.BRIEF): the contracts to choose from. Alone
## you pick one. In co-op everybody votes, and the host's computer counts. That a challenge
## and valuables come with it is not said here: only the host's computer knows which, and the
## others are told as the run begins.
##
## Opened by Game.start, and it ends in Game.launch. The world of the run before has been
## cleared away by then, on every computer, and the title's view stands behind it.

const VOTE_TIME := 30.0 ## seconds from the first vote to the count, at most
const HOLD := 1.5 ## and from the last: somebody may think better of it
const REVEAL := 1.6 ## how long everybody sees which it will be
const OFFERS := 3
const CARD := Vector2(330, 128)
const WIDE := CARD.x * OFFERS + Style.ASIDE * (OFFERS - 1)
const NAMES := 88.0 ## room for eight of them below a card, in two columns
const HEAD := 110.0

var game: Game
var offers: Array = [] ## the contracts on the cards
var _kept := {} ## what else is asked for: {valuables, challenge}, on the host's computer only
var votes := {} ## peer id -> which card; the host's count, which the others are told
var left := -1.0 ## seconds until they are counted; below 0 before the first vote
var picked := -1 ## the card it will be, once that is settled
var choice := 0 ## the card you are at
var _held := 0.0 ## seconds since everybody had voted (host)
var _shown := 0.0 ## seconds since it was settled (host)
var _mouse := Vector2.ZERO

func _ready() -> void:
	visible = false
	multiplayer.peer_connected.connect(_came)
	multiplayer.peer_disconnected.connect(_went)

## Host only, with what Job.draw made. Without a contract to choose the run simply begins.
func open(what: Dictionary) -> void:
	var cards := checked(what.get("offers"))
	if cards.is_empty():
		game.launch({valuables = what.valuables, contract = {}, challenge = what.challenge})
		return
	_open.rpc(cards, game.mode, game.level)
	_kept = {valuables = what.valuables, challenge = what.challenge}

func close() -> void:
	visible = false
	offers = []
	_kept = {}
	votes = {}
	left = -1.0
	picked = -1

## In the right form, whatever somebody sent.
static func checked(cards: Variant) -> Array:
	return cards.filter(func(c: Variant) -> bool: return c is Dictionary and not c.is_empty()).slice(0, OFFERS) if cards is Array else []

@rpc("authority", "call_local", "reliable")
func _open(cards: Array, mode: int, level: int) -> void:
	game.reach.look(false)
	game.close_address()
	game._clear_world() # nothing of the run before goes on
	get_tree().paused = false
	game.paused = false
	game.mode = clampi(mode, 0, Game.Mode.size() - 1)
	game.level = clampi(level, 0, Levels.CUSTOM)
	game.menu_note = ""
	game.state = Game.State.BRIEF
	game.title.sync()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	offers = checked(cards)
	choice = 0
	_held = 0.0
	_shown = 0.0
	_mouse = MenuRows.pointer # it has to move before it chooses
	visible = true
	queue_redraw()

func _here() -> bool:
	return visible and game.state == Game.State.BRIEF

func alone() -> bool:
	return multiplayer.get_peers().is_empty()

func present(id: int) -> bool:
	return id == 1 or id == multiplayer.get_unique_id() or id in multiplayer.get_peers()

# --- Voting ---

@rpc("any_peer", "call_local", "reliable")
func _vote(card: int) -> void:
	var from := multiplayer.get_remote_sender_id()
	if not multiplayer.is_server() or not _here() or picked >= 0 or card < 0 or card >= offers.size():
		return
	if votes.get(from, -1) == card:
		return
	votes[from] = card
	_held = 0.0
	if left < 0.0:
		left = VOTE_TIME
	_told.rpc(votes, left)

@rpc("authority", "call_remote", "reliable")
func _told(cast: Dictionary, secs: float) -> void:
	if not _here():
		return
	votes = {}
	for id: Variant in cast:
		if id is int and cast[id] is int and cast[id] >= 0 and cast[id] < offers.size():
			votes[id] = cast[id]
	left = clampf(secs, -1.0, VOTE_TIME)

@rpc("authority", "call_local", "reliable")
func _settled(card: int) -> void:
	if not _here():
		return
	picked = clampi(card, 0, offers.size() - 1)
	MenuRows.tick(self, "key")

## Somebody got in as the game was being started.
func _came(id: int) -> void:
	if multiplayer.is_server() and _here():
		_open.rpc_id(id, offers, game.mode, game.level)
		_told.rpc_id(id, votes, left)
		if picked >= 0:
			_settled.rpc_id(id, picked)

func _went(id: int) -> void:
	if multiplayer.is_server() and _here() and votes.erase(id):
		_told.rpc(votes, left)

## The card with the most votes; chance decides between equals, and if nobody voted.
static func count(cast: Dictionary, cards: int) -> int:
	var got: Array = range(cards).map(func(i: int) -> int: return cast.values().count(i))
	return range(cards).filter(func(i: int) -> bool: return got[i] == got.max()).pick_random()

func _all_voted() -> bool:
	return votes.has(1) and Array(multiplayer.get_peers()).all(func(id: int) -> bool: return votes.has(id))

func _launch(card: int) -> void:
	game.launch({valuables = _kept.valuables, contract = offers[card], challenge = _kept.challenge}) # which closes this

func _process(dt: float) -> void:
	if not _here():
		return
	queue_redraw()
	if left > 0.0 and picked < 0:
		left = maxf(0.0, left - dt)
	if MenuRows.pointer != _mouse:
		_mouse = MenuRows.pointer
		for i in offers.size():
			if card_at(i).has_point(_mouse) and i != choice:
				_move_to(i)
	if not multiplayer.is_server():
		return
	if picked >= 0:
		_shown += dt
		if _shown >= REVEAL:
			_launch(picked)
		return
	_held = _held + dt if _all_voted() else 0.0
	if _held >= HOLD or left == 0.0:
		_settled.rpc(count(votes, offers.size()))

# --- Choosing ---

func _move_to(i: int) -> void:
	if offers.is_empty():
		return
	choice = posmod(i, offers.size())
	MenuRows.tick(self)

func _choose() -> void:
	if picked >= 0 or offers.is_empty():
		return
	MenuRows.tick(self, "key")
	if alone():
		_launch(choice)
	else:
		_vote.rpc_id(1, choice)

func _unhandled_input(e: InputEvent) -> void:
	if not _here() or game.title.covered():
		return
	var way := MenuRows.way(e)
	if MenuRows.click(e):
		for i in offers.size():
			if card_at(i).has_point(MenuRows.pointer):
				get_viewport().set_input_as_handled()
				choice = i
				_choose()
				return
	elif e.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		game.to_menu()
	elif MenuRows.enter(e):
		get_viewport().set_input_as_handled()
		_choose()
	elif way != Vector2i.ZERO:
		get_viewport().set_input_as_handled()
		_move_to(choice + way.x + way.y)

# --- Where things are ---

func _box() -> Rect2:
	var px := Vector2(WIDE + Style.PAD * 2.0, HEAD + CARD.y + (0.0 if alone() else NAMES) + Style.PAD * 2.0 + 14.0)
	return Rect2(((size - px) / 2).floor(), px)

func card_at(i: int) -> Rect2:
	var spare := (WIDE - offers.size() * (CARD.x + Style.ASIDE) + Style.ASIDE) / 2
	return Rect2(_box().position + Vector2(Style.PAD + spare + i * (CARD.x + Style.ASIDE), HEAD), CARD)

# --- Drawing ---

## Something typed on a plate, over as many lines as it takes, smaller if they are too many.
func _typed(r: Rect2, text: String, px: int, chosen: bool) -> void:
	var tall := Style.BODY.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, px).y
	while tall > r.size.y and px > Style.SMALL:
		px -= 1
		tall = Style.BODY.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, px).y
	var at := r.position + Vector2(0, Style.BODY.get_ascent(px) + maxf(0.0, (r.size.y - tall) / 2))
	if not chosen:
		draw_multiline_string(Style.BODY, at + Vector2(0.5, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, px, -1, Color(0.92, 0.96, 1.0, 0.5))
	draw_multiline_string(Style.BODY, at, text, HORIZONTAL_ALIGNMENT_LEFT, r.size.x, px, -1, MenuRows.ink(chosen))

func _draw() -> void:
	if not _here():
		return
	var r := _box()
	Style.panel(self, r)
	var at := r.position + Vector2(Style.PAD, Style.PAD)
	Style.stencil(self, at + Vector2(0, 32), "CHOOSE A CONTRACT" if alone() else "VOTE FOR A CONTRACT", 38, Style.BONE, Color(0.22, 0.22, 0.21))
	MenuRows.words(self, at + Vector2(1, 62), Levels.name_of(game.level), 20, MenuRows.AMBER, Style.HEAD)
	if not alone() and left >= 0.0 and picked < 0:
		var secs := ceili(left)
		draw_string(Style.DIAL, at + Vector2(0, 34), "%d:%02d" % [secs / 60, secs % 60], HORIZONTAL_ALIGNMENT_RIGHT, WIDE, 34, Color(0.88, 0.36, 0.25) if left < 10.0 else Style.BONE)
	_cards()
	_foot(r)

func _cards() -> void:
	var at_card := [0, 0, 0]
	for i in offers.size():
		var at := card_at(i)
		var lit := i == (choice if picked < 0 else picked)
		if lit:
			draw_rect(at, Color(0.01, 0.01, 0.01))
			Style.plate(self, at.grow(-2.0), 0.30, 20 + i, true)
			Style.lamp(self, at.position + Vector2(at.size.x - 20, 20), 1.0, 6.0, Color(0.25, 0.5, 0.2) if picked >= 0 else Style.BLOOD)
		else:
			Style.plate(self, at, 0.79 if picked < 0 else 0.45, 20 + i)
		_typed(Rect2(at.position + Vector2(MenuRows.IN + 4, 14), at.size - Vector2(MenuRows.IN * 2 + 20, 28)), game.job.words("contract", offers[i]), 20, lit)
	if alone():
		return
	for id: int in votes: # in the order in which they voted
		var i: int = votes[id]
		if i >= offers.size() or not present(id):
			continue
		var n: int = at_card[i]
		at_card[i] += 1
		var at := card_at(i)
		Lobby.sign_for(self, game, Vector2(at.position.x + 6 + (n % 2) * CARD.x / 2, at.end.y + 21 + n / 2 * 21), id, 16, CARD.x / 2 - 14)

func _foot(r: Rect2) -> void:
	var said := "[Enter] Take it and go in     [Esc] Back" if alone() else "[Enter] Vote     [Esc] Leave" if picked < 0 else "[Esc] Leave"
	MenuRows.words(self, Vector2(r.position.x + Style.PAD, r.end.y - Style.PAD + 2), Pad.says(said), 17, Color(0.88, 0.36, 0.25))
