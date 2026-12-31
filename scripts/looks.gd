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

## Heavy steel under a thin coat of paint, or none (`bare`). It may move about.
static func metal(paint: Color, stripes_below := -100.0, bare := 0.35) -> ShaderMaterial:
	var m := _shader("grit")
	m.set_shader_parameter("noise_tex", noise())
	m.set_shader_parameter("paint", paint)
	m.set_shader_parameter("rough", 0.5)
	m.set_shader_parameter("bare", bare)
	m.set_shader_parameter("stripes_below", stripes_below)
	return m

static var _paints := {}

## Paint, plastic, steel, glass... One material per look, shared by all. It is
## worn and dirty, except for what is wet or see-through (below 0.2 rough) and what
## has no surface to speak of (above 0.9). Wood and card (from 0.8) only get dirty.
## `held` is for things that move: the wear stays put on them.
static func paint(color: Color, rough := 0.45, metal_share := 0.0, held := false) -> Material:
	var key := [color, rough, metal_share, held]
	if not _paints.has(key):
		if color.a >= 1.0 and rough >= 0.2 and rough <= 0.9:
			var g := metal(color, -100.0, 1.0 if metal_share > 0.5 else 0.0)
			g.set_shader_parameter("rough", rough)
			g.set_shader_parameter("still", 0.0 if held else 1.0)
			var plastic := color.get_luminance() < 0.08 and metal_share < 0.5 # black things are rubber, not steel
			g.set_shader_parameter("wear", 0.0 if rough >= 0.8 else (0.45 if plastic else 1.0))
			_paints[key] = g
			return g
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic = metal_share
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_paints[key] = m
	return _paints[key]

## A screen with the power off.
static func dead_glass() -> Material:
	return paint(Color(0.006, 0.008, 0.009), 0.08)

## Something that shows in the dark: lamps, dials, screens.
static func glow(color: Color) -> StandardMaterial3D:
	var key := ["glow", color]
	if not _paints.has(key):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = color
		_paints[key] = m
	return _paints[key]

static func crt(ink: Color, number: float, alarm := 0.0) -> ShaderMaterial:
	var key := ["crt", ink, number, alarm]
	if not _paints.has(key):
		var m := _shader("crt")
		m.set_shader_parameter("ink", ink)
		m.set_shader_parameter("seed", number)
		m.set_shader_parameter("alarm", alarm)
		m.set_shader_parameter("pack", Vector2.ONE)
		_paints[key] = m
	return _paints[key]

static func panels(tint := Color(0.70, 0.73, 0.74), band := Color(0.05, 0.27, 0.34)) -> ShaderMaterial:
	var m := _shader("panel")
	m.set_shader_parameter("noise_tex", noise())
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("band", band)
	return m

static func tiles() -> ShaderMaterial:
	var m := _shader("tiles")
	m.set_shader_parameter("noise_tex", noise())
	return m

static func displaced(settings: Dictionary) -> ShaderMaterial:
	var m := _shader("displaced")
	m.set_shader_parameter("noise_tex", noise())
	for k: String in settings:
		m.set_shader_parameter(k, settings[k])
	return m

static func is_displaced(m: Material) -> bool:
	return m is ShaderMaterial and (m as ShaderMaterial).shader.resource_path.ends_with("displaced.gdshader")

static var _heights: Array[PackedByteArray] = []

## Where displaced.gdshader really puts these points (all facing the same way if
## there is one normal), so that the lidar can hit what you see.
static func pushed(m: ShaderMaterial, points: PackedVector3Array, normals: PackedVector3Array) -> PackedVector3Array:
	if _heights.is_empty():
		noise()
		var full: Image = (_noise.noise as FastNoiseLite).get_seamless_image(512, 512)
		full.generate_mipmaps()
		for level: int in [2, 1]: # as blurred as the shader reads them
			var wide := 512 >> level
			var at := full.get_mipmap_offset(level)
			var map := Image.create_from_data(wide, wide, false, Image.FORMAT_L8, full.get_data().slice(at, at + wide * wide))
			map.resize(512, 512, Image.INTERPOLATE_BILINEAR)
			_heights.append(map.get_data())
	var big_map := _heights[0]
	var fine_map := _heights[1]
	var amount: float = m.get_shader_parameter("amount")
	var by: float = float(m.get_shader_parameter("scale")) * 512.0
	var set_quilt: Variant = m.get_shader_parameter("quilt")
	var quilt: float = set_quilt if set_quilt != null else 0.0
	var ice: bool = m.get_shader_parameter("ice") != null
	var out := points.duplicate()
	for i in points.size():
		var w := points[i]
		var n := normals[i] if normals.size() > 1 else normals[0]
		var ax := absf(n.x)
		var ay := absf(n.y)
		var az := absf(n.z)
		var x := w.x
		var y := w.y
		if ay > ax and ay > az:
			y = w.z
		elif ax > az:
			x = w.z
		var u := x * by
		var v := y * by
		var big := big_map[(floori(u) & 511) + ((floori(v) & 511) << 9)] / 255.0
		var fine := fine_map[(floori(u * 3.1 + 204.8) & 511) + ((floori(v * 3.1 + 204.8) & 511) << 9)] / 255.0
		var h := (big - 0.5) * 1.4 + (fine - 0.5) * 0.5
		if ice:
			h = absf(h) * 1.6
		h *= amount
		if quilt > 0.0:
			h += quilt * pow(absf(sin(x * TAU) * sin(y * TAU)), 0.35)
		out[i] = w + n * h
	return out

## An ice crust, for anything holding liquid nitrogen.
static func frost() -> ShaderMaterial:
	if not _paints.has("frost"):
		_paints["frost"] = displaced({"tint": Color(0.86, 0.94, 0.98), "deep": Color(0.62, 0.74, 0.80), "amount": 0.05, "scale": 0.9, "ice": 1.0, "shine": 0.5})
	return _paints["frost"]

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
	e.volumetric_fog_sky_affect = 0.0
	# Used instead of the haze when that is off: it takes away as much with distance
	e.fog_light_color = Color.BLACK
	e.fog_density = e.volumetric_fog_density
	e.fog_sky_affect = 0.0
	e.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED # the night sky must not shine indoors
	return e
