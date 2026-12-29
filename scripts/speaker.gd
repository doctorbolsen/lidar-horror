class_name Speaker
extends StaticBody3D
signal turned_on(s: Speaker)
var index := 0
var label := ""
var near_panel := false
var on := false
var dead := false
var player: AudioStreamPlayer3D

func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.3, 0.3)
	Props.box(self, Vector3.ZERO, Vector3(0.45, 0.5, 0.3), mat)
	player = Sfx.loop_at("siren", self, 4.0, 75.0)

func set_on(v: bool) -> void:
	if dead or v == on:
		return
	on = v
	if on:
		player.play()
		turned_on.emit(self)
	else:
		player.stop()

func destroy() -> void:
	if dead:
		return
	set_on(false)
	dead = true
	Sfx.play_at("smash", self, global_position, 6.0, 60.0)
