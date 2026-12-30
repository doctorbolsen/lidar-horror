class_name Speaker
extends StaticBody3D
signal turned_on(s: Speaker)
var index := 0
var label := ""
var near_panel := false
var on := false
var blaring := 0.0 ## seconds since it was switched on
var dead := false
var player: AudioStreamPlayer3D

func _ready() -> void:
	Furniture.dress(self, "horn")
	player = Sfx.loop_at("siren", self, 4.0, 75.0)

func set_on(v: bool) -> void:
	if dead or v == on:
		return
	on = v
	blaring = 0.0
	if on:
		player.play()
		turned_on.emit(self)
	else:
		player.stop()

func _process(dt: float) -> void:
	if on:
		blaring += dt

## It has had enough of this one.
func unbearable() -> bool:
	return on and blaring > Tuning.SPEAKER_PATIENCE

func destroy() -> void:
	if dead:
		return
	set_on(false)
	dead = true
	Sfx.play_at("smash", self, global_position, 6.0, 60.0)
