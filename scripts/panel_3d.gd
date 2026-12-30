class_name Panel3D
extends StaticBody3D
## Exit lockdown panel. Hack it, or have the entity smash it.
var index := 0
var dead := false
var puzzle := HackUI.Kind.NEEDLE ## fixed for the run, so walking away does not reroll it
var cooldown := 0.0
var led := StandardMaterial3D.new()

func _ready() -> void:
	add_to_group("interactable")
	Furniture.dress(self, "panel")
	led.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	led.albedo_color = Color(0.9, 0.1, 0.05)
	Props.mesh(self, Vector3(0.28, 0.36, 0.135), Vector3(0.035, 0.035, 0.03), led)

func _process(dt: float) -> void:
	if dead:
		return
	cooldown = maxf(0.0, cooldown - dt)
	# Tiny blinking LED; fast amber while locked out.
	var ms := Time.get_ticks_msec()
	if cooldown > 0.0:
		led.albedo_color = Color(1, 0.6, 0) if ms % 300 < 150 else Color.BLACK
	else:
		led.albedo_color = Color(0.9, 0.1, 0.05) if ms % 2000 < 1200 else Color.BLACK

func prompt() -> String:
	if dead:
		return ""
	if cooldown > 0.0:
		return "Panel locked out: %d s" % ceili(cooldown)
	return "[E] Hack panel"

func interact(game: Game) -> void:
	if not dead and cooldown <= 0.0:
		game.open_hack(self)

func fail() -> void:
	cooldown = Tuning.HACK_COOLDOWN
	Sfx.play_at("buzzer", self, global_position, 6.0, 70.0)

func destroy() -> void:
	if dead:
		return
	dead = true
	led.albedo_color = Color.BLACK
	Sfx.play_at("power_down", self, global_position, 4.0, 60.0)
