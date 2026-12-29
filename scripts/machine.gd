class_name Machine
extends StaticBody3D
## Harmless machinery. The radar cannot tell its thumping from a heartbeat,
## but a careful player can hear it hum.

func _ready() -> void:
	add_to_group("radar_contact")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.3, 0.28, 0.25)
	Props.box(self, Vector3(0, 0.6, 0.35), Vector3(1.0, 1.2, 0.8), mat)
	Props.box(self, Vector3(0.2, 1.4, 0.3), Vector3(0.3, 0.5, 0.3), mat)
	Sfx.loop_at("hum", self, -10.0, 9.0).play(randf())
