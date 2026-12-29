class_name Looks
## Shared materials, and the environment (ambient occlusion and fog).

const FLOOR_LAYER := 2 ## visual layer the puddle mirror must not see
const DATA_LAYER := 4 ## lidar dots: readings, not real objects, so no reflection

static var _noise: NoiseTexture2D

static func noise() -> NoiseTexture2D:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 11 # fixed, so concrete looks the same for everyone
		n.frequency = 0.012
		n.fractal_octaves = 5
		_noise = NoiseTexture2D.new()
		_noise.width = 512
		_noise.height = 512
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = n
	return _noise

static func _shader(id: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/%s.gdshader" % id)
	return m

static func concrete(tint: Color) -> ShaderMaterial:
	var m := _shader("concrete")
	m.set_shader_parameter("noise_tex", noise())
	m.set_shader_parameter("tint", tint)
	return m

static func metal(paint: Color, stripes_below := -100.0) -> ShaderMaterial:
	var m := _shader("metal")
	m.set_shader_parameter("noise_tex", noise())
	m.set_shader_parameter("paint", paint)
	m.set_shader_parameter("stripes_below", stripes_below)
	return m

static func puddle() -> ShaderMaterial:
	var m := _shader("puddle")
	m.set_shader_parameter("noise_tex", noise())
	return m

static func caustics() -> ShaderMaterial:
	return _shader("caustics")

static func environment() -> Environment:
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color.BLACK
	e.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	e.ssao_enabled = true
	e.ssao_radius = 1.2
	e.ssao_intensity = 2.5
	e.ssao_light_affect = 0.6 # there is no ambient light, so darken lamps too
	e.volumetric_fog_enabled = true
	e.volumetric_fog_density = 0.018
	e.volumetric_fog_albedo = Color(0.75, 0.75, 0.75)
	e.volumetric_fog_ambient_inject = 0.0
	e.volumetric_fog_length = 40.0
	return e
