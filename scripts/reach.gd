class_name Reach
extends Node
## How players find each other. The host gets a code that says where they are on the
## internet; friends type it in. The way in is opened by asking the host's router to
## (UPnP). If it will not, the friend's own screen shows an answer for the host to type
## in, and then both sides knock until their routers let the other through. Games on
## the same network are found by calling out for them.
##
## Nobody runs a server for this. The only outsiders asked are public STUN servers,
## which tell a computer what its address looks like from outside.

enum Way { NONE, LOOKING, OPEN, KNOCK, SHUT, HOME } ## how a host can be reached
enum Kind { HOST, ANSWER } ## what a code is for

const VERSION := "0.26" ## must be the same for everybody in a game
const PORT := 24565
const TRIES := 8 ## ports from there on, if somebody else has the first
const CALL_PORT := 24566 ## where hosts listen for calls on the network
const CALL := "DETECTION?"
const HERE := "DETECTION!"
const LETTERS := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const RETRY := 4.0 ## seconds before a guest knocks afresh
const PATIENCE := 5.0 ## and before they are shown an answer to pass on
const KNOCKING := 60.0 ## how long the host keeps at it
const LEASE := 43200 ## seconds after which the router forgets by itself

static var online := true ## off in the tests: talk to nobody outside
static var stun: Array = [["stun.l.google.com", 19302], ["stun.cloudflare.com", 3478]]

var game: Game
var way := Way.NONE
var code := "" ## to give to friends, or as a guest, back to the host
var port := PORT
var nearby: Array[Dictionary] = [] ## games on this network: {ip, port, code, count, age}
var _go := 0 ## counts up whenever everything starts afresh
var _peer: ENetMultiplayerPeer
var _ear: PacketPeerUDP ## a host listening for calls
var _voice: PacketPeerUDP ## a guest calling
var _call_in := 0.0
var _knocks: Array[Dictionary] = [] ## guests' addresses to knock on: {ip, port, left}
var _knock_in := 0.0
var _outside: Array[Dictionary] = [] ## STUN servers that answered: {ip, port}
var _alive_in := 0.0
var _threads: Array[Thread] = []
var _names := {} ## server -> the thread looking its address up, and then the address
var _router := {} ## what the router opened: {upnp, ip, port}

# --- Codes ---

static func encode(ip: String, at: int, kind: Kind) -> String:
	var part := ip.split(".")
	var value := at
	for i in 4:
		value |= int(part[i]) << (40 - i * 8)
	var check := _check(value, kind)
	var bits := (value ^ _stir(check)) << 12 | check
	var out := ""
	for i in 12:
		out += LETTERS[bits >> (55 - i * 5) & 31]
		if i in [3, 7]:
			out += "-"
	return out

## {ip, port, kind}, or nothing if it is not a code or has a mistake in it.
static func decode(text: String) -> Dictionary:
	var plain := ""
	for l in text.to_upper():
		if l not in "- \t":
			plain += l
	if plain.length() != 12:
		return {}
	var bits := 0
	for l in plain:
		var n := LETTERS.find(l)
		if n < 0:
			return {}
		bits = bits << 5 | n
	var check := bits & 0xfff
	var value := bits >> 12 ^ _stir(check)
	for kind: Kind in [Kind.HOST, Kind.ANSWER]:
		if _check(value, kind) == check and value & 0xffff and value >> 40:
			return {ip = "%d.%d.%d.%d" % [value >> 40 & 255, value >> 32 & 255, value >> 24 & 255, value >> 16 & 255], port = value & 0xffff, kind = kind}
	return {}

static func _check(value: int, kind: Kind) -> int:
	return ("%d/%d" % [value, kind]).sha256_buffer().decode_u16(0) & 0xffe | kind # never both kinds at once

## Spreads the check over the rest, so that neighbours do not get nearly the same code.
static func _stir(check: int) -> int:
	return (check << 36 | (check * 5 & 0xfff) << 24 | (check * 11 & 0xfff) << 12 | (check * 23 & 0xfff))

## An address typed by hand, perhaps with a port.
static func address(text: String) -> Dictionary:
	text = text.strip_edges()
	if text == "" or " " in text:
		return {}
	if text.count(":") == 1:
		var half := text.split(":")
		var at := int(half[1])
		return {ip = half[0], port = at} if half[1].is_valid_int() and at > 0 and at < 65536 and half[0] != "" else {}
	return {ip = text, port = PORT} if "." in text or ":" in text or text.to_lower() == "localhost" else {}

## Is this an address of a home, rather than one on the internet?
static func is_private(ip: String) -> bool:
	var p := ip.split(".")
	if p.size() != 4:
		return true
	var a := int(p[0])
	var b := int(p[1])
	return a in [0, 10, 127] or a == 192 and b == 168 or a == 172 and b in range(16, 32) or a == 169 and b == 254 or a == 100 and b in range(64, 128)

# --- Hosting ---

func host() -> void:
	stop()
	var go := _go
	port = _free_port()
	if port == 0:
		game.to_menu("Could not host: ports %d to %d are taken." % [PORT, PORT + TRIES - 1])
		return
	if online:
		way = Way.LOOKING
		_ask_router(port)
		await _ask_outside(port, 2) # through the port the game is about to use
		if go != _go:
			return
	_peer = ENetMultiplayerPeer.new()
	if _peer.create_server(port, Game.MAX_PLAYERS - 1) != OK:
		game.to_menu("Could not host: port %d is already in use." % port)
		return
	game.multiplayer.multiplayer_peer = _peer
	_ear = PacketPeerUDP.new()
	if _ear.bind(CALL_PORT, "0.0.0.0") != OK:
		_ear = null
	while _threads.any(func(t: Thread) -> bool: return t.is_alive()):
		await get_tree().process_frame
		if go != _go:
			return
	_reap()
	_settle()

## Work out how friends can get in, now that everybody asked has answered.
func _settle() -> void:
	var seen := {} if _outside.is_empty() else _outside[0]
	if _router and (seen and _router.ip == seen.ip or not seen and not is_private(_router.ip)):
		code = encode(_router.ip, _router.port, Kind.HOST)
		way = Way.OPEN
	elif not seen:
		way = Way.HOME
	elif _shifty(): # still right if somebody has set the router up by hand
		code = encode(seen.ip, port, Kind.HOST)
		way = Way.SHUT
	else:
		code = encode(seen.ip, seen.port, Kind.HOST)
		way = Way.KNOCK

## Some networks show a different port to everybody, so nobody can be told which.
func _shifty() -> bool:
	return _outside.size() > 1 and _outside[0].port != _outside[1].port

## The host types in what a friend's screen says. False if it is no answer.
func answer(text: String) -> bool:
	var at := decode(text)
	if at.is_empty() or at.kind != Kind.ANSWER:
		return false
	_knocks.append({ip = at.ip, port = at.port, left = KNOCKING})
	return true

## The run begins: nobody else gets in.
func shut() -> void:
	if way == Way.LOOKING and _peer == null: # begun before anybody could have come
		stop()
	_knocks.clear()
	if _ear:
		_ear.close()
		_ear = null
	if _peer and _peer.host:
		_peer.refuse_new_connections = true

func _free_port() -> int:
	for i in TRIES:
		var probe := PacketPeerUDP.new()
		if probe.bind(PORT + i, "0.0.0.0") == OK:
			probe.close()
			return PORT + i
	return 0

# --- Joining ---

func join(text: String) -> void:
	var at := decode(text)
	if at and at.kind == Kind.ANSWER:
		game.to_menu("That code is for the host to type in.")
		return
	var by_code := not at.is_empty()
	if not by_code:
		at = address(text)
	if at.is_empty():
		game.to_menu("There is a mistake in that code.")
		return
	stop()
	var go := _go
	game.menu_note = "Connecting"
	var from := 0
	if by_code:
		# Perhaps they are in the same building: most routers cannot be gone round
		look(true)
		var until := Time.get_ticks_msec() + 1200
		if online:
			from = _any_port()
			await _ask_outside(from, 2)
		while go == _go and not _near(text) and Time.get_ticks_msec() < until:
			await get_tree().process_frame
		if go != _go:
			return
		var here := _near(text)
		look(false)
		if here:
			at = here
	var began := Time.get_ticks_msec()
	var closed := _shifty() # then no answer of ours would be right
	var limit := 15.0 if _outside.is_empty() or closed else 300.0
	while (Time.get_ticks_msec() - began) / 1000.0 < limit:
		_peer = ENetMultiplayerPeer.new()
		if _peer.create_client(at.ip, at.port, 0, 0, 0, from) != OK:
			game.to_menu("That address cannot be reached.")
			return
		game.multiplayer.multiplayer_peer = _peer
		var again := Time.get_ticks_msec() + RETRY * 1000.0
		while Time.get_ticks_msec() < again or _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
			await get_tree().process_frame
			if go != _go:
				return
			if _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
				code = ""
				return
			if code == "" and _outside and not closed and Time.get_ticks_msec() - began > PATIENCE * 1000.0:
				code = encode(_outside[0].ip, _outside[0].port, Kind.ANSWER)
		_peer.close()
	game.to_menu("No answer. Your network may be closed." if closed else "No answer.")

func _any_port() -> int:
	var probe := PacketPeerUDP.new()
	probe.bind(0, "0.0.0.0")
	var got := probe.get_local_port()
	probe.close()
	return got

func _near(text: String) -> Dictionary:
	var want := decode(text)
	for n in nearby:
		if decode(n.code) == want:
			return n
	return {}

# --- The same network ---

## Call out for games nearby, or stop.
func look(on: bool) -> void:
	nearby.clear()
	if _voice:
		_voice.close()
		_voice = null
	if on:
		_voice = PacketPeerUDP.new()
		_voice.set_broadcast_enabled(true)
		_voice.bind(0, "0.0.0.0")
		_call_in = 0.0

func _call_out() -> void:
	var to := {"255.255.255.255": true, "127.0.0.1": true}
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127."):
			to[ip.get_slice(".", 0) + "." + ip.get_slice(".", 1) + "." + ip.get_slice(".", 2) + ".255"] = true
	for ip: String in to:
		_voice.set_dest_address(ip, CALL_PORT)
		_voice.put_packet(CALL.to_ascii_buffer())

func _heard(ip: String, words: PackedStringArray) -> void:
	# DETECTION! version port players code
	if words.size() != 5 or words[0] != HERE or words[1] != VERSION or not words[2].is_valid_int() or not words[3].is_valid_int():
		return
	var at := clampi(int(words[2]), 1, 65535)
	for n in nearby:
		# Heard twice, at two addresses of the same computer
		if n.port == at and (n.ip == ip or words[4] != "-" and n.code == words[4]):
			n.age = 0.0
			n.count = clampi(int(words[3]), 1, Game.MAX_PLAYERS)
			n.code = words[4]
			return
	if nearby.size() < 3:
		nearby.append({ip = ip, port = at, count = clampi(int(words[3]), 1, Game.MAX_PLAYERS), code = words[4], age = 0.0})

# --- Every frame ---

func _process(dt: float) -> void:
	if _voice:
		_call_in -= dt
		if _call_in <= 0.0:
			_call_in = 1.0
			_call_out()
		while _voice.get_available_packet_count() > 0:
			var said := _voice.get_packet().get_string_from_ascii()
			_heard(_voice.get_packet_ip(), said.split(" "))
		for n in nearby:
			n.age += dt
		nearby = nearby.filter(func(n: Dictionary) -> bool: return n.age < 3.5)
	if _ear:
		for i in 20:
			if _ear.get_available_packet_count() == 0:
				break
			if _ear.get_packet().get_string_from_ascii() == CALL and is_private(_ear.get_packet_ip()):
				_ear.set_dest_address(_ear.get_packet_ip(), _ear.get_packet_port())
				_ear.put_packet((" ".join([HERE, VERSION, str(port), str(game.lobby_size()), code if code else "-"])).to_ascii_buffer())
	if way in [Way.KNOCK, Way.SHUT, Way.OPEN] and _peer and _peer.host:
		_knock_in -= dt
		if _knock_in <= 0.0:
			_knock_in = 0.25
			for k in _knocks:
				k.left -= 0.25
				_peer.host.socket_send(k.ip, k.port, "KNOCK KNOCK".to_ascii_buffer())
			_knocks = _knocks.filter(func(k: Dictionary) -> bool: return k.left > 0.0)
		_alive_in -= dt
		if _alive_in <= 0.0 and _outside and not _peer.refuse_new_connections: # or the router forgets the port
			_alive_in = 15.0
			_peer.host.socket_send(_outside[0].server, _outside[0].server_port, _question())

## Back to nothing: no code, no calls, and the router shut again.
func stop() -> void:
	_go += 1
	look(false)
	if _ear:
		_ear.close()
		_ear = null
	code = ""
	way = Way.NONE
	_knocks.clear()
	_outside.clear()
	_peer = null
	_reap()
	if _router:
		var t := Thread.new()
		_threads.append(t)
		t.start(_close_router.bind(_router))
		_router = {}

func _exit_tree() -> void:
	stop()
	for t in _threads:
		var got: Variant = t.wait_to_finish()
		if got is Dictionary and got: # it had only just opened
			_close_router(got)
	_threads.clear()
	for id: String in _names:
		if _names[id] is Thread:
			_names[id].wait_to_finish()

# --- The router ---

func _ask_router(at: int) -> void:
	var t := Thread.new()
	t.set_meta("go", _go)
	_threads.append(t)
	t.start(_open_router.bind(at))

## Runs in a thread, for it takes seconds: it asks for four kinds of router in turn.
static func _open_router(at: int) -> Dictionary:
	var u := UPNP.new()
	if u.discover(700) != UPNP.UPNP_RESULT_SUCCESS or u.get_device_count() == 0 or u.get_gateway() == null or not u.get_gateway().is_valid_gateway():
		return {}
	var ip := u.query_external_address()
	if not ip.is_valid_ip_address():
		return {}
	for out: int in [at, at + randi_range(100, 900)]:
		for lease: int in [LEASE, 0]: # some only do for ever
			if u.add_port_mapping(out, at, "Detection", "UDP", lease) == UPNP.UPNP_RESULT_SUCCESS:
				return {upnp = u, ip = ip, port = out}
	return {}

static func _close_router(got: Dictionary) -> Dictionary:
	(got.upnp as UPNP).delete_port_mapping(got.port, "UDP")
	return {}

## Collect the threads that are done.
func _reap() -> void:
	for t: Thread in _threads.duplicate():
		if t.is_alive():
			continue
		_threads.erase(t)
		var got: Variant = t.wait_to_finish()
		if not (got is Dictionary and got):
			continue
		if t.get_meta("go", -1) == _go:
			_router = got
		else: # nobody is waiting for it any more
			var back := Thread.new()
			_threads.append(back)
			back.start(_close_router.bind(got))

# --- What we look like from outside (STUN, RFC 5389) ---

static func _question() -> PackedByteArray:
	var q := PackedByteArray([0, 1, 0, 0, 0x21, 0x12, 0xA4, 0x42])
	q.append_array(Crypto.new().generate_random_bytes(12))
	return q

## Fills _outside, from local port `from`, once `want` servers have answered.
func _ask_outside(from: int, want: int) -> void:
	var go := _go
	var udp := PacketPeerUDP.new()
	if udp.bind(from, "0.0.0.0") != OK:
		return
	var asked := {} # server -> name lookup, address, question
	for s: Array in stun:
		asked[s] = {ip = "", q = _question(), next = 0, done = false}
		if _names.get(s[0], "") is String and _names.get(s[0], "") == "": # side by side: a name can take seconds
			_names[s[0]] = Thread.new()
			_names[s[0]].start(IP.resolve_hostname.bind(s[0], IP.TYPE_IPV4))
	var end := Time.get_ticks_msec() + 7000 # but once they have been asked, not that long
	while go == _go and Time.get_ticks_msec() < end and _outside.size() < want:
		if asked.keys().all(func(s: Array) -> bool: return _names[s[0]] is String and _names[s[0]] == ""):
			break # no internet
		for s: Array in asked:
			var a: Dictionary = asked[s]
			if _names[s[0]] is Thread and not _names[s[0]].is_alive():
				_names[s[0]] = str(_names[s[0]].wait_to_finish())
			if a.ip == "" and _names[s[0]] is String and _names[s[0]] != "":
				a.ip = _names[s[0]]
				end = mini(end, Time.get_ticks_msec() + 2500)
			if a.ip != "" and not a.done and Time.get_ticks_msec() > a.next:
				a.next = Time.get_ticks_msec() + 400
				udp.set_dest_address(a.ip, s[1])
				udp.put_packet(a.q)
		while udp.get_available_packet_count() > 0:
			var said := udp.get_packet()
			for s: Array in asked:
				var a: Dictionary = asked[s]
				if not a.done and udp.get_packet_ip() == a.ip and udp.get_packet_port() == s[1]:
					var got := _read(said, a.q)
					if got:
						a.done = true
						got.server = a.ip
						got.server_port = s[1]
						_outside.append(got)
		await get_tree().process_frame
	udp.close()

## The address in a STUN server's answer to this question.
static func _read(said: PackedByteArray, q: PackedByteArray) -> Dictionary:
	if said.size() < 20 or said[0] != 1 or said[1] != 1 or said.slice(4, 20) != q.slice(4, 20):
		return {}
	var i := 20
	while i + 4 <= said.size():
		var kind := said[i] << 8 | said[i + 1]
		var long := said[i + 2] << 8 | said[i + 3]
		if kind in [0x0001, 0x0020] and long >= 8 and i + 12 <= said.size() and said[i + 5] == 1:
			var b := said.slice(i + 6, i + 12)
			if kind == 0x0020:
				for n in 6:
					b[n] = b[n] ^ [0x21, 0x12, 0x21, 0x12, 0xA4, 0x42][n]
			return {ip = "%d.%d.%d.%d" % [b[2], b[3], b[4], b[5]], port = b[0] << 8 | b[1]}
		i += 4 + long + (4 - long % 4) % 4
	return {}
