class_name Machine
extends StaticBody3D
## Harmless machinery. The radar cannot tell its thumping from a heartbeat,
## but a careful player can hear it hum.

func _ready() -> void:
	add_to_group("radar_contact")
	Furniture.dress(self, "vessel")
	Sfx.loop_at("hum", self, -10.0, 9.0).play(randf())
