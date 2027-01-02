extends Node
## Small helpers for playing the generated sounds in res://audio.
var cache := {}

## Which volume control each sound answers to (see Settings.CHANNELS).
const CHANNEL := {
	"ambience": ["ambience", "wall_bang1", "wall_bang2", "wall_bang3", "creak1", "creak2", "machinery", "pipe_knock", "wind",
		"cold_wind", "frost_creak1", "frost_creak2", "frost_creak3"],
	# The distant screeches go with its real voice, or the slider would tell them apart
	"entity": ["growl", "stomp", "scuttle", "screech", "far_screech1", "far_screech2", "far_screech3", "jumpscare", "grab", "bite", "kill_seize", "kill_slam", "kill_haul", "kill_breath", "kill_strike", "kill_screech", "duct_bang1", "duct_bang2", "duct_bang3", "duct_rush", "clicks", "click", "snap", "leap", "land", "caught",
		"chew1", "chew2", "chew3", "wreck1", "wreck2", "wreck3", "wreck4", "wreck5", "rake1", "rake2", "rake3", "scrape", "sniff", "near1", "near2", "near3", "poise", "rattle", "shiver", "thaw"],
	"tools": ["step", "bump", "crawl1", "crawl2", "crawl3", "crawl4", "crawl_wet1", "crawl_wet2", "crawl_wet3", "crawl_wet4", "cough", "drown", "submerge", "crank", "tick", "swap", "ping", "sweep", "pickup", "glitch", "heart", "breath", "breath_in", "breath_out", "gasp", "thud", "flash", "grate", "chirp", "ringing",
		"splash", "splash2", "splash3", "splash4", "wade1", "wade2", "wade3", "wade4", "tracker", "tracker_button", "tracker_dead", "collar_lost",
		"radar_tick", "radar_hum", "ice_crackle", "smack1", "smack2", "smack3", "smack4"],
	"facility": ["hum", "hatch_lift", "hatch_drop", "duct_hum", "duct_water", "siren", "buzzer", "power_down", "power_dip", "smash", "spray", "hiss", "radio", "airlock", "blast_door", "door_hit", "breaker", "flicker",
		"fluoro", "hatch_groan", "hatch_slam", "klaxon", "bolt", "plate", "relay", "pipe_hammer", "vent_fail", "coolant_blast",
		"dock", "projector_start", "projector_fan", "lamp_strike", "projector_stop",
		"clone_start", "clone_run", "clone_drain", "clone_open", "rain_wash", "rain_floor", "rain_drip", "last_drop1", "last_drop2", "last_drop3", "power_up"],
	"interface": ["key", "feat"],
	"music": ["title"],
}
const RAIN := &"Rain" ## the sprinklers' own bus
const BORE := &"Bore" ## everything that sounds in the maintenance tunnels
const CLEAR := 20000.0 ## hertz: a wall that takes nothing away
## What you do yourself that rings in a pipe, when you are in one.
const CLOSE := ["crawl1", "crawl2", "crawl3", "crawl4", "crawl_wet1", "crawl_wet2", "crawl_wet3", "crawl_wet4",
	"cough", "gasp", "breath_out", "bump", "thud", "hatch_lift", "hatch_drop"]
var channel_of := {}
var tube: CrawlSound ## carries sound through the maintenance tunnels, where there are any
var _walls := {} ## bus -> the filter and the loudness of what is between you and it, and where they are
var _mask := AudioEffectAmplify.new()

## Every channel has two buses: "tools" for what is in your ears and "tools@" for what
## has a place in the world. The second kind all go through "World", so that the
## world can be shut out without touching anybody's volume settings. A third, "tools~", is
## for what has a place in the maintenance tunnels: those go through "Bore", into steel.
func _ready() -> void:
	_bus("World", "Master")
	_bus(BORE, "Master")
	for id: String in CHANNEL:
		_bus(id, "Master")
		_bus(id + "@", "World")
		_bus(id + "~", BORE)
		for sound: String in CHANNEL[id]:
			channel_of[sound] = id
	# The sprinklers answer to the facility's slider, but are not in "World": they take
	# a little off all that is in there, and that must not be them as well.
	_bus(RAIN, "facility")
	rain_level(0.0)
	AudioServer.add_bus_effect(AudioServer.get_bus_index("World"), _mask)
	mask(0.0)
	var pipe := AudioEffectReverb.new() # close, hard and dark
	pipe.room_size = 0.32
	pipe.damping = 0.72
	pipe.predelay_msec = 9.0
	pipe.predelay_feedback = 0.25
	pipe.hipass = 0.08
	pipe.spread = 0.6
	pipe.dry = 0.9
	pipe.wet = 0.2
	AudioServer.add_bus_effect(AudioServer.get_bus_index(BORE), pipe)
	for b: StringName in [&"World", BORE, RAIN]:
		var at := AudioServer.get_bus_index(b)
		var low := AudioEffectLowPassFilter.new()
		low.db = AudioEffectFilter.FILTER_12DB
		var less := AudioEffectAmplify.new()
		_walls[b] = [low, less, AudioServer.get_bus_effect_count(at)]
		AudioServer.add_bus_effect(at, low)
		AudioServer.add_bus_effect(at, less)
		muffle(b, 0.0, CLEAR)

## Puts a wall in front of a whole bus: so many decibels off, and little left above `hz`.
## "World" and "Bore" are CrawlSound's to set, "Rain" is RainSound's. Like mask() it is
## separate from the buses' volumes: see there.
func muffle(b: StringName, db: float, hz: float) -> void:
	var wall: Array = _walls[b]
	wall[0].cutoff_hz = minf(hz, CLEAR)
	wall[1].volume_db = db
	var at := AudioServer.get_bus_index(b)
	for i: int in 2:
		var on := hz < CLEAR if i == 0 else db != 0.0
		if AudioServer.is_bus_effect_enabled(at, wall[2] + i) != on:
			AudioServer.set_bus_effect_enabled(at, wall[2] + i, on)

## What is in front of a bus: decibels and hertz.
func muffled(b: StringName) -> Vector2:
	return Vector2(_walls[b][1].volume_db, _walls[b][0].cutoff_hz)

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
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(channel + "~"), db)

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
	p.bus = bus(id) + ("~" if tube and tube.below > 0.5 and id in CLOSE else "")
	p.volume_db = db
	p.pitch_scale = pitch
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()

## In the maintenance tunnels, and for their lids, CrawlSound takes it from here: just say
## where it really is.
func play_at(id: String, parent: Node, pos: Vector3, db := 0.0, max_dist := 40.0, pitch := 1.0) -> void:
	var p := _make(parent, db, max_dist)
	p.bus = ("entity" if parent is Monster else bus(id)) + "@" # its splashes are its own
	p.stream = stream(id)
	p.pitch_scale = pitch
	p.global_position = pos
	p.finished.connect(p.queue_free)
	if tube:
		tube.take(p, max_dist, id)
	p.play()

## What hangs on the entity or on a player goes with them through the maintenance tunnels
## by itself. Change its volume_db as you like, but leave its bus, place and distances alone.
func loop_at(id: String, parent: Node, db := 0.0, max_dist := 40.0) -> AudioStreamPlayer3D:
	var p := _make(parent, db, max_dist)
	p.stream = stream(id, true)
	p.bus = bus(id) + "@"
	var who := parent
	while who and not (who is Monster or who is Player or who is Thief):
		who = who.get_parent()
	if who:
		p.set_meta("sound", id)
		p.add_to_group("moving_loops")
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
