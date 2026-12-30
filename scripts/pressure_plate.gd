class_name PressurePlate
extends StaticBody3D
## A floor sensor. Anything heavy that crosses it shows up on the office board
## that watches it: you, a friend, or the entity, even when it is stalking.
## Every computer works this out for itself from where everyone is standing.

var room := 0 ## index into Facility.rooms
var pressed := false
var quiet_for := INF ## seconds since something last stood here
var led := StandardMaterial3D.new()

func _ready() -> void:
	collision_layer = 16 # the lidar sees it, but nobody trips over it
	collision_mask = 0
	Props.box(self, Vector3(0, 0.015, 0), Vector3(1.5, 0.03, 1.5), Looks.metal(Color(0.2, 0.21, 0.2)))
	led.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	led.albedo_color = Color.BLACK
	Props.mesh(self, Vector3(0.68, 0.035, 0.68), Vector3(0.04, 0.02, 0.04), led)

func _physics_process(dt: float) -> void:
	var now := false
	for n: Node3D in get_tree().get_nodes_in_group("walker"):
		var d := n.global_position - global_position
		if absf(d.x) < 0.75 and absf(d.z) < 0.75:
			now = true
	if now and not pressed:
		Sfx.play_at("plate", self, global_position, -8.0, 14.0)
	pressed = now
	quiet_for = 0.0 if now else quiet_for + dt
	led.albedo_color = Color(1.0, 0.55, 0.1) if now else Color.BLACK
