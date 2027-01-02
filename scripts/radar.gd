class_name Radar
extends Node
## Finds anything with a "heartbeat", machinery included, and never says which it is.
##
## In your hands it only hears what you point it at: a beam rakes back and forth over a
## cone ahead of you, and what it meets is drawn on the scope (see Gauges) and ticks,
## faster the closer it is, higher if it is coming and lower if it is going away. What
## moves comes back strong, what keeps still faint, so an entity that waits somewhere
## passes for a machine. Nothing is marked in the world.
## Docked in the lidar test room it turns all the way round by itself, as it always did.

var player: Player
var battery := Tuning.RADAR_START_BATTERY
var active := false
var rake := 0.0 ## where the beam is in your hands: 0 to 1 over the cone, 1 to 2 back again
var echoes: Array[Dictionary] = [] ## {pos, age, life, kind, strength, closing, id}: what the scope shows
var nearest := {} ## the echo it is ticking about, or empty
var contacts: Array[Dictionary] = [] ## {pos, age, life, color, label, guise}: marks in the world, not the radar's own (pinger, tutorial)
var angle := 0.0 ## docked: radians swept since the current turn began
var _entity_found := false ## docked: already marked during this turn
var _in: Ranging ## the test room it is docked in, or null: then it sweeps from there by itself
var _flat := false ## the others know that it has run down in there
var _met := {} ## instance id -> [where it was, when] the last time the beam met it
var _done := {} ## instance ids met on this crossing
var _clock := 0.0
var _tick_wait := 0.0
var _ghost := Vector3.INF ## something that is not there
var _ghost_left := 0.0
var _hum: AudioStreamPlayer

## What an echo can be, as sent to teammates while it is docked: its colour and its name.
enum { PULSE, PANEL, BOARD }
const LOOKS := [[Color(1, 0.25, 0.2), ""], [Color(1.0, 0.75, 0.2), "PANEL"], [Color(0.3, 0.85, 0.8), "SECURITY"]]

static func life(kind: int) -> float:
	return Tuning.RADAR_DOT_LIFE if kind == PULSE else Tuning.RADAR_INSTALLATION_LIFE

func _ready() -> void:
	_hum = Sfx.loop("radar_hum", self, -26.0)

func tick(dt: float, on: bool) -> void:
	_clock += dt
	for c in contacts:
		c.age += dt
	contacts = contacts.filter(func(c: Dictionary) -> bool: return c.age < c.life)
	for e in echoes:
		e.age += dt
	echoes = echoes.filter(func(e: Dictionary) -> bool: return e.age < e.life)
	_ghost_left = maxf(0.0, _ghost_left - dt)
	var where := player.game.dock_of(player.peer_id, true)
	if where != _in:
		_in = where
		_flat = false
		angle = 0.0
		_entity_found = false
	var was := active and _in == null
	active = (on or _in != null) and battery > 0.0
	if active:
		Feats.used("radar")
		player.game.job.tell("radar")
	if _in and _flat == active:
		_flat = not active
		player.game.radar_flat(_flat)
	var held := active and _in == null
	if _hum.playing != held:
		_hum.playing = held
	if held and not was:
		rake = 0.0
		_done.clear()
		_tick_wait = 0.0
	if not held:
		nearest = {}
	if not active:
		return
	battery = maxf(0.0, battery - dt / (Tuning.DOCK_RADAR_TIME if _in else Tuning.RADAR_BATTERY_TIME))
	if _in:
		_turn(dt)
	else:
		_rake(dt * player.slowed(Player.Tool.RADAR))
		_sound(dt)

# --- In your hands ---

## The direction of something from straight ahead, to the right, in radians.
func bearing(p: Vector3) -> float:
	var to := player.global_basis.inverse() * (p - player.global_position)
	return atan2(to.x, -to.z)

func in_cone(p: Vector3) -> bool:
	return _in_range(p) and absf(bearing(p)) <= deg_to_rad(Tuning.RADAR_CONE) / 2

## Where the beam points, from straight ahead.
func beam() -> float:
	return (pingpong(rake, 1.0) - 0.5) * deg_to_rad(Tuning.RADAR_CONE)

func _rake(dt: float) -> void:
	var from := beam()
	var before := int(rake)
	rake += dt / Tuning.RADAR_RAKE_TIME
	var over := int(rake) != before # at the edge: whatever slipped past is met now
	rake = fmod(rake, 2.0)
	var to := beam()
	var lo := minf(from, to) - 0.01
	var hi := maxf(from, to) + 0.01
	var it := player.game.monster
	for n: Node3D in get_tree().get_nodes_in_group("radar_contact"):
		if n != it:
			_look(n.get_instance_id(), n.global_position, PULSE, lo, hi, over)
	_look(it.get_instance_id(), it.global_position, PULSE, lo, hi, over)
	if _ghost_left > 0.0:
		_look(1, _ghost, PULSE, lo, hi, over)
	for p in player.game.facility.panels:
		if not p.dead:
			_look(p.get_instance_id(), p.global_position, PANEL, lo, hi, over)
	for b in player.game.facility.boards:
		_look(b.get_instance_id(), b.global_position, BOARD, lo, hi, over)
	if over:
		_done.clear()

func _look(id: int, p: Vector3, kind: int, lo: float, hi: float, over: bool) -> void:
	if _done.has(id) or not in_cone(p):
		return
	var under := Crawlways.inside(p) # nine metres of concrete: only right below you, and faint
	if under and Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length() > Tuning.RADAR_UNDER:
		return
	var at := bearing(p)
	if not over and (at < lo or at > hi):
		return
	_done[id] = true
	if kind != PULSE:
		if randf() < Tuning.RADAR_HUM_CHANCE:
			echoes = echoes.filter(func(e: Dictionary) -> bool: return e.pos != p)
			echoes.append({"pos": p, "age": 0.0, "life": Tuning.RADAR_HUM_LIFE, "kind": kind, "strength": 0.6, "closing": 0.0, "id": id})
		return
	# How it has moved since the beam last met it. At first sight there is no telling
	var closing := 0.0
	var speed := 0.0
	var old: Array = _met.get(id, [p, -99.0])
	var ago: float = _clock - old[1]
	var fresh := ago > Tuning.RADAR_ECHO_LIFE
	if not fresh and ago > 0.05:
		var moved: Vector3 = (p - old[0]) / ago
		speed = Vector2(moved.x, moved.z).length()
		closing = moved.dot((player.global_position - p).normalized())
	_met[id] = [p, _clock]
	var strength := lerpf(Tuning.RADAR_STILL, 1.0, smoothstep(0.15, 1.5, speed))
	if under:
		strength = Tuning.RADAR_STILL * 0.7
	var fuzz := Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
	var e := {"pos": p + fuzz, "age": 0.0, "life": Tuning.RADAR_ECHO_LIFE, "kind": PULSE, "strength": strength, "closing": closing, "id": id}
	echoes.append(e)
	if fresh:
		Sfx.play("ping", -18.0)
	# It ticks about whatever matters most: near, and moving
	if nearest.is_empty() or nearest.id == id or nearest.age > Tuning.RADAR_RAKE_TIME * 1.2 or _worth(e) >= _worth(nearest):
		nearest = e

func distance(e: Dictionary) -> float:
	var to: Vector3 = e.pos - player.global_position
	return Vector2(to.x, to.z).length()

func _worth(e: Dictionary) -> float:
	return e.strength * (1.3 - distance(e) / Tuning.RADAR_RANGE)

## Seconds between ticks for something this far off.
static func tick_gap(metres: float) -> float:
	return lerpf(Tuning.RADAR_TICK.x, Tuning.RADAR_TICK.y, pow(clampf(metres / Tuning.RADAR_RANGE, 0.0, 1.0), 0.8))

## Higher for what is coming, lower for what is going away.
static func tick_pitch(closing: float) -> float:
	return clampf(1.0 + closing * Tuning.RADAR_DOPPLER, 0.6, 1.7)

func _sound(dt: float) -> void:
	if not nearest.is_empty() and (nearest.age > Tuning.RADAR_RAKE_TIME * 2.5 or not in_cone(nearest.pos)):
		nearest = {}
	_tick_wait -= dt
	if nearest.is_empty():
		_tick_wait = minf(_tick_wait, 0.0)
	elif _tick_wait <= 0.0:
		_tick_wait = tick_gap(distance(nearest))
		Sfx.play("radar_tick", lerpf(-24.0, -9.0, nearest.strength), tick_pitch(nearest.closing))

## True if the scope shows something with a pulse this close to p.
func shows(p: Vector3, within: float) -> bool:
	return echoes.any(func(e: Dictionary) -> bool: return e.kind == PULSE and Vector2(e.pos.x - p.x, e.pos.z - p.z).length() < within)

# --- On its stand ---

func _turn(dt: float) -> void:
	var step := TAU * dt / Tuning.RADAR_SWEEP_TIME
	for n: Node3D in get_tree().get_nodes_in_group("radar_contact"):
		if n is Monster or n == _in or Crawlways.inside(n.global_position): # a stand on the floor feels nothing below it
			continue
		if _swept(n.global_position, step):
			_found(_fuzzy(n.global_position), PULSE)
	var it := player.game.monster
	# If it slipped past the beam by moving the other way, the end of the turn gets it.
	if not _entity_found and not Crawlways.inside(it.global_position) and (_swept(it.global_position, step) or (angle + step >= TAU and _in_range(it.global_position))):
		_entity_found = true
		_found(_fuzzy(it.global_position), PULSE)
	for p in player.game.facility.panels:
		if not p.dead and _swept(p.global_position, step) and randf() < Tuning.RADAR_INSTALLATION_CHANCE:
			_found(p.global_position, PANEL)
	for b in player.game.facility.boards:
		if _swept(b.global_position, step) and randf() < Tuning.RADAR_INSTALLATION_CHANCE:
			_found(b.global_position, BOARD)
	angle += step
	if angle >= TAU:
		angle = 0.0
		_entity_found = false

## Where it is, held or docked.
func _here() -> Vector3:
	return _in.global_position if _in else player.global_position

func _in_range(p: Vector3) -> bool:
	var to := p - _here()
	return Vector2(to.x, to.z).length() <= (Tuning.DOCK_RADAR_RANGE if _in else Tuning.RADAR_RANGE)

func _swept(p: Vector3, step: float) -> bool:
	var to := p - _here()
	if not _in_range(p):
		return false
	var way := fposmod(atan2(to.x, -to.z), TAU)
	return way >= angle and way < angle + step

func _found(p: Vector3, kind: int) -> void:
	player.game.radar_echo(p, kind) # everybody who looks at the screen

## The fix is a little fuzzy, so a machine can seem to have moved.
func _fuzzy(p: Vector3) -> Vector3:
	return p + Vector3(randf_range(-0.8, 0.8), 1.1, randf_range(-0.8, 0.8))

# --- Besides ---

## A mark in the world, seen through walls. The radar makes none itself.
func mark(p: Vector3, secs: float, color: Color, label: String, guise := "") -> void:
	contacts = contacts.filter(func(c: Dictionary) -> bool: return c.pos != p)
	contacts.append({"pos": p, "age": 0.0, "life": secs, "color": color, "label": label, "guise": guise})

## A fault: for a while it believes there is something here.
func ping(p: Vector3) -> void:
	if _in:
		_found(_fuzzy(p), PULSE)
	else:
		_ghost = p
		_ghost_left = Tuning.RADAR_GHOST_TIME
