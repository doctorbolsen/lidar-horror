class_name Frost
extends Node3D
## What is left of the coolant bay once a vat has burst: the blast, the ice that
## creeps out from it, and gas that lies in the rooms around it until the run ends.
## Everyone works it out for themselves from the same map, so nothing here is random
## where it matters. What the cold does to your tools is in Player.

var game: Game
var fac: Facility
var at := Vector3.ZERO ## the vat that burst
var zone := {} ## cell -> cells from the bay, 0 in it
var clock := 0.0
var fogs: Array[FogMaterial] = [] ## one per step away from the bay
var ices: Array[Array] = [] ## the ice of each step
var clouds: Array[StaticBody3D] = [] ## what stops lidar beams, for the first moments
var flash := OmniLight3D.new()
var billow := FogVolume.new()
var view := ColorRect.new()
var creak_wait := 3.0
var chill := 0.0 ## how much of it is on your own eyes
var glare := 0.0

## Everything the gas reaches: the bay, and whole rooms or stretches of hall near it.
## `bay` is its place in Facility.rooms, or the first there is: a custom building can have
## several, and only one of them bursts.
static func reach(f: Facility, bay := -1) -> Dictionary:
	if bay < 0:
		bay = f.rooms.find_custom(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.COOLANT)
		if bay < 0:
			return {}
	var out := {}
	var edge: Array[Vector2i] = []
	for c in f.cells:
		if f.room_of[c] == bay:
			out[c] = 0
			edge.append(c)
	for far in range(1, Tuning.COLD_REACH + 1):
		var more: Array[Vector2i] = []
		for c in edge:
			for n in f.ways(c):
				if out.has(n) or n == f.exit_cell or f.is_catwalk(f.kind_at(n)):
					continue # over a pit it sinks away
				out[n] = far
				more.append(n)
				if f.kind_at(n) >= 0: # it fills a room, but goes no further from there
					more.pop_back()
					for m in f.cells:
						if f.room_of[m] == f.room_of[n]:
							out[m] = far
		edge = more
	return out

## The vats: whatever stands on the cell corners inside the bay.
static func vats(f: Facility) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for room in f.rooms:
		if room.kind != Facility.Kind.COOLANT:
			continue
		for n in f.get_children():
			if n is StaticBody3D:
				var o := Vector2(n.position.x, n.position.z) / Facility.CELL
				if absf(n.position.y) < 0.01 and o.is_equal_approx(o.round()) and Rect2(room.rect).grow(-0.5).has_point(o):
					out.append(n)
	return out

func _ready() -> void:
	zone = reach(fac, fac.room_of[fac.cell_of(at)])
	_wreck()
	_blast()
	for far in Tuning.COLD_REACH + 1:
		var mat := FogMaterial.new()
		mat.density = 0.0
		mat.albedo = Color(0.80, 0.93, 1.0)
		mat.height_falloff = 0.9
		mat.edge_fade = 0.35
		fogs.append(mat)
		ices.append([])
	_gas()
	_ice()
	var layer := CanvasLayer.new()
	layer.layer = 0 # over the picture, under fear, grain and the instruments
	add_child(layer)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/frost_view.gdshader")
	mat.set_shader_parameter("ice", load("res://textures/frost.png"))
	view.material = mat
	view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view.visible = false
	layer.add_child(view)
	view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## Has the gas got this far yet?
func here(p: Vector3) -> bool:
	if Crawlways.inside(p):
		return false # far below it
	var c := fac.cell_of(p)
	return zone.has(c) and clock > zone[c] * Tuning.COLD_SPREAD

func _process(dt: float) -> void:
	clock += dt
	flash.light_energy = 26.0 * exp(-clock * 5.5)
	flash.visible = clock < 1.5
	var out := smoothstep(0.0, 1.8, clock)
	billow.visible = clock < 9.0
	billow.size = Vector3(2.0, 2.0, 2.0).lerp(Vector3(15.0, 5.0, 15.0), 1.0 - pow(1.0 - out, 3.0))
	(billow.material as FogMaterial).density = 5.0 * exp(-clock * 0.55)
	for far in fogs.size(): # rolls in thick, and settles to a haze that stays
		var since := clock - far * Tuning.COLD_SPREAD
		var full := smoothstep(0.0, 2.0, since)
		fogs[far].density = full * (Tuning.COLD_HAZE + 2.2 * exp(-maxf(0.0, since - 2.0) / 9.0)) * (1.0 - 0.22 * far)
		var grown := smoothstep(0.3, 9.0, since)
		for d: Decal in ices[far]:
			d.albedo_mix = grown
			d.modulate.a = grown
			d.visible = grown > 0.0
	if clock > Tuning.COLD_BLIND and not clouds.is_empty():
		for c in clouds:
			c.queue_free()
		clouds.clear()
	creak_wait -= dt
	if creak_wait <= 0.0:
		creak_wait = randf_range(5.0, 13.0)
		var c: Vector2i = zone.keys().pick_random()
		Sfx.play_at("frost_creak%d" % randi_range(1, 3), self, fac.cell_pos(c) + Vector3.UP * 2.0, -8.0, 18.0, randf_range(0.8, 1.15))
	_see(dt)

## Ice at the edges of your sight and your breath in front of you, even in the dark.
func _see(dt: float) -> void:
	var on := game.state == Game.State.PLAY and game.player != null and game.kill_clock < 0.0
	var cold := on and here(game.player.cam.global_position)
	chill = move_toward(chill, 1.0 if cold else 0.0, dt * (0.4 if cold else 0.15))
	glare = move_toward(glare, 0.0, dt * 1.1)
	view.visible = on and (chill > 0.0 or glare > 0.0)
	if view.visible:
		var mat: ShaderMaterial = view.material
		mat.set_shader_parameter("cold", chill)
		mat.set_shader_parameter("flash", glare * glare)
		mat.set_shader_parameter("breath", fmod(clock, 3.4) / 3.4)
		mat.set_shader_parameter("wide", view.size.x / maxf(1.0, view.size.y))

# --- The blast ---

func _blast() -> void:
	flash.light_color = Color(0.80, 0.93, 1.0)
	flash.omni_range = 16.0
	flash.shadow_enabled = true
	flash.light_volumetric_fog_energy = 2.0
	add_child(flash)
	flash.position = at + Vector3.UP * 2.0
	var mat := FogMaterial.new()
	mat.albedo = Color(0.85, 0.95, 1.0)
	mat.edge_fade = 0.7
	billow.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	billow.material = mat
	add_child(billow)
	billow.position = at + Vector3.UP * 1.2
	var bits := CPUParticles3D.new() # ice and scraps of plate
	var chip := BoxMesh.new()
	chip.size = Vector3(0.05, 0.02, 0.07)
	chip.material = Looks.paint(Color(0.62, 0.74, 0.80), 0.25)
	bits.mesh = chip
	bits.amount = 90
	bits.one_shot = true
	bits.explosiveness = 0.95
	bits.lifetime = 1.6
	bits.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	bits.emission_sphere_radius = 0.6
	bits.direction = Vector3.UP
	bits.spread = 85.0
	bits.initial_velocity_min = 3.0
	bits.initial_velocity_max = 9.0
	bits.angular_velocity_min = -500.0
	bits.angular_velocity_max = 500.0
	bits.scale_amount_min = 0.4
	bits.scale_amount_max = 2.0
	bits.finished.connect(bits.queue_free)
	add_child(bits)
	bits.position = at + Vector3.UP * 1.1
	bits.emitting = true
	Sfx.play_at("coolant_blast", self, at + Vector3.UP, 12.0, 220.0)
	if game.player:
		var far := game.player.cam.global_position.distance_to(at)
		game.jolt = maxf(game.jolt, clampf(1.3 - far / 28.0, 0.12, 1.0)) # felt through the floor anywhere
		glare = 1.0 if far < 16.0 and _in_sight() else 0.0

func _in_sight() -> bool:
	if not game.player.crawling() and fac.kind_at(fac.cell_of(game.player.global_position)) == Facility.Kind.COOLANT:
		return true # it lights up the whole bay, machines in the way or not
	var q := PhysicsRayQueryParameters3D.create(game.player.cam.global_position, at + Vector3.UP * 2.6, 1)
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()

## The vat itself: torn open, with everything in it frozen where it ran.
func _wreck() -> void:
	for n in vats(fac):
		if n.position.is_equal_approx(at):
			n.free()
			break
	var dice := RandomNumberGenerator.new()
	dice.seed = hash(fac.cell_of(at)) # the same wreck for everyone
	var k := Kit.new()
	k.box(Vector3(0, 0.09, 0), Vector3(1.9, 0.18, 1.7), Heavy.concrete(), false, Basis(), 0.03)
	k.cyl(Vector3(0, 0.40, 0), 0.74, 0.46, Heavy.iron(), false, Basis(), 0.68, 24)
	for i in 11: # plates peeled back like a tin
		var a := i * TAU / 11 + dice.randf_range(-0.1, 0.1)
		var turn := Basis(Vector3.UP, a)
		var tall := dice.randf_range(0.35, 1.25)
		var lean := dice.randf_range(0.10, 0.55)
		var foot := turn * Vector3(0.66, 0.55, 0)
		var first := turn * Basis(Vector3.BACK, -lean)
		k.box(foot + first * Vector3(0, tall * 0.25, 0), Vector3(0.035, tall * 0.55, 0.37), Heavy.lagging(), false, first, 0.0)
		var next := foot + first * Vector3(0, tall * 0.5, 0)
		var more := turn * Basis(Vector3.BACK, -lean * 2.3)
		k.box(next + more * Vector3(0, tall * 0.24, 0), Vector3(0.03, tall * 0.5, 0.30), Heavy.steel(), false, more, 0.0)
		var tip := next + more * Vector3(0, tall * 0.48, 0)
		k.shard(tip + more * Vector3(0, 0, -0.15), tip + more * Vector3(0, dice.randf_range(0.1, 0.35), dice.randf_range(-0.1, 0.1)), tip + more * Vector3(0, 0, 0.15), Heavy.steel())
	var frozen := Looks.frost()
	for i in 6: # what was in it
		var a := dice.randf() * TAU
		var r := dice.randf_range(0.0, 0.42)
		k.ball(Vector3(cos(a) * r, dice.randf_range(0.45, 0.72), sin(a) * r), Vector3(0.34, dice.randf_range(0.22, 0.5), 0.34), frozen, 14)
	for i in 13: # spikes, blown outward
		var a := dice.randf() * TAU
		var out := dice.randf_range(0.5, 1.15)
		var turn := Basis(Vector3.UP, a) * Basis(Vector3.BACK, -dice.randf_range(0.2, 1.1))
		var long := dice.randf_range(0.25, 0.75)
		k.cyl(Vector3(cos(a) * out, 0.12, -sin(a) * out) + turn * Vector3(0, long / 2, 0), 0.075, long, frozen, false, turn, 0.004, 6)
	k.pipe(Vector3(0.2, 2.95, 0.1), Vector3(0.24, 2.35, 0.12), 0.09, Heavy.cold()) # the line it hung on
	k.solid_box(Vector3(0, 0.6, 0), Vector3(1.6, 1.2, 1.5))
	fac._put(k, at)
	if game.player and game.player.lidar: # what you scanned here is not there any more
		game.player.lidar.forget(AABB(at + Vector3(-1.3, 0.12, -1.3), Vector3(2.6, 2.5, 2.6)))

# --- What it leaves ---

func _box(middle: Vector3, size: Vector3, far: int) -> void:
	var v := FogVolume.new()
	v.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	v.size = size
	v.material = fogs[far]
	add_child(v)
	v.position = middle + Vector3.UP * size.y / 2

func _gas() -> void:
	var rooms := {}
	for c: Vector2i in zone:
		var i: int = fac.room_of[c]
		if i >= 0:
			rooms[i] = zone[c]
			continue
		_box(fac.cell_pos(c), Vector3(Facility.CELL + 0.6, 1.9, Facility.CELL + 0.6), zone[c])
	for i: int in rooms: # one cloud to a room is cheaper than one to a cell
		var r := Rect2(fac.rooms[i].rect)
		var middle := r.get_center() * Facility.CELL
		_box(Vector3(middle.x, 0, middle.y), Vector3(r.size.x * Facility.CELL - 0.6, 2.1, r.size.y * Facility.CELL - 0.6), rooms[i])
	for c: Vector2i in zone: # too thick to scan through at first, up to the waist
		if zone[c] > 1:
			continue
		var cloud := StaticBody3D.new()
		cloud.collision_layer = 8
		cloud.collision_mask = 0
		var shape := CollisionShape3D.new()
		var low := BoxShape3D.new()
		low.size = Vector3(Facility.CELL, 1.1, Facility.CELL)
		shape.shape = low
		cloud.add_child(shape)
		add_child(cloud)
		cloud.position = fac.cell_pos(c) + Vector3.UP * 0.55
		clouds.append(cloud)
	var heard: Array[Vector2i] = []
	for c: Vector2i in zone: # moaning along the floor, everywhere it lies
		if heard.all(func(o: Vector2i) -> bool: return (o - c).length() >= 3.0):
			heard.append(c)
			var wind := Sfx.loop_at("cold_wind", self, -9.0, 13.0)
			wind.position = fac.cell_pos(c) + Vector3.UP * 0.4
			wind.play(fmod(heard.size() * 2.3, 8.0))

func _ice() -> void:
	var whole: Texture2D = load("res://textures/frost.png")
	var ragged: Texture2D = load("res://textures/frost_edge.png")
	for c: Vector2i in zone:
		var far: int = zone[c]
		var last := far == Tuning.COLD_REACH
		var d := _sheet(whole if not last else ragged, far)
		d.size = Vector3(Facility.CELL, 3.0, Facility.CELL)
		d.position = fac.cell_pos(c) + Vector3.UP * 1.49 # floor, and the tops of things
		for way in fac.wall_dirs(c):
			d = _sheet(whole if not last else ragged, far)
			d.size = Vector3(Facility.CELL, 1.1, Facility.CELL if last else 3.2)
			var out := -Vector3(way.x, 0, way.y)
			d.basis = Basis(Vector3.UP.cross(out), out, Vector3.DOWN) # it looks along its own -Y
			d.position = fac.cell_pos(c) - out * (Facility.CELL / 2 - 0.5) + Vector3.UP * (0.4 if last else 1.45)

func _sheet(picture: Texture2D, far: int) -> Decal:
	var d := Decal.new()
	d.texture_albedo = picture
	d.texture_normal = load("res://textures/frost_normal.png")
	d.texture_orm = load("res://textures/frost_orm.png")
	d.normal_fade = 0.6
	d.upper_fade = 0.1
	d.lower_fade = 0.1
	d.modulate = Color(0.80, 0.90, 0.96, 0.0)
	d.distance_fade_enabled = true
	d.distance_fade_begin = 26.0
	d.distance_fade_length = 6.0
	d.cull_mask = 1 | Looks.FLOOR_LAYER
	d.visible = false
	add_child(d)
	ices[far].append(d)
	return d
