class_name Radar
extends Node
## Slow sweep that marks anything with a "heartbeat", machinery included.

var player: Player
var battery := Tuning.RADAR_START_BATTERY
var angle := 0.0 ## radians swept since the current turn began
var active := false
var contacts: Array[Dictionary] = [] ## {pos, age}, drawn by the HUD

func tick(dt: float, on: bool) -> void:
	for c in contacts:
		c.age += dt
	contacts = contacts.filter(func(c: Dictionary) -> bool: return c.age < Tuning.RADAR_DOT_LIFE)
	active = on and battery > 0.0
	if not active:
		return
	battery = maxf(0.0, battery - dt / Tuning.RADAR_BATTERY_TIME)
	var step := TAU * dt / Tuning.RADAR_SWEEP_TIME
	for n: Node3D in get_tree().get_nodes_in_group("radar_contact"):
		var to := n.global_position - player.global_position
		if Vector2(to.x, to.z).length() > Tuning.RADAR_RANGE:
			continue
		var bearing := fposmod(atan2(to.x, -to.z), TAU)
		if bearing >= angle and bearing < angle + step:
			ping(n.global_position)
	angle += step
	if angle >= TAU:
		angle = 0.0
		Sfx.play("sweep", -18.0)

func ping(p: Vector3) -> void:
	# The fix is a little fuzzy, so a machine can seem to have moved.
	var fuzz := Vector3(randf_range(-0.8, 0.8), 1.1, randf_range(-0.8, 0.8))
	contacts.append({"pos": p + fuzz, "age": 0.0})
	Sfx.play("ping", -10.0)
