class_name Speaker
extends StaticBody3D
signal turned_on(s: Speaker)
var index := 0
var label := ""
var near_panel := false
var on := false
var blaring := 0.0 ## seconds since it was switched on
var dead := false
var surge := 0.0 ## seconds left of being overloaded; the entity cannot follow that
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
	elif surge <= 0.0:
		player.stop()

## Sound off whether it is on or not, along with every other speaker.
func overload(time: float) -> void:
	if dead:
		return
	surge = time
	if not player.playing:
		player.play()

func _process(dt: float) -> void:
	if on:
		blaring += dt
	if surge > 0.0:
		surge -= dt
		if surge <= 0.0 and not on:
			player.stop()

## The power is gone.
func cut() -> void:
	set_on(false)
	surge = 0.0
	player.stop()

## It has had enough of this one.
func unbearable() -> bool:
	return on and blaring > Tuning.SPEAKER_PATIENCE

func destroy() -> void:
	if dead:
		return
	surge = 0.0
	set_on(false)
	player.stop()
	dead = true
	Sfx.play_at("smash", self, global_position, 6.0, 60.0)
