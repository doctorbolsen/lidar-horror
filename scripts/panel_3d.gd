class_name Panel3D
extends StaticBody3D
## Exit lockdown panel. Hack it, or have the entity smash it.
signal destroyed
var dead := false
var cooldown := 0.0
var led := StandardMaterial3D.new()

func _ready() -> void:
	add_to_group("interactable")
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.25, 0.27, 0.3)
	Props.box(self, Vector3.ZERO, Vector3(0.8, 1.0, 0.2), mat)
	Props.box(self, Vector3(0, 0.15, 0.13), Vector3(0.55, 0.35, 0.08), mat)
	led.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	led.albedo_color = Color(0.9, 0.1, 0.05)
	Props.mesh(self, Vector3(0.3, 0.42, 0.12), Vector3(0.035, 0.035, 0.03), led)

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
	NoiseBus.emit_noise(global_position, Tuning.NOISE_HACK_FAIL, true)

func destroy() -> void:
	if dead:
		return
	dead = true
	led.albedo_color = Color.BLACK
	Sfx.play_at("power_down", self, global_position, 4.0, 60.0)
	destroyed.emit()
