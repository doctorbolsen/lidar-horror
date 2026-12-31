class_name Outside
extends Node3D
## The world beyond the hatch: a snowbound forest under a full moon. The origin is
## the middle of the hatch, at floor level, and +Z leads out through a short
## tunnel into the open.
##
## Seen through the open hatch, on the title screen, and at the end. It uses its
## own random generator, so it never disturbs the map everybody shares.

const LAYER := 16 ## the moon only shines on things out here
const TUNNEL := 5.0
const FAR := 150.0
const PATCH := 30.0 ## the trees are drawn by the patch, so those behind you are left out

static var _ground: ArrayMesh
static var _trees: Array[ArrayMesh] = []
static var _sky: ShaderMaterial

var moon_dir := Vector3(0.035, 0.165, 1.0).normalized()
var title := false ## the title screen looks back at the portal instead
var lamp: OmniLight3D
var wind: AudioStreamPlayer3D

func _ready() -> void:
	var snow := ShaderMaterial.new()
	snow.shader = load("res://shaders/snow.gdshader")
	snow.set_shader_parameter("noise_tex", Looks.noise())
	_portal(snow)
	if _ground == null:
		_ground = _shape_ground()
	var ground := MeshInstance3D.new()
	ground.mesh = _ground
	ground.material_override = snow
	ground.layers = LAYER
	add_child(ground)
	_forest()
	_markers()
	_snowfall()
	var moon := DirectionalLight3D.new()
	moon.light_color = Color(0.62, 0.74, 1.0)
	moon.light_energy = 0.42 if title else 0.55
	moon.light_cull_mask = LAYER
	moon.shadow_caster_mask = LAYER
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 90.0
	moon.light_volumetric_fog_energy = 0.0 # it would light the haze indoors too
	add_child(moon)
	moon.basis = Basis.looking_at(-moon_dir)
	if not title: # moonlight falling in through the open hatch
		var beam := SpotLight3D.new()
		beam.light_color = Color(0.55, 0.70, 1.0)
		beam.light_energy = 5.0
		beam.light_volumetric_fog_energy = 1.6
		beam.spot_range = 34.0
		beam.spot_angle = 13.0
		beam.spot_attenuation = 0.5
		beam.shadow_enabled = true
		add_child(beam)
		beam.look_at_from_position(Vector3(0.6, 4.4, 18.0), Vector3(0.0, 0.9, 0.0))
	wind = Sfx.loop_at("wind", self, 2.0, 45.0)
	wind.position = Vector3(0, 2, TUNNEL + 3.0)
	visibility_changed.connect(_wind)
	_wind()

func _wind() -> void:
	if is_visible_in_tree():
		if not wind.playing:
			wind.play()
	else:
		wind.stop()

## The sky to go with it.
func sky() -> ShaderMaterial:
	if _sky == null:
		_sky = ShaderMaterial.new()
		_sky.shader = load("res://shaders/night_sky.gdshader")
		_sky.set_shader_parameter("noise_tex", Looks.noise())
	_sky.set_shader_parameter("moon_dir", moon_dir)
	return _sky

# --- Ground ---

static func height(x: float, z: float) -> float:
	var hill := 5.2 * smoothstep(14.0, 1.0, z) + 0.10 * maxf(0.0, -z)
	if z > TUNNEL: # cut away in front of the portal
		hill *= smoothstep(1.9, 6.5, absf(x) - (z - TUNNEL) * 0.10)
	var open := smoothstep(2.0, 16.0, absf(x) + maxf(0.0, z - 60.0) * 0.4) # the way out stays level
	var dunes := 0.9 * sin(x * 0.11 + 1.3 * sin(z * 0.05)) + 0.6 * sin(z * 0.13 + x * 0.07) + 0.25 * sin(x * 0.41 + z * 0.33)
	return hill + open * (dunes + 0.9 + 0.035 * absf(x)) + 0.03 * sin(x * 1.7 + z * 0.9)

static func _shape_ground() -> ArrayMesh:
	var xs: Array[float] = []
	var zs: Array[float] = []
	var v := -110.0
	while v <= 110.0: # finer near the middle
		xs.append(v)
		v += 0.5 if absf(v) < 12.0 else (1.5 if absf(v) < 40.0 else 5.0)
	v = -46.0
	while v < TUNNEL - 0.1:
		zs.append(v)
		v += 1.0
	zs.append_array([TUNNEL - 0.05, TUNNEL + 0.05])
	v = TUNNEL + 0.5
	while v < FAR:
		zs.append(v)
		v += 0.5 if v < 24.0 else (1.5 if v < 60.0 else 5.0)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in zs:
		for x in xs:
			var e := 0.2
			var side := 1.0 if z > TUNNEL else -1.0 # measure the slope on this side of the drop
			st.set_normal(Vector3(height(x - e, z) - height(x + e, z), 2 * e, side * 2.0 * (height(x, z) - height(x, z + side * e))).normalized())
			st.add_vertex(Vector3(x, height(x, z), z))
	for i in zs.size() - 1:
		for j in xs.size() - 1:
			if zs[i] < TUNNEL and zs[i + 1] > TUNNEL and absf(xs[j]) < 4.4:
				continue # the portal stands here
			var a := i * xs.size() + j
			var b := a + xs.size()
			for k: int in [a, a + 1, b, a + 1, b + 1, b]:
				st.add_index(k)
	return st.commit()

# --- Portal ---

func _portal(white: Material) -> void:
	var stone := Looks.concrete(Color(0.36, 0.37, 0.38))
	var body := StaticBody3D.new()
	add_child(body)
	for side: float in [-1.0, 1.0]:
		Props.box(body, Vector3(side * 2.0, 1.5, TUNNEL / 2), Vector3(0.3, 3.0, TUNNEL), stone)
		Props.box(body, Vector3(side * 3.25, 2.2, TUNNEL), Vector3(2.8, 4.4, 0.6), stone)
		Props.box(body, Vector3(side * 4.75, 1.8, TUNNEL + 0.4), Vector3(0.5, 4.6, 1.4), stone) # holds back the bank
		for y: float in [0.8, 1.6, 2.4]:
			Props.mesh(body, Vector3(side * 3.25, y, TUNNEL + 0.31), Vector3(2.8, 0.03, 0.02), Looks.paint(Color(0.03, 0.03, 0.03), 0.9))
	Props.box(body, Vector3(0, 3.7, TUNNEL), Vector3(3.8, 1.4, 0.6), stone)
	Props.box(body, Vector3(0, 3.1, TUNNEL / 2), Vector3(4.2, 0.2, TUNNEL), stone)
	Props.box(body, Vector3(0, -0.1, TUNNEL / 2 + 0.2), Vector3(4.2, 0.2, TUNNEL + 0.4), stone)
	for i in 5: # ribs in the tunnel
		Props.mesh(body, Vector3(0, 2.94, 0.8 + i * 0.95), Vector3(3.7, 0.12, 0.14), Looks.metal(Color(0.3, 0.32, 0.33)))
	var kit := Kit.new()
	kit.box(Vector3(0, 4.52, TUNNEL - 0.05), Vector3(9.5, 0.34, 1.0), white, false, Basis(), 0.14)
	for side: float in [-1.0, 1.0]: # drifted into the corners
		kit.ball(Vector3(side * 2.0, -0.05, TUNNEL + 0.5), Vector3(1.0, 0.30, 1.5), white, 28)
		kit.ball(Vector3(side * 3.7, -0.05, TUNNEL + 0.6), Vector3(1.9, 0.62, 1.9), white, 28)
		kit.ball(Vector3(side * 1.85, -0.03, TUNNEL - 0.9), Vector3(0.55, 0.16, 1.9), white, 24)
	# Lamp over the opening, in a cage
	var steel := Looks.paint(Color(0.16, 0.17, 0.18), 0.5, 0.6)
	kit.box(Vector3(0, 3.62, TUNNEL + 0.36), Vector3(0.34, 0.26, 0.14), steel)
	kit.cyl(Vector3(0, 3.42, TUNNEL + 0.46), 0.09, 0.18, Looks.glow(Color(1.0, 0.72, 0.38)))
	kit.ring(Vector3(0, 3.36, TUNNEL + 0.46), 0.13, 0.012, steel)
	kit.ring(Vector3(0, 3.46, TUNNEL + 0.46), 0.13, 0.012, steel)
	kit.box(Vector3(2.9, 3.0, TUNNEL + 0.33), Vector3(1.5, 0.62, 0.04), Looks.paint(Color(0.62, 0.46, 0.05), 0.5))
	for i in 7: # icicles
		kit.cyl(Vector3(-1.5 + i * 0.47, 2.86 - 0.05 * (i * 3 % 4), TUNNEL + 0.24), 0.003, 0.3 + 0.1 * (i * 3 % 4), Looks.paint(Color(0.65, 0.8, 0.95), 0.1), false, Basis(), 0.03, 6)
	var trim := MeshInstance3D.new()
	trim.mesh = kit.mesh()
	add_child(trim)
	var sign_text := Label3D.new()
	sign_text.text = "SITE 9\nAUTHORISED ENTRY ONLY"
	sign_text.font_size = 40
	sign_text.pixel_size = 0.0027
	sign_text.outline_size = 0
	sign_text.modulate = Color(0.02, 0.02, 0.02)
	sign_text.shaded = true
	add_child(sign_text)
	sign_text.position = Vector3(2.9, 3.0, TUNNEL + 0.355)
	for m: Node in find_children("*", "GeometryInstance3D", true, false):
		(m as GeometryInstance3D).layers = 1 | LAYER
	lamp = OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.76, 0.48)
	lamp.light_energy = 2.2 if title else 0.8
	lamp.omni_range = 13.0
	lamp.shadow_enabled = true
	add_child(lamp)
	lamp.position = Vector3(0, 3.3, TUNNEL + 0.75)

# --- Forest ---

## One spruce: a trunk and tiers of drooping, ragged boughs.
static func _spruce(rng: RandomNumberGenerator) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tall := rng.randf_range(8.0, 13.0)
	var wide := tall * rng.randf_range(0.17, 0.23)
	for i in 6:
		var a := i * TAU / 6
		var b := (i + 1) * TAU / 6
		var foot := [Vector3(cos(a), 0, sin(a)) * 0.2, Vector3(cos(b), 0, sin(b)) * 0.2]
		for p: Vector3 in [foot[0], Vector3(0, tall * 0.8, 0), foot[1]]:
			st.set_uv(Vector2(0, 1))
			st.set_normal(Vector3(cos(a), 0, sin(a)))
			st.add_vertex(p - Vector3.UP * (0.8 if p.y == 0.0 else 0.0))
	var tiers := 13
	for t in tiers:
		var up := float(t) / tiers
		var y := lerpf(1.1, tall - 0.5, pow(up, 0.92))
		var r := wide * pow(1.0 - up, 0.85) * rng.randf_range(0.85, 1.12) + 0.12
		var tip := y + r * 0.55 + 0.45
		var points := 9 + int(9 * (1.0 - up))
		var spin := rng.randf() * TAU
		var rim: Array[Vector3] = []
		for i in points * 2: # long boughs with gaps between them
			var a := spin + i * PI / points
			var far := r * (rng.randf_range(0.85, 1.15) if i % 2 == 0 else rng.randf_range(0.42, 0.62))
			rim.append(Vector3(cos(a) * far, y - far * rng.randf_range(0.25, 0.42) + (0.12 if i % 2 else 0.0), sin(a) * far))
		for i in rim.size():
			var p := rim[i]
			var q := rim[(i + 1) % rim.size()]
			var top := Vector3(0, tip, 0)
			var n := (q - top).cross(p - top).normalized()
			if n.y < 0.0:
				n = -n
			for c: Array in [[top, 0.0], [p, 1.0 if i % 2 == 0 else 0.5], [q, 0.5 if i % 2 == 0 else 1.0]]:
				st.set_uv(Vector2(c[1], 0))
				st.set_normal((n + Vector3(c[0].x, 0, c[0].z).normalized() * 0.4).normalized())
				st.add_vertex(c[0])
	return st.commit()

func _forest() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	if _trees.is_empty():
		for i in 5:
			_trees.append(_spruce(rng))
	var bark := ShaderMaterial.new()
	bark.shader = load("res://shaders/spruce.gdshader")
	bark.set_shader_parameter("noise_tex", Looks.noise())
	rng.seed = 21
	var spots: Array[Array] = [[], [], [], [], []]
	var taken: Array[Vector2] = []
	for i in 2600:
		var p := Vector2(rng.randf_range(-95, 95), rng.randf_range(-44.0 if title else 9.0, 135.0))
		var size := rng.randf_range(0.55, 1.25)
		var gap := 3.0 + 0.055 * p.y if p.y > 0.0 else 0.0
		if p.y < 16.0 and p.y > 0.0:
			gap = 9.0
		if absf(p.x) < gap + 1.6 * size or (p.y <= 0.0 and p.y > -9.0):
			continue
		if title and p.y > 6.0 and absf(p.x) < 12.0 + p.y * 0.2:
			continue # room for the camera
		if title and p.y < 0.0: # and a gap for the moon
			var look := p - Vector2(-5.2, 17.5)
			if absf(wrapf(look.angle() - Vector2(moon_dir.x, moon_dir.z).angle(), -PI, PI)) < 0.15:
				continue
		var apart := 2.6 if p.length() < 60.0 else 3.6
		if taken.any(func(o: Vector2) -> bool: return o.distance_squared_to(p) < apart * apart):
			continue
		taken.append(p)
		var x := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(size, size * rng.randf_range(0.9, 1.15), size)), Vector3(p.x, height(p.x, p.y) - 0.1, p.y))
		spots[rng.randi() % 5].append(x)
	for i in 5:
		var patches := {}
		for x: Transform3D in spots[i]:
			patches.get_or_add(Vector2i((Vector2(x.origin.x, x.origin.z) / PATCH).floor()), []).append(x)
		for patch: Array in patches.values():
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = _trees[i]
			mm.instance_count = patch.size()
			for j in patch.size():
				mm.set_instance_transform(j, patch[j])
			var m := MultiMeshInstance3D.new()
			m.multimesh = mm
			m.material_override = bark
			m.layers = LAYER
			m.extra_cull_margin = 0.5 # they sway
			add_child(m)

## Route markers: poles leading off into the trees.
func _markers() -> void:
	var kit := Kit.new()
	for i in range(3 if title else 0, 9):
		for side: float in [-1.0, 1.0]:
			var x := side * 2.7 + 0.5 * sin(i * 1.1)
			var z := 11.0 + i * 7.0
			var y := height(x, z)
			kit.pipe(Vector3(x, y - 0.2, z), Vector3(x + 0.03 * side, y + 1.5, z), 0.028, Looks.paint(Color(0.05, 0.05, 0.05), 0.8))
			kit.cyl(Vector3(x + 0.03 * side, y + 1.36, z), 0.036, 0.2, Looks.paint(Color(0.75, 0.16, 0.03), 0.4), false, Basis(), -1.0, 10)
	var m := MeshInstance3D.new()
	m.mesh = kit.mesh()
	m.layers = LAYER
	add_child(m)

func _snowfall() -> void:
	var flake := QuadMesh.new()
	flake.size = Vector2(0.035, 0.035)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	var dot := GradientTexture2D.new()
	dot.width = 32
	dot.height = 32
	dot.fill = GradientTexture2D.FILL_RADIAL
	dot.fill_from = Vector2(0.5, 0.5)
	dot.fill_to = Vector2(1.0, 0.5)
	dot.gradient = Gradient.new()
	dot.gradient.set_color(0, Color.WHITE)
	dot.gradient.set_color(1, Color(1, 1, 1, 0))
	mat.albedo_texture = dot
	flake.material = mat
	for near: bool in [true, false]:
		var fall := GPUParticles3D.new()
		var move := ParticleProcessMaterial.new()
		move.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		move.emission_box_extents = Vector3(9, 4.5, 8) if near else Vector3(30, 9, 26)
		move.direction = Vector3(-1, -0.7, -0.35)
		move.spread = 14.0
		move.initial_velocity_min = 0.7
		move.initial_velocity_max = 1.7
		move.gravity = Vector3(-0.05, -0.12, -0.03)
		move.turbulence_enabled = true
		move.turbulence_noise_strength = 0.7
		move.turbulence_noise_scale = 3.0
		move.scale_min = 0.5
		move.scale_max = 1.5
		move.color = Color(0.62, 0.72, 0.9, 0.75)
		fall.process_material = move
		fall.draw_pass_1 = flake
		fall.amount = 700 if near else 1800
		fall.lifetime = 9.0
		fall.preprocess = 9.0
		fall.position = Vector3(1.5, 4.0, TUNNEL + 8.5) if near else Vector3(6, 7.0, TUNNEL + 32.0)
		fall.visibility_aabb = AABB(Vector3(-45, -14, -40), Vector3(90, 28, 80))
		fall.layers = LAYER
		add_child(fall)

# --- The hatch itself ---

## Returns [door, wheel, bolts]. The door's origin is its hinge.
static func hatch(parent: Node3D, at: Vector3) -> Array[Node3D]:
	var bulkhead := Furniture.make("bulkhead")
	parent.add_child(bulkhead)
	bulkhead.position = at
	var door := AnimatableBody3D.new()
	door.sync_to_physics = false
	parent.add_child(door)
	door.position = at + Vector3(-1.4, 1.42, 0.1)
	Furniture.dress(door, "hatch")
	var wheel := Node3D.new()
	door.add_child(wheel)
	wheel.position = Vector3(1.4, 0, -0.32)
	Furniture.dress(wheel, "hatch_wheel")
	var bolts := Node3D.new()
	door.add_child(bolts)
	bolts.position = Vector3(1.4, 0, 0)
	Furniture.dress(bolts, "hatch_bolts")
	return [door, wheel, bolts]
