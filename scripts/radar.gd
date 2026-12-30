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
var contacts: Array[Dictionary] = [] ## {pos, age, life, color, label}, drawn by the HUD

func tick(dt: float, on: bool) -> void:
	for c in contacts:
		c.age += dt
	contacts = contacts.filter(func(c: Dictionary) -> bool: return c.age < c.life)
	active = on and battery > 0.0
	if not active:
		return
	battery = maxf(0.0, battery - dt / Tuning.RADAR_BATTERY_TIME)
	var step := TAU * dt / Tuning.RADAR_SWEEP_TIME * player.slowed(Player.Tool.RADAR)
	for n: Node3D in get_tree().get_nodes_in_group("radar_contact"):
		if n is Monster:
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
			mark(p.global_position, Tuning.RADAR_INSTALLATION_LIFE, Color(1.0, 0.75, 0.2), "PANEL")
	for b in player.game.facility.boards:
		if _swept(b.global_position, step) and randf() < Tuning.RADAR_INSTALLATION_CHANCE:
			mark(b.global_position, Tuning.RADAR_INSTALLATION_LIFE, Color(0.3, 0.85, 0.8), "SECURITY")
	angle += step
	if angle >= TAU:
		angle = 0.0
		_entity_found = false
		Sfx.play("sweep", -18.0)

func _in_range(p: Vector3) -> bool:
	var to := p - player.global_position
	return Vector2(to.x, to.z).length() <= Tuning.RADAR_RANGE

func _swept(p: Vector3, step: float) -> bool:
	var to := p - player.global_position
	if not _in_range(p):
		return false
	var bearing := fposmod(atan2(to.x, -to.z), TAU)
	return bearing >= angle and bearing < angle + step

func mark(p: Vector3, life: float, color: Color, label: String) -> void:
	contacts = contacts.filter(func(c: Dictionary) -> bool: return c.pos != p)
	contacts.append({"pos": p, "age": 0.0, "life": life, "color": color, "label": label})

func ping(p: Vector3) -> void:
	# The fix is a little fuzzy, so a machine can seem to have moved.
	var fuzz := Vector3(randf_range(-0.8, 0.8), 1.1, randf_range(-0.8, 0.8))
	mark(p + fuzz, Tuning.RADAR_DOT_LIFE, Color(1, 0.25, 0.2), "")
	Sfx.play("ping", -10.0)
