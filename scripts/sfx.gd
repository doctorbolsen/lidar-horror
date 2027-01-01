extends Node
## Small helpers for playing the generated sounds in res://audio.
var cache := {}

## Which volume control each sound answers to (see Settings.CHANNELS).
const CHANNEL := {
	"ambience": ["ambience", "wall_bang1", "wall_bang2", "wall_bang3", "creak1", "creak2", "machinery", "pipe_knock", "wind",
		"cold_wind", "frost_creak1", "frost_creak2", "frost_creak3"],
	# The distant screeches go with its real voice, or the slider would tell them apart
	"entity": ["growl", "stomp", "scuttle", "screech", "far_screech1", "far_screech2", "far_screech3", "jumpscare", "grab", "bite", "kill_seize", "kill_slam", "kill_haul", "kill_breath", "kill_strike", "kill_screech", "clicks", "click", "snap", "leap", "land", "caught",
		"chew1", "chew2", "chew3", "wreck1", "wreck2", "wreck3", "wreck4", "wreck5", "rake1", "rake2", "rake3", "scrape", "sniff", "near1", "near2", "near3", "poise", "rattle", "shiver", "thaw"],
	"tools": ["step", "bump", "crank", "tick", "swap", "ping", "sweep", "pickup", "glitch", "heart", "breath", "breath_in", "breath_out", "gasp", "thud", "flash", "grate", "chirp", "ringing",
		"splash", "splash2", "splash3", "splash4", "wade1", "wade2", "wade3", "wade4", "tracker", "tracker_button", "tracker_dead", "collar_lost",
		"radar_tick", "radar_hum", "ice_crackle", "smack1", "smack2", "smack3", "smack4"],
	"facility": ["hum", "siren", "buzzer", "power_down", "power_dip", "smash", "spray", "hiss", "radio", "airlock", "blast_door", "door_hit", "breaker", "flicker",
		"fluoro", "hatch_groan", "hatch_slam", "klaxon", "bolt", "plate", "relay", "pipe_hammer", "vent_fail", "coolant_blast",
		"dock", "projector_start", "projector_fan", "lamp_strike", "projector_stop",
		"clone_start", "clone_run", "clone_drain", "clone_open", "rain_wash", "rain_floor", "rain_drip", "last_drop1", "last_drop2", "last_drop3", "power_up"],
	"interface": ["key"],
	"music": ["title"],
}
const RAIN := &"Rain" ## the sprinklers' own bus
var channel_of := {}
var _mask := AudioEffectAmplify.new()

## Every channel has two buses: "tools" for what is in your ears and "tools@" for what
## has a place in the world. The second kind all go through "World", so that the
## world can be shut out without touching anybody's volume settings.
func _ready() -> void:
	_bus("World", "Master")
	for id: String in CHANNEL:
		_bus(id, "Master")
		_bus(id + "@", "World")
		for sound: String in CHANNEL[id]:
			channel_of[sound] = id
	# The sprinklers answer to the facility's slider, but are not in "World": they take
	# a little off all that is in there, and that must not be them as well.
	_bus(RAIN, "facility")
	rain_level(0.0)
	AudioServer.add_bus_effect(AudioServer.get_bus_index("World"), _mask)
	mask(0.0)

## So many decibels less of everything that has a place in the world. Apart from that
## bus's volume, which belongs to the echo test chamber, and from the sliders.
func mask(db: float) -> void:
	_mask.volume_db = db
	var world := AudioServer.get_bus_index("World")
	if AudioServer.is_bus_effect_enabled(world, 0) != (db < 0.0):
		AudioServer.set_bus_effect_enabled(world, 0, db < 0.0)

func masked() -> float:
	return _mask.volume_db

## 0 to 1, for all of the sprinklers at once.
func rain_level(share: float) -> void:
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(RAIN), linear_to_db(maxf(share, 0.0001)))

func _bus(id: String, to: String) -> void:
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, id)
	AudioServer.set_bus_send(AudioServer.bus_count - 1, to)

func set_volume(channel: String, v: float) -> void:
	var db := linear_to_db(maxf(v, 0.0001))
	if channel == "master":
		AudioServer.set_bus_volume_db(0, db)
		return
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(channel), db)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(channel + "@"), db)

func bus(id: String) -> String:
	return channel_of.get(id, "facility")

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
	p.bus = bus(id)
	p.volume_db = db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

func play_at(id: String, parent: Node, pos: Vector3, db := 0.0, max_dist := 40.0, pitch := 1.0) -> void:
	var p := _make(parent, db, max_dist)
	p.bus = ("entity" if parent is Monster else bus(id)) + "@" # its splashes are its own
	p.stream = stream(id)
	p.pitch_scale = pitch
	p.global_position = pos
	p.finished.connect(p.queue_free)
	p.play()

func loop_at(id: String, parent: Node, db := 0.0, max_dist := 40.0) -> AudioStreamPlayer3D:
	var p := _make(parent, db, max_dist)
	p.stream = stream(id, true)
	p.bus = bus(id) + "@"
	return p

func loop(id: String, parent: Node, db := 0.0) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = stream(id, true)
	p.bus = bus(id)
	p.volume_db = db
	parent.add_child(p)
	return p

func _make(parent: Node, db: float, max_dist: float) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.volume_db = db
	p.unit_size = 5.0
	p.max_distance = max_dist
	parent.add_child(p)
	return p
