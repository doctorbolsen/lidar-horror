class_name Profiles
extends Node
## Who everybody is: name, colour, and the effects on name and trail, by peer id. Each computer tells the host about
## its own player, and the host tells everybody about everybody: so the lobby knows them,
## long before there are any Player objects. What comes in is checked before it is believed.

signal changed ## somebody came, left, or is called something else

## The colours to choose from: id, what it is called, the colour, and the achievement that
## opens it, or "". To add one: a line here. Never change an id, they are in people's settings.
static var hues: Array[Array] = [
	["blue", "BLUE", Color(0.36, 0.58, 1.0), ""],
	["green", "GREEN", Color(0.42, 0.90, 0.40), ""],
	["red", "RED", Color(1.0, 0.34, 0.32), ""],
	["yellow", "YELLOW", Color(1.0, 0.90, 0.32), ""],
	["orange", "ORANGE", Color(1.0, 0.60, 0.20), ""],
	["pink", "PINK", Color(1.0, 0.56, 0.82), ""],
	["cyan", "CYAN", Color(0.30, 0.92, 0.95), ""],
	["white", "WHITE", Color(0.95, 0.95, 0.92), ""],
	["electric_blue", "ELECTRIC BLUE", Color(0.08, 0.36, 1.0), "overstimulated"],
	["electric_yellow", "ELECTRIC YELLOW", Color(0.80, 1.0, 0.0), "radaro"],
	["light_electric_blue", "LIGHT ELECTRIC BLUE", Color(0.54, 0.82, 1.0), "itsme"],
]
## The effects on a name, wherever it is written: id, what it is called, and the achievement
## that opens it, or "". What they look like is in NameTag.
static var guises: Array[Array] = [
	["", "NONE", ""],
	["glow", "GLOW", "alone"],
	["frost", "FROST", "tundra"],
	["outline", "OUTLINE", "undetected"],
	["dots", "DOTS", "plan"],
	["fade", "FADE", "spyware"],
]
## The effects on a route on the map at the end: id, what it is called, and the achievement
## that opens it, or "". To add one: a line at the end here, and what it looks like in
## shaders/trail_effects.gdshaderinc, under its place in this list (the first after NONE is 1).
static var trails: Array[Array] = [
	["", "NONE", ""],
	["glow", "GLOW", "alone"],
	["fade", "FADE", "spyware"],
]

const HUE := "white" ## for whoever chose nothing, if nobody asks which player they are
## And for each of those by their number, so that friends who chose nothing can be told apart.
const UNCHOSEN: Array[String] = ["white", "blue", "yellow", "green", "pink", "orange", "cyan", "red"]
const LONGEST := 16 ## letters in a name
const PAUSE := 0.5 ## seconds before somebody's next change is passed on
const NOBODY := {called = "", hue = "", guise = "", trail = ""}

var game: Game
var _who := {} ## peer id -> {called, hue, guise, trail}, as they said
var _order: Array[int] = [] ## everybody in the order they are numbered: the host says
var _sent := {} ## what we last said about ourselves
var _late := {} ## host: peer id -> what they said, until it is passed on
var _wait := {} ## host: peer id -> seconds until they may change again

func _ready() -> void:
	# What one face lacks is taken from another, the same on every computer
	for face: FontFile in [Style.DIAL, Style.BODY]:
		face.fallbacks = [Style.HEAD]
	multiplayer.peer_connected.connect(func(_id: int) -> void:
		if _hosting():
			_share())
	multiplayer.peer_disconnected.connect(_left)
	multiplayer.connected_to_server.connect(_speak)
	Settings.changed.connect(_speak)

# --- What the others ask ---

## What to call them. Never empty.
func name_of(peer: int) -> String:
	var called: String = _of(peer).called
	return called if called else "Player %d" % number_of(peer)

func colour_of(peer: int) -> Color:
	var id: String = _of(peer).hue
	return hue(id if id else UNCHOSEN[(number_of(peer) - 1) % UNCHOSEN.size()])

## One of the effects on a name, or "" for none.
func guise_of(peer: int) -> String:
	return _of(peer).guise

## One of the trail effects, or "" for none.
func trail_of(peer: int) -> String:
	return _of(peer).trail

## Which player they are, 1 to 8: in the lobby, what they would be if it began now.
func number_of(peer: int) -> int:
	var p: Player = game.players.get(peer)
	return p.number if p else maxi(1, _order.find(peer) + 1)

## Everybody in the lobby, by peer id, in the order they are numbered.
func everyone() -> Array[int]:
	var me: Array[int] = [_me()]
	return _order.duplicate() if _order else me

# --- What there is ---

static func _find(list: Array[Array], id: String) -> Array:
	for a in list:
		if a[0] == id:
			return a
	return []

static func hue(id: String) -> Color:
	var a := _find(hues, id)
	return a[2] if a else _find(hues, HUE)[2]

## May this player choose it? A colour or an effect, as it stands in the list.
static func open_to_me(entry: Array) -> bool:
	return entry[-1] == "" or Feats.has(entry[-1])

## What an achievement opens, as it is called here: "GLOW name", "ELECTRIC BLUE"... Empty for nothing.
static func granted_by(id: String) -> Array[String]:
	var out: Array[String] = []
	for a in hues:
		if a[-1] == id:
			out.append(a[1])
	for a in guises:
		if a[-1] == id:
			out.append(a[1] + " name")
	for a in trails:
		if a[-1] == id:
			out.append(a[1] + " trail")
	return out

## The colour of somebody who is no more.
static func faded(c: Color) -> Color:
	return c.lerp(Color(0.40, 0.38, 0.34), 0.55)

## Can every face write it, small and big? Letters and signs, but nothing that stacks,
## turns the line round or cannot be seen.
static func writable(l: String) -> bool:
	var at := l.unicode_at(0)
	if not (at >= 32 and at < 127 or at >= 0xC0 and at < 0x250 or at >= 0x1E00 and at < 0x1F00 or at == 0x2019):
		return false
	return Style.HEAD.has_char(at) and Style.HEAD.has_char(l.to_upper().unicode_at(0))

## A name as it may be used, whatever somebody typed or sent.
static func clean(text: String, trim := true) -> String:
	var out := ""
	for l in text.left(LONGEST * 8): # no more than that is even looked at
		if writable(l):
			out += l
	return (out.strip_edges() if trim else out).left(LONGEST).strip_edges(false, trim)

## Whatever came over the network or out of a file, made into a profile.
static func checked(said: Variant) -> Dictionary:
	var out := NOBODY.duplicate()
	if not said is Array or said.size() != 4 or not said.all(func(v: Variant) -> bool: return v is String):
		return out
	out.called = clean(said[0])
	if _find(hues, said[1]):
		out.hue = said[1]
	if _find(guises, said[2]):
		out.guise = said[2]
	if _find(trails, said[3]):
		out.trail = said[3]
	return out

## Our own player, as in the settings. What is still locked does not count: others cannot
## check that, so it is done here.
static func mine() -> Dictionary:
	var out := checked([Settings.called, Settings.hue, Settings.guise, Settings.trail])
	if out.hue and not open_to_me(_find(hues, out.hue)):
		out.hue = ""
	if not open_to_me(_find(guises, out.guise)):
		out.guise = ""
	if not open_to_me(_find(trails, out.trail)):
		out.trail = ""
	return out

static func _packed(who: Dictionary) -> Array:
	return [who.called, who.hue, who.guise, who.trail]

# --- Telling each other ---

func _me() -> int:
	return game.player.peer_id if game.player else multiplayer.get_unique_id()

func _of(peer: int) -> Dictionary:
	return mine() if peer == _me() else _who.get(peer, NOBODY)

func _linked() -> bool:
	var net := multiplayer.multiplayer_peer
	return net is ENetMultiplayerPeer and net.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED

func _hosting() -> bool:
	return _linked() and multiplayer.is_server()

## Say who we are, if it is news.
func _speak() -> void:
	if not _linked():
		return
	var now := mine()
	if now == _sent:
		return
	_sent = now
	if multiplayer.is_server():
		_share()
	else:
		_said.rpc_id(1, _packed(now))

## A guest about themselves. Only to the host, for guests do not hear each other in the lobby.
@rpc("any_peer", "call_remote", "reliable")
func _said(what: Variant) -> void:
	var id := multiplayer.get_remote_sender_id()
	if _hosting() and id in multiplayer.get_peers():
		_late[id] = checked(what) # the latest counts, however many there are

func _process(dt: float) -> void:
	for id: int in _wait.keys():
		_wait[id] -= dt
		if _wait[id] <= 0.0:
			_wait.erase(id)
	var news := false
	for id: int in _late.keys():
		if _wait.has(id):
			continue
		if _who.get(id) != _late[id]:
			_who[id] = _late[id]
			_wait[id] = PAUSE
			news = true
		_late.erase(id)
	if news:
		_share()

func _left(id: int) -> void:
	if not _hosting():
		return
	_late.erase(id)
	_wait.erase(id)
	_share()

## Host only: the whole list, to everybody. In a run nobody's number changes, and who has
## left keeps their name until the next one.
func _share() -> void:
	if not _running():
		_order.assign([1])
		for id in multiplayer.get_peers():
			_order.append(id)
		_forget_others()
	var rows := []
	for id in _order:
		rows.append([id, _packed(_of(id))])
	_roll.rpc(rows)
	changed.emit()

func _running() -> bool:
	return game.state in [Game.State.INTRO, Game.State.PLAY, Game.State.DEAD, Game.State.WON]

@rpc("authority", "call_remote", "reliable")
func _roll(rows: Array) -> void:
	_order.clear()
	for r: Variant in rows.slice(0, Game.MAX_PLAYERS):
		if r is Array and r.size() == 2 and r[0] is int and r[0] not in _order:
			_order.append(r[0])
			_who[r[0]] = checked(r[1])
	_forget_others()
	changed.emit()

func _forget_others() -> void:
	for id: int in _who.keys():
		if id not in _order:
			_who.erase(id)

## A run begins with these, numbered like this.
func begin(ids: PackedInt32Array) -> void:
	_order.assign(Array(ids))
	_forget_others()

## Back in the menu: they are strangers again.
func clear() -> void:
	_who.clear()
	_order.clear()
	_sent = {}
	_late.clear()
	_wait.clear()
	changed.emit()
