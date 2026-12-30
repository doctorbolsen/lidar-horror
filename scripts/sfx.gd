extends Node
## Small helpers for playing the generated sounds in res://audio.
var cache := {}

## Everything with a place in the world has its own bus, so it can be shut out.
func _ready() -> void:
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, "World")

func stream(id: String, loop := false) -> AudioStreamWAV:
	var key := id + str(loop)
	if not cache.has(key):
		var s: AudioStreamWAV = load("res://audio/%s.wav" % id).duplicate()
		if loop:
			s.loop_mode = AudioStreamWAV.LOOP_FORWARD
			s.loop_begin = 0
			s.loop_end = int(s.get_length() * s.mix_rate)
		cache[key] = s
	return cache[key]

func play(id: String, db := 0.0, pitch := 1.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = stream(id)
	p.volume_db = db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func play_at(id: String, parent: Node, pos: Vector3, db := 0.0, max_dist := 40.0, pitch := 1.0) -> void:
	var p := _make(parent, db, max_dist)
	p.stream = stream(id)
	p.pitch_scale = pitch
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()

func loop_at(id: String, parent: Node, db := 0.0, max_dist := 40.0) -> AudioStreamPlayer3D:
	var p := _make(parent, db, max_dist)
	p.stream = stream(id, true)
	return p

func loop(id: String, parent: Node, db := 0.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream(id, true)
	p.volume_db = db
	parent.add_child(p)
	return p

func _make(parent: Node, db: float, max_dist: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.volume_db = db
	p.unit_size = 5.0
	p.bus = "World"
	p.max_distance = max_dist
	parent.add_child(p)
	return p
