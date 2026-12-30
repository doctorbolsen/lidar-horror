extends Node3D
## Contact sheets of the entity: every pose from the front, the side and three quarters,
## then the last two by lidar. One row to a pose.
## Run: godot --path . res://tests/sheet.tscn -- /output/folder [name of a pose, or part of one]

const TILE := Vector2i(400, 300)
const ROWS := 6 ## to a sheet
const BEAMS := 2600
const DARK := 1 << 10 ## the layer only the lidar pictures show

## Name, seconds to run for, metres per second, then what to set on the body.
const POSES := [
	["idle", 2.0, 0.0, {}],
	["crawl a", 2.0, 0.6, {}],
	["crawl b", 2.6, 0.6, {}],
	["crawl c", 3.2, 0.6, {}],
	["crawl fast a", 2.0, 2.5, {}],
	["crawl fast b", 2.2, 2.5, {}],
	["chase a", 2.0, 5.0, {"fury": 1.0}],
	["chase b", 2.15, 5.0, {"fury": 1.0}],
	["chase c", 2.3, 5.0, {"fury": 1.0}],
	["stalk a", 2.0, 0.7, {"creep": 1.0}],
	["stalk b", 2.7, 0.7, {"creep": 1.0}],
	["squeeze", 2.0, 1.2, {"squeeze": 1.0}],
	["leap hunch", 1.0, 0.0, {"leap": 0.4, "fury": 1.0}],
	["leap off", 1.0, 0.0, {"leap": 0.52, "fury": 1.0}],
	["leap fly", 1.0, 0.0, {"leap": 0.68, "fury": 1.0}],
	["leap land", 1.0, 0.0, {"leap": 0.95, "fury": 1.0}],
	["sniff", 2.0, 0.5, {"sniffs": true, "sniff": 1.0}],
	["drag", 2.0, 0.8, {"scrape": 1.0, "scrape_gap": 1.6}],
	["chew a", 2.0, 0.0, {"gnaws": true, "gnaw": 1.0}],
	["chew b", 3.4, 0.0, {"gnaws": true, "gnaw": 1.0}],
	["stun", 2.0, 0.0, {"stunned": true, "daze": 1.0}],
	["docile", 2.0, 0.0, {"frozen": true, "cold": 1.0}],
	["docile drags", 2.0, 0.5, {"frozen": true, "cold": 1.0}],
	["wall", 2.0, 1.0, {"climb": PI / 2, "wall_gap": 1.72}],
	["ceiling", 2.0, 1.0, {"climb": PI}],
	["hang", 2.0, 0.0, {"climb": PI, "hangs": true, "hang": 1.0}],
	["part up", 0.4, 0.0, {"up": 0.35, "wants_up": true}, true],
	["stand", 2.0, 0.0, {"up": 1.0, "wants_up": true}],
	["stand walk", 2.0, 1.2, {"up": 1.0, "wants_up": true}],
	["stand creep", 2.0, 0.6, {"up": 1.0, "wants_up": true, "creep": 1.0}],
	["stand fury a", 2.0, 0.0, {"up": 1.0, "wants_up": true, "fury": 1.0}],
	["stand fury b", 2.25, 4.0, {"up": 1.0, "wants_up": true, "fury": 1.0}],
	["kill grab", 0.0, 0.0, {"up": 1.0, "wants_up": true, "fury": 1.0, "kill": 0.1}],
	["kill drawn", 0.0, 0.0, {"up": 1.0, "wants_up": true, "fury": 1.0, "kill": 0.35}],
	["kill scream", 0.0, 0.0, {"up": 1.0, "wants_up": true, "fury": 1.0, "kill": 0.6}],
	["kill bite", 0.0, 0.0, {"up": 1.0, "wants_up": true, "fury": 1.0, "kill": 1.18}],
]

var views: Array[SubViewport] = []
var cams: Array[Camera3D] = []
var dots := MultiMesh.new()

func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0]
	var only := OS.get_cmdline_user_args()[1] if OS.get_cmdline_user_args().size() > 1 else ""
	seed(1)
	_studio()
	var sheet: Image
	var row := 0
	var done := 0
	for p: Array in POSES.filter(func(q: Array) -> bool: return only == "" or only in q[0]):
		var stand := StaticBody3D.new()
		stand.collision_layer = 4
		add_child(stand)
		var body := EntityBody.new()
		stand.add_child(body)
		body.setup(stand)
		_pose(body, p)
		_aim_cameras(body, p)
		body.fit_hulls()
		await get_tree().physics_frame
		await get_tree().physics_frame
		_scan()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if sheet == null:
			sheet = Image.create(TILE.x * 5, TILE.y * ROWS, false, Image.FORMAT_RGB8)
			row = 0
		for i in 5:
			var tile := views[i].get_texture().get_image()
			tile.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(tile, Rect2i(Vector2i.ZERO, TILE), Vector2i(i, row) * TILE)
		print("sheet %d row %d: %s" % [done, row, p[0]])
		stand.free()
		row += 1
		if row == ROWS:
			sheet.save_png(out.path_join("sheet%d.png" % done))
			done += 1
			sheet = null
	if sheet:
		sheet.crop(TILE.x * 5, TILE.y * row)
		sheet.save_png(out.path_join("sheet%d.png" % done))
	get_tree().quit()

## Run the body into a pose, holding the given values all the while.
static func _pose(body: EntityBody, p: Array) -> void:
	var sets: Dictionary = p[3]
	for k: String in sets:
		body.set(k, sets[k])
	for i in maxi(2, int(float(p[1]) * 60.0)):
		if p.size() < 5:
			for k: String in sets:
				body.set(k, sets[k])
		body.walk(float(p[2]) / 60.0, 1.0 / 60.0, float(sets.get("fury", 0.0)) > 0.5, float(sets.get("creep", 0.0)) > 0.5)

func _studio() -> void:
	var env := WorldEnvironment.new()
	env.environment = Looks.environment()
	env.environment.volumetric_fog_enabled = false
	env.environment.background_color = Color(0.03, 0.03, 0.035)
	add_child(env)
	for l: Array in [[Vector3(-2.4, 2.7, -2.5), 5.0, Color(1, 0.93, 0.85)], [Vector3(2.5, 1.2, -2.2), 1.8, Color(0.6, 0.75, 1)], [Vector3(1.5, 2.6, 2.5), 3.5, Color(0.8, 0.85, 1)]]:
		var o := OmniLight3D.new()
		o.position = l[0]
		o.light_energy = l[1]
		o.light_color = l[2]
		o.omni_range = 9
		o.shadow_enabled = true
		o.shadow_caster_mask = ~DARK
		add_child(o)
	Props.mesh(self, Vector3(0, -0.05, 0), Vector3(12, 0.1, 12), Looks.concrete(Color(0.3, 0.3, 0.3)))
	Props.mesh(self, Vector3(0, 3.02, 0), Vector3(12, 0.1, 12), Looks.concrete(Color(0.3, 0.3, 0.3)))
	for i in 5:
		var v := SubViewport.new()
		v.size = TILE
		v.msaa_3d = Viewport.MSAA_4X
		v.world_3d = get_world_3d()
		v.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		add_child(v)
		var c := Camera3D.new()
		c.fov = 38
		c.cull_mask = 0xFFFFF & ~DARK if i < 3 else DARK
		v.add_child(c)
		c.make_current()
		views.append(v)
		cams.append(c)
	var ball := SphereMesh.new()
	ball.radius = 0.011
	ball.height = 0.022
	ball.radial_segments = 6
	ball.rings = 2
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ball.material = mat
	dots.transform_format = MultiMesh.TRANSFORM_3D
	dots.mesh = ball
	dots.instance_count = BEAMS * 2
	var show := MultiMeshInstance3D.new()
	show.multimesh = dots
	show.layers = DARK
	show.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(show)

func _aim_cameras(body: EntityBody, p: Array) -> void:
	var up := body.up > 0.2
	var at := Vector3(0, 1.45 if up else 0.55, -0.1)
	var far := 4.9 if up else 4.0
	var high := 0.35
	if absf(body.climb) > 0.1:
		at = body.transform * Vector3(0, 0.55, -0.1)
		high = -0.3
	if body.leap > 0.45 and body.leap < 0.9:
		at.y = 1.3
	var spots := [Vector3(0.12, high * 0.6, -1), Vector3(1, high * 0.5, 0.0), Vector3(0.75, high, -0.75)]
	if body.climb > 0.5 and body.climb < 2.0: # seen from the middle of the hall
		spots = [Vector3(-0.35, high * 0.6, -1), Vector3(-1, 0.1, 0.0), Vector3(-0.75, high, -0.75)]
	for i in 5:
		cams[i].look_at_from_position(at + (spots[[0, 1, 2, 1, 2][i]] as Vector3).normalized() * far, at)

## What the lidar would show from where the side and the three-quarter cameras are.
func _scan() -> void:
	var space := get_world_3d().direct_space_state
	var n := 0
	for eye in 2:
		# Each camera only sees its own dots: they are a long way apart, so it hardly shows
		for i in BEAMS:
			var c := cams[3 + eye]
			var a := randf() * TAU
			var r := sqrt(randf()) * 0.42
			var way := (c.global_basis * Vector3(cos(a) * r, sin(a) * r * 0.8, -1.0)).normalized()
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(c.global_position, c.global_position + way * 12.0, 4))
			dots.set_instance_transform(n, Transform3D(Basis(), hit.position if hit else Vector3(0, -50, 0)))
			n += 1
