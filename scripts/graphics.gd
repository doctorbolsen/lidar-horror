class_name Graphics
extends Node
## How much work the graphics card is given. The choices are in Settings.gfx; this puts
## them into effect, at once, whatever is on the screen. A child of the game.
##
## It also leaves out what cannot be seen anyway, whatever was chosen: shading where no
## lamp is lit, soft edges on shadows too far off to tell, and the entity's shadow when
## it is behind walls. (A lamp near anything that moves draws its shadows anew each time.)

const HIGH := {"scale": 1.0, "soft": true, "haze": true, "shading": true, "mirrors": true}
const NAMES: Array[String] = ["LOW", "MEDIUM", "HIGH"]
const PRESETS: Array[Dictionary] = [
	{"scale": 0.65, "soft": false, "haze": false, "shading": false, "mirrors": false},
	{"scale": 0.85, "soft": false, "haze": true, "shading": true, "mirrors": false},
	HIGH,
]
const LEAST := 0.5 ## the smallest part of the window's resolution
const SOFT_NEAR := 8.0 ## metres to a lamp whose shadows have edges as soft as they get,
const SOFT_FAR := 12.0 ## and to one where they are sharp, which costs far less
const LOOK := 0.1 ## seconds between looks at whether any lamp is lit
const SMALL := 4.0 ## a lamp that reaches no further than this is a small one
const REACH := 45.0 ## metres beyond its range that a lamp still counts

var game: Game
var lamps: Array[Light3D] = [] ## every lamp there is
var lit := true ## one of them is on
var _wait := 0.0
var _whose: Monster
var _parts: Array = []
var _casts := true

## Which preset this is, or -1.
static func preset(g: Dictionary) -> int:
	return PRESETS.find_custom(func(p: Dictionary) -> bool:
		return p.keys().all(func(id: String) -> bool: return is_equal_approx(p[id], g[id]) if id == "scale" else p[id] == g[id]))

## What to begin with on this computer, before anybody has chosen.
static func suggested() -> Dictionary:
	var weak := RenderingServer.get_video_adapter_type() in [RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU, RenderingDevice.DEVICE_TYPE_CPU]
	return PRESETS[0 if weak else 2].duplicate()

## Only what belongs there, and only values that make sense.
static func checked(g: Dictionary) -> Dictionary:
	var out := HIGH.duplicate()
	for id: String in HIGH:
		var v: Variant = g.get(id)
		if id == "scale" and (v is float or v is int):
			out[id] = clampf(v, LEAST, 1.0)
		elif id != "scale" and v is bool:
			out[id] = v
	return out

func _ready() -> void:
	process_priority = 101 # after Sight has put out what is not in view
	var all := get_viewport()
	# As many equal places as there can be. By default a few are bigger, and the lamps
	# take them from each other in turn: then their shadows are drawn anew every frame.
	for i in 4:
		all.set_positional_shadow_atlas_quadrant_subdiv(i, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_16)
	for l: Light3D in game.find_children("*", "Light3D", true, false):
		_found(l)
	get_tree().node_added.connect(_found)
	Settings.changed.connect(apply)
	apply()

func _exit_tree() -> void:
	get_tree().node_added.disconnect(_found)
	Settings.changed.disconnect(apply)

func _found(n: Node) -> void:
	if n is Light3D and not n in lamps:
		lamps.append(n)

func apply() -> void:
	var g := Settings.gfx
	var all := get_viewport()
	all.scaling_3d_scale = g.scale
	all.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if g.scale >= 0.999 else Viewport.SCALING_3D_MODE_FSR
	var env := game.look_env
	env.volumetric_fog_enabled = g.haze and not game.bright
	# Without the haze things still fade with distance as they do in it
	env.fog_enabled = not g.haze and not game.bright
	_shade()
	soften()

func _shade() -> void:
	var want: bool = Settings.gfx.shading and lit
	if game.look_env.ssao_enabled != want:
		game.look_env.ssao_enabled = want

func _process(dt: float) -> void:
	_wait -= dt
	if _wait > 0.0:
		return
	_wait = LOOK
	lamps = lamps.filter(func(l: Variant) -> bool: return is_instance_valid(l))
	var eye := get_viewport().get_camera_3d()
	var from := eye.global_position if eye else Vector3.ZERO
	lit = game.bright or lamps.any(func(l: Light3D) -> bool: return _shines(l, from))
	_shade()
	soften()
	_entity()

## Its shadow is only there while it could be seen.
func _entity() -> void:
	if game.monster == null or not game.monster.is_inside_tree() or game.facility == null:
		return
	if game.monster != _whose:
		_whose = game.monster
		_parts = _whose.find_children("*", "GeometryInstance3D", true, false).filter(func(m: GeometryInstance3D) -> bool: return m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON)
		_casts = true
	var want := game.facility.sight.shadow_seen(_whose.global_position)
	if want != _casts:
		_casts = want
		for m: Variant in _parts:
			if is_instance_valid(m):
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if want else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _shines(l: Light3D, from: Vector3) -> bool:
	if not l.is_inside_tree() or not l.is_visible_in_tree() or l.light_energy <= 0.001:
		return false
	if l is DirectionalLight3D:
		return true
	var far: float = l.get_param(Light3D.PARAM_RANGE)
	if far > SMALL:
		return l.global_position.distance_to(from) < far + REACH
	# A little one matters only close by, and not behind a wall
	return l.global_position.distance_to(from) < far * 5.0 and (game.facility == null or game.facility.sight.everything or game.facility.sight.seen.has(Sight._id(game.facility.cell_of(l.global_position))))

## How soft the edges of each lamp's shadows are.
func soften() -> void:
	var eye := get_viewport().get_camera_3d()
	if eye == null:
		return
	for l in lamps:
		if not is_instance_valid(l) or not l.is_inside_tree() or not l.has_meta("soft"):
			continue
		var full: float = l.get_meta("soft")
		var want := 0.0
		if Settings.gfx.soft:
			want = snappedf(full * smoothstep(SOFT_FAR, SOFT_NEAR, l.global_position.distance_to(eye.global_position)), 0.005)
		if l.light_size != want:
			l.light_size = want

## Use this instead of light_size.
static func soft(l: Light3D, size: float) -> void:
	l.set_meta("soft", size)
	l.light_size = size if Settings.gfx.soft else 0.0
