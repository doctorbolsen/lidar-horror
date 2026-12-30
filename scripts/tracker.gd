class_name Tracker
extends StaticBody3D
## The remote for the collar the entity still wears. Whoever last held it left it
## in the entity's chamber. What it does once carried is up to Game and Player.

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 16 # the lidar sees it, but nobody trips over it
	collision_mask = 0
	var k := Kit.new()
	_model(k)
	Kit.fit(self, k.mesh(), k.solids)

## Lying on its back. The origin is in the middle of the case.
func _model(k: Kit) -> void:
	var dark := Looks.paint(Color(0.055, 0.06, 0.065), 0.55, 0.0, true)
	var orange := Looks.paint(Color(0.62, 0.24, 0.04), 0.45, 0.0, true)
	var steel := Looks.paint(Color(0.50, 0.52, 0.54), 0.28, 0.85, true)
	var red := Looks.paint(Color(0.48, 0.04, 0.03), 0.35, 0.0, true)
	k.box(Vector3.ZERO, Vector3(0.13, 0.05, 0.25), dark, false, Basis(), 0.016)
	for z: float in [-0.115, 0.115]: # rubber bumpers
		k.box(Vector3(0, 0, z), Vector3(0.142, 0.06, 0.035), orange, false, Basis(), 0.014)
	k.box(Vector3(0, 0.026, -0.045), Vector3(0.096, 0.008, 0.075), steel, false, Basis(), 0.003)
	k.box(Vector3(0, 0.030, -0.045), Vector3(0.082, 0.004, 0.061), dark, false, Basis(), 0.001) # the display, dead until held
	k.cyl(Vector3(0, 0.030, 0.045), 0.030, 0.014, steel, false, Basis(), -1.0, 20)
	k.cyl(Vector3(0, 0.040, 0.045), 0.022, 0.018, red, false, Basis(), -1.0, 20)
	for x: float in [-0.043, 0.043]: # a guard over the button
		k.pipe(Vector3(x, 0.024, 0.045), Vector3(x, 0.056, 0.045), 0.0045, steel)
	k.pipe(Vector3(-0.043, 0.056, 0.045), Vector3(0.043, 0.056, 0.045), 0.0045, steel)
	k.pipe(Vector3(0.045, 0.0, -0.12), Vector3(0.058, 0.02, -0.30), 0.006, dark) # aerial
	k.ball(Vector3(0.058, 0.02, -0.30), Vector3.ONE * 0.011, orange, 10)
	for x: float in [-0.053, 0.053]: # screws, and ribs for a gloved hand
		for z: float in [-0.088, 0.088]:
			k.cyl(Vector3(x, 0.026, z), 0.005, 0.005, steel, false, Basis(), -1.0, 6)
		for i in 6:
			k.box(Vector3(signf(x) * 0.066, 0, -0.05 + i * 0.02), Vector3(0.007, 0.036, 0.009), dark, false, Basis(), 0.002)
	k.box(Vector3(0.0, 0.001, -0.005), Vector3(0.134, 0.053, 0.026), Looks.paint(Color(0.24, 0.23, 0.20), 0.85, 0.0, true), false, Basis(), 0.014) # tape
	k.box(Vector3(-0.045, 0.027, 0.09), Vector3(0.010, 0.006, 0.010), Looks.glow(Color(0.7, 0.10, 0.04)), false, Basis(), 0.0)
	k.solid_box(Vector3.ZERO, Vector3(0.14, 0.07, 0.27))

func prompt() -> String:
	return "[%s] Take the tracker" % Settings.key("interact")

func interact(game: Game) -> void:
	game.request_tracker()
