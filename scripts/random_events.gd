class_name RandomEvents
extends Node
## Every so often, something goes wrong somewhere. Runs on the host only.
var game: Game
var timer := Tuning.EVENT_MAX
var flicker_timer := 0.0
var lights_broken := false
var door_faults := 0 ## each further failure makes the doors less stable
var door_timer := 0.0

func _physics_process(dt: float) -> void:
	if not multiplayer.is_server() or game.state != Game.State.PLAY:
		return
	if door_faults > 0 and game.hush <= 0.0:
		door_timer -= dt
		if door_timer <= 0.0:
			_door_malfunction()
	if game.lifted():
		return
	timer -= dt
	if timer <= 0.0:
		timer = randf_range(Tuning.EVENT_MIN, Tuning.EVENT_MAX)
		trigger(["radio", "radio", "clang", "ghost", "glitch"].pick_random())
	if lights_broken:
		flicker_timer -= dt
		if flicker_timer <= 0.0:
			flicker_timer = randf_range(Tuning.FLICKER_MIN, Tuning.FLICKER_MAX)
			game.flicker_lights()

func break_lights() -> void:
	lights_broken = true
	flicker_timer = randf_range(Tuning.FLICKER_MIN, Tuning.FLICKER_MAX)

func break_doors() -> void:
	door_faults += 1
	door_timer = minf(door_timer, 5.0) if door_faults > 1 else 5.0

func fault_interval() -> float:
	return maxf(Tuning.DOOR_FAULT_FASTEST, randf_range(Tuning.DOOR_FAULT_MIN, Tuning.DOOR_FAULT_MAX) / door_faults)

func _door_malfunction() -> void:
	door_timer = fault_interval()
	var working := game.facility.blast_doors.filter(func(d: BlastDoor) -> bool: return not d.broken and d.airlock < 0)
	if working.is_empty():
		return
	var d: BlastDoor = working.pick_random()
	if not game.move_door(d.index, not d.closed):
		door_timer = 1.5 # somebody was in the way: try another soon

func trigger(kind: String) -> void:
	var spot := game.facility.cell_pos(game.facility.random_cell()) + Vector3.UP
	match kind:
		"radio": # a radio bursts into static; anything nearby comes to look
			game.world_sound("radio", spot, 6.0, 70.0)
			NoiseBus.emit_noise(spot, Tuning.NOISE_RADIO)
		"clang": # only frightening, quieter than a radio
			game.world_sound("smash", spot, 0.0, 60.0, 0.6)
			NoiseBus.emit_noise(spot, 20.0)
		_: # false radar echo, or sudden lidar data loss, on everyone's gear
			game.gear_fault(kind)
