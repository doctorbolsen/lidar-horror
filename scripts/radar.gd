class_name Radar
extends Node
## Slow sweep that marks anything with a "heartbeat", machinery included. The
## entity shows up on every full turn while it is in range, stalking or not.
## Now and then it also catches the hum of a lockdown panel or an office board.

var player: Player
var battery := Tuning.RADAR_START_BATTERY
var angle := 0.0 ## radians swept since the current turn began
var active := false
var _entity_found := false ## already marked during this turn
var _in: Ranging ## the test room it is docked in, or null: then it sweeps from there by itself
var _flat := false ## the others know that it has run down in there
var contacts: Array[Dictionary] = [] ## {pos, age, life, color, label}, drawn by the HUD

## What an echo can be, as sent to teammates while it is docked: its colour and its name.
enum { PULSE, PANEL, BOARD }
const LOOKS := [[Color(1, 0.25, 0.2), ""], [Color(1.0, 0.75, 0.2), "PANEL"], [Color(0.3, 0.85, 0.8), "SECURITY"]]

static func life(kind: int) -> float:
	return Tuning.RADAR_DOT_LIFE if kind == PULSE else Tuning.RADAR_INSTALLATION_LIFE

func tick(dt: float, on: bool) -> void:
	for c in contacts:
		c.age += dt
	contacts = contacts.filter(func(c: Dictionary) -> bool: return c.age < c.life)
	var where: Ranging = null if player.has_radar() else player.game.facility.ranging
	if where != _in:
		_in = where
		_flat = false
		angle = 0.0
		_entity_found = false
	active = (on or _in != null) and battery > 0.0
	if _in and _flat == active:
		_flat = not active
		player.game.radar_flat(_flat)
	if not active:
		return
	battery = maxf(0.0, battery - dt / (Tuning.DOCK_RADAR_TIME if _in else Tuning.RADAR_BATTERY_TIME))
	var step := TAU * dt / Tuning.RADAR_SWEEP_TIME * (1.0 if _in else player.slowed(Player.Tool.RADAR))
	for n: Node3D in get_tree().get_nodes_in_group("radar_contact"):
		if n is Monster or n == _in:
			continue
		if _swept(n.global_position, step):
			ping(n.global_position)
	var it := player.game.monster
	# If it slipped past the beam by moving the other way, the end of the turn gets it.
	if not _entity_found and (_swept(it.global_position, step) or (angle + step >= TAU and _in_range(it.global_position))):
		_entity_found = true
		ping(it.global_position)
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
		if _in == null:
			Sfx.play("sweep", -18.0)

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
	var bearing := fposmod(atan2(to.x, -to.z), TAU)
	return bearing >= angle and bearing < angle + step

func mark(p: Vector3, life: float, color: Color, label: String) -> void:
	contacts = contacts.filter(func(c: Dictionary) -> bool: return c.pos != p)
	contacts.append({"pos": p, "age": 0.0, "life": life, "color": color, "label": label})

## In your hands it shows you; docked, it shows everybody who looks at the screen.
func _found(p: Vector3, kind: int) -> void:
	if _in:
		player.game.radar_echo(p, kind)
	else:
		mark(p, life(kind), LOOKS[kind][0], LOOKS[kind][1])

func ping(p: Vector3) -> void:
	# The fix is a little fuzzy, so a machine can seem to have moved.
	var fuzz := Vector3(randf_range(-0.8, 0.8), 1.1, randf_range(-0.8, 0.8))
	_found(p + fuzz, PULSE)
	if _in == null:
		Sfx.play("ping", -10.0)
