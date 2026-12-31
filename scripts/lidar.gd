class_name Lidar
extends Node3D
## Fires single beams in a cone. Every hit leaves a white sphere behind.

const GONE := -45.0 ## a lost dot is put down here, out of sight

var player: Player
var mm := MultiMesh.new()
var beam := MeshInstance3D.new()
var pos := PackedVector3Array()
var next := 0
var count := 0
var charge := 1.0
var heat := 0.0
var spread := 0.45
var glitching := false
var changes := 0 ## goes up whenever dots are lost
var _debt := 0.0
var _on_entity := 0 ## beams that hit it and have not been reported yet
var _crank_noise := 0.0
var _corrupt_in := 0.0
var _glitches: Array[Dictionary] = []

func _ready() -> void:
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color.WHITE
	mat.disable_fog = true # readings stay crisp in smoke and haze
	var ball := SphereMesh.new()
	ball.radius = 0.011
	ball.height = 0.022
	ball.radial_segments = 6
	ball.rings = 2
	ball.material = mat
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = ball
	mm.instance_count = Tuning.LIDAR_MAX_DOTS
	mm.visible_instance_count = 0
	pos.resize(Tuning.LIDAR_MAX_DOTS)
	var dots := MultiMeshInstance3D.new()
	dots.multimesh = mm
	dots.top_level = true
	dots.layers = Looks.DATA_LAYER
	dots.custom_aabb = AABB(Vector3(-10, -10, -10), Vector3(190, 20, 200))
	dots.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(dots)
	var bm := BoxMesh.new()
	bm.size = Vector3(0.006, 0.006, 1.0)
	var bmat := mat.duplicate() as StandardMaterial3D
	bmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bmat.albedo_color = Color(1, 1, 1, 0.5)
	bm.material = bmat
	beam.mesh = bm
	beam.top_level = true
	beam.visible = false
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)

func tick(dt: float, firing: bool, cranking: bool) -> void:
	beam.visible = false
	if firing and charge > 0.0:
		charge = maxf(0.0, charge - dt / Tuning.LIDAR_CHARGE_TIME)
		heat = minf(1.0, heat + dt / Tuning.LIDAR_HEAT_TIME)
		_debt += dt * Tuning.LIDAR_BEAMS_PER_SEC
		while _debt >= 1.0:
			_debt -= 1.0
			_fire()
		if _on_entity > 0 and Engine.get_physics_frames() % 6 == 0:
			player.game.report_scan(player.global_position, _on_entity)
			_on_entity = 0
		if Engine.get_physics_frames() % 5 == 0:
			Sfx.play("tick", -26.0, randf_range(0.9, 1.2))
	else:
		heat = maxf(0.0, heat - dt / Tuning.LIDAR_COOL_TIME)
	if cranking and charge < 1.0:
		charge = minf(1.0, charge + dt / Tuning.LIDAR_CRANK_TIME * player.slowed(Player.Tool.LIDAR))
		_crank_noise -= dt
		if _crank_noise <= 0.0:
			_crank_noise = 0.35
			Sfx.play("crank", -8.0, randf_range(0.95, 1.05))
			player.make_noise(Tuning.NOISE_CRANK)
			player.game.shared_sound("crank", player.global_position, -8.0, false)
	glitching = heat > Tuning.LIDAR_CORRUPT_HEAT and firing
	if glitching:
		_corrupt_in -= dt
		if _corrupt_in <= 0.0:
			_corrupt_in = randf_range(0.7, 1.4)
			corrupt(Tuning.LIDAR_CORRUPT_DOTS)
	_run_glitches(dt)

func _fire() -> void:
	var cam := player.cam
	var a := randf() * TAU
	var r := sqrt(randf()) * spread
	var dir := (cam.global_basis * Vector3(cos(a) * r, sin(a) * r, -1.0)).normalized()
	var from := cam.global_position
	var space := get_world_3d().direct_space_state
	# Walls, other survivors, and the entity.
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * Tuning.LIDAR_RANGE, 1 | 2 | 4 | 16, [player.get_rid()])
	var hit := space.intersect_ray(q)
	# Furniture is walked into by its rough shape, but scanned by its real one.
	while hit and hit.collider.has_meta("stand_in"):
		q.exclude = q.exclude + [hit.rid]
		hit = space.intersect_ray(q)
	var end: Vector3 = hit.position if hit else from + dir * Tuning.LIDAR_RANGE
	# Smoke stops the beam somewhere inside the cloud, hiding what is behind it.
	q.collision_mask = 8
	q.hit_from_inside = true
	var smoke := space.intersect_ray(q)
	if smoke:
		var depth := from.distance_to(smoke.position) + randf_range(0.3, 1.6)
		if depth < from.distance_to(end):
			end = from + dir * depth
			hit = smoke
	var it: bool = hit and hit.collider is Monster
	if it:
		_on_entity += 1
	# Water swallows the beam: a puddle shows up as a hole in the scanned floor.
	if hit and not player.game.facility.swallowed(end):
		add_dot(end)
		var solid: bool = hit.collider.collision_layer & 17 != 0
		player.game.log_dot(end, RunLog.ENTITY if it else (RunLog.WALL if solid else RunLog.OTHER))
	var muzzle := cam.global_position + cam.global_basis * Vector3(0.22, -0.2, -0.3)
	var len := muzzle.distance_to(end)
	if len > 0.1:
		beam.visible = true
		beam.look_at_from_position((muzzle + end) / 2, end, Vector3.RIGHT if absf(dir.y) > 0.99 else Vector3.UP)
		beam.scale = Vector3(1, 1, len)

## A burst of dots all at once, for the opening scene. Costs no charge.
func show_off(beams: int) -> void:
	var was := spread
	spread = 0.75
	for i in beams:
		_fire()
	spread = was

func add_dot(p: Vector3) -> void:
	pos[next] = p
	mm.set_instance_transform(next, Transform3D(Basis.IDENTITY, p))
	next = (next + 1) % Tuning.LIDAR_MAX_DOTS
	count = mini(count + 1, Tuning.LIDAR_MAX_DOTS)
	mm.visible_instance_count = count

## Swap everything on show for these dots: what a teammate has scanned.
func load_dots(from: PackedVector3Array) -> void:
	beam.visible = false
	_glitches.clear()
	next = 0
	count = 0
	mm.visible_instance_count = 0
	for p in from.slice(-Tuning.LIDAR_MAX_DOTS):
		add_dot(p)

## The dots that are still good, oldest first.
func kept() -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in count:
		var p := pos[_by_age(i)]
		if p.y > GONE:
			out.append(p)
	return out

## Which are not: one bit for each dot, oldest first.
func lost() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize((count + 7) >> 3)
	for i in count:
		if pos[_by_age(i)].y <= GONE:
			out[i >> 3] |= 1 << (i & 7)
	return out

func _by_age(i: int) -> int:
	return (next - count + i + Tuning.LIDAR_MAX_DOTS) % Tuning.LIDAR_MAX_DOTS

## Forget dots on something that has moved, such as a blast door.
func forget(box: AABB) -> void:
	changes += 1
	for i in count:
		if box.has_point(pos[i]):
			pos[i] = Vector3(0, -50, 0)
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos[i]))

## Forget dots on floor that has just flooded.
func wash_away() -> void:
	changes += 1
	for i in count:
		if pos[i].y > -1.0 and player.game.facility.swallowed(pos[i]):
			pos[i] = Vector3(0, -50, 0)
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos[i]))

## Scramble a run of dots, then lose them for good.
func corrupt(amount: int) -> void:
	if count == 0:
		return
	var n := mini(amount, count)
	_glitches.append({"start": randi() % (count - n + 1), "n": n, "left": 1.2})
	if player.has_lidar():
		Sfx.play("glitch", -12.0, randf_range(0.8, 1.2))

func _run_glitches(dt: float) -> void:
	for g in _glitches:
		g.left -= dt
		changes += 1 if g.left <= 0.0 else 0
		for i in range(g.start, g.start + g.n):
			if g.left <= 0.0:
				pos[i] = Vector3(0, -50, 0)
				mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos[i]))
			elif randf() < 0.3:
				var jitter := Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.35
				mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos[i] + jitter))
	_glitches = _glitches.filter(func(g: Dictionary) -> bool: return g.left > 0.0)
