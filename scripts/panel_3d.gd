class_name Panel3D
extends StaticBody3D
## Exit lockdown panel. Hack it, or have the entity smash it. A blinking red strip
## while it holds, a steady cold green one once hacked, and no light if smashed.
const LOCKED := Color(0.95, 0.09, 0.05)
const HACKED := Color(0.35, 1.0, 0.72)
const WAITING := Color(1.0, 0.6, 0.0)

var index := 0
var dead := false
var lone := false ## no speaker anywhere near, and too tough for the entity: it must be hacked
var smashed := false ## by the entity, not by you
var puzzle := HackUI.Kind.NEEDLE ## fixed for the run, so walking away does not reroll it
var cooldown := 0.0
var led := StandardMaterial3D.new()
var glow := OmniLight3D.new()
var count := Label3D.new() ## seconds of lock-out left, on its own screen

func _ready() -> void:
	add_to_group("interactable")
	Furniture.dress(self, "panel")
	led.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	Props.mesh(self, Vector3(0, 0.43, 0.135), Vector3(0.56, 0.035, 0.03), led)
	Props.mesh(self, Vector3(0.28, 0.32, 0.135), Vector3(0.035, 0.035, 0.03), led)
	# Enough to find it by from across a room, not to see the room by.
	glow.omni_range = 1.6
	glow.omni_attenuation = 1.6
	glow.position = Vector3(0, 0.43, 0.34)
	add_child(glow)
	count.font = Style.DIAL
	count.font_size = 96
	count.pixel_size = 0.0019
	count.outline_size = 0
	count.modulate = WAITING
	count.position = Vector3(-0.06, 0.2, 0.15)
	count.visible = false
	add_child(count)
	_shine(LOCKED, 1.0)

func _shine(col: Color, level: float) -> void:
	led.albedo_color = col * level
	led.albedo_color.a = 1.0
	glow.light_color = col
	glow.light_energy = 0.045 * level
	glow.visible = level > 0.0

func _process(dt: float) -> void:
	if dead:
		return
	cooldown = maxf(0.0, cooldown - dt)
	count.visible = cooldown > 0.0
	count.text = "%02d" % ceili(cooldown)
	var ms := Time.get_ticks_msec()
	if cooldown > 0.0: # fast amber while locked out
		_shine(WAITING, 1.0 if ms % 700 < 350 else 0.0)
	else:
		_shine(LOCKED, 1.0 if ms % 2000 < 1200 else 0.0)

func prompt() -> String:
	if dead or cooldown > 0.0: # its screen counts the seconds
		return ""
	return "[%s] Hack" % Settings.key("interact")

func interact(game: Game) -> void:
	if not dead and cooldown <= 0.0:
		game.open_hack(self)

func fail() -> void:
	cooldown = Tuning.HACK_COOLDOWN
	Sfx.play_at("buzzer", self, global_position, 6.0, 70.0)

func destroy(by_entity := false) -> void:
	if dead:
		return
	dead = true
	count.visible = false
	smashed = by_entity
	Sfx.play_at("power_down", self, global_position, 4.0, 60.0)
	if smashed:
		_shine(LOCKED, 0.0)
		_wreck()
	else:
		_shine(HACKED, 1.0)
		_screens(Looks.crt(Color(0.10, 0.42, 0.30), 5.0))

## Give every screen on it another picture.
func _screens(look: Material) -> void:
	for m: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			var was := m.mesh.surface_get_material(i) as ShaderMaterial
			if was and was.shader == load("res://shaders/crt.gdshader"):
				m.set_surface_override_material(i, look)

## Buckled off the wall, its face torn open, wires out. One burst of sparks.
func _wreck() -> void:
	_screens(Looks.paint(Color(0.012, 0.012, 0.014), 0.2))
	for m in get_children():
		if m is MeshInstance3D:
			m.transform = Transform3D(Basis.from_euler(Vector3(0.07, -0.05, -0.11)), Vector3(0.02, -0.07, 0.03)) * m.transform
	var k := Kit.new()
	var dark := Looks.paint(Color(0.02, 0.02, 0.022), 0.9)
	var bent := Looks.paint(Color(0.32, 0.31, 0.29), 0.55, 0.7)
	var rng := RandomNumberGenerator.new()
	rng.seed = index
	k.box(Vector3(-0.08, 0.12, 0.17), Vector3(0.42, 0.36, 0.02), dark, false, Basis(Vector3.BACK, 0.3), 0.0)
	for i in 9: # the edges of the hole, peeled outwards
		var a := TAU * i / 9.0 + rng.randf_range(-0.2, 0.2)
		var way := Vector3(cos(a), sin(a) * 0.85, 0)
		var side := Vector3(-way.y, way.x, 0) * rng.randf_range(0.05, 0.09)
		var root := Vector3(-0.08, 0.12, 0.17) + way * 0.21
		k.shard(root - side, root + side, root + way * rng.randf_range(0.02, 0.10) + Vector3(0, 0, rng.randf_range(0.07, 0.17)), bent)
	for i in 5:
		var from := Vector3(rng.randf_range(-0.2, 0.1), rng.randf_range(0.0, 0.2), 0.18)
		var bend := from + Vector3(rng.randf_range(-0.06, 0.06), -0.10, rng.randf_range(0.05, 0.13))
		var wire := Looks.paint([Color(0.4, 0.05, 0.03), Color(0.03, 0.03, 0.035), Color(0.45, 0.33, 0.04)][i % 3], 0.6)
		k.pipe(from, bend, 0.008, wire)
		k.pipe(bend, bend + Vector3(rng.randf_range(-0.05, 0.05), -rng.randf_range(0.15, 0.4), -0.02), 0.008, wire)
	Kit.fit(self, k.mesh(), [])
	var sparks := CPUParticles3D.new()
	sparks.amount = 46
	sparks.lifetime = 0.8
	sparks.one_shot = true
	sparks.explosiveness = 0.85
	sparks.direction = Vector3(0, 0.3, 1)
	sparks.spread = 50.0
	sparks.initial_velocity_min = 1.5
	sparks.initial_velocity_max = 4.5
	sparks.gravity = Vector3(0, -9.0, 0)
	var dot := BoxMesh.new()
	dot.size = Vector3(0.012, 0.012, 0.012)
	dot.material = Looks.glow(Color(1.0, 0.72, 0.3))
	sparks.mesh = dot
	add_child(sparks)
	sparks.position = Vector3(0, 0.1, 0.2)
	sparks.emitting = true
