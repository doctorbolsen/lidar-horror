class_name Facility
extends Node3D
## Generates the building, answers path questions, and places everything in it.
##
## Layout: winding hallways with rooms attached through doorways. The outline is
## different every time. Everything here must come from the seeded global random
## generator, in a fixed order, so every co-op player builds the same map.

const GW := 26
const GH := 24
const CELL := 4.0
const WALL_H := 3.0
const WALL_T := 0.3
const DOOR_W := 2.0
const DOOR_H := 2.65
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

enum Kind { SECURITY, STORAGE, SERVERS, LAB, PLANT }

class Room:
	var rect: Rect2i
	var kind: Kind

var cells: Array[Vector2i] = []
var room_of := {} ## cell -> index into rooms, or -1 for a hallway
var rooms: Array[Room] = []
var edges := {} ## connected neighbours; true when they join through a doorway
var astar := AStar2D.new()
var exit_cell := Vector2i(GW / 2, GH - 1)
var taken := {}
var panels: Array[Panel3D] = []
var speakers: Array[Speaker] = []
var boards: Array[SecurityBoard] = []
var batteries: Array[Battery] = []
var puddles: Array[Vector3] = [] ## x, z, radius
var door: Node3D
var wall_mat: StandardMaterial3D
var prop_mat: StandardMaterial3D
var red_lights: Array[OmniLight3D] = []
var lights_on := false
var alarm := false

func build() -> void:
	while not _layout():
		pass
	_build_astar()
	_build_geometry()
	_populate()
	_furnish()
	_place_red_lights()

# --- Queries ---

func cell_pos(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, 0, (c.y + 0.5) * CELL)

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori(p.x / CELL), 0, GW - 1), clampi(floori(p.z / CELL), 0, GH - 1))

func cid(c: Vector2i) -> int:
	return c.y * GW + c.x

func is_open(a: Vector2i, b: Vector2i) -> bool:
	return edges.has(_edge(a, b))

func is_door(a: Vector2i, b: Vector2i) -> bool:
	return edges.get(_edge(a, b), false)

func path_cells(from: Vector3, to: Vector3) -> PackedVector2Array:
	var a := cid(cell_of(from))
	var b := cid(cell_of(to))
	if not astar.has_point(a) or not astar.has_point(b):
		return PackedVector2Array()
	return astar.get_point_path(a, b)

func path_distance(from: Vector3, to: Vector3) -> float:
	return maxf(0.0, path_cells(from, to).size() - 1) * CELL

func random_cell() -> Vector2i:
	return cells.pick_random()

func random_cell_near(c: Vector2i, r: int) -> Vector2i:
	var near := cells.filter(func(o: Vector2i) -> bool: return absi(o.x - c.x) <= r and absi(o.y - c.y) <= r)
	return near.pick_random() if not near.is_empty() else random_cell()

func in_office(p: Vector3) -> bool:
	var i: int = room_of.get(cell_of(p), -1)
	return i >= 0 and rooms[i].kind == Kind.SECURITY

func in_puddle(p: Vector3) -> bool:
	for d in puddles:
		if Vector2(p.x - d.x, p.z - d.y).length() < d.z:
			return true
	return false

## Smallest rectangle, in cells, that holds the whole building.
func bounds() -> Rect2i:
	var r := Rect2i(cells[0], Vector2i.ONE)
	for c in cells:
		r = r.merge(Rect2i(c, Vector2i.ONE))
	return r

# --- Layout ---

func _edge(a: Vector2i, b: Vector2i) -> int:
	return mini(cid(a), cid(b)) * 10000 + maxi(cid(a), cid(b))

func _add_cell(c: Vector2i, room: int) -> void:
	cells.append(c)
	room_of[c] = room

func _layout() -> bool:
	cells.clear()
	room_of.clear()
	rooms.clear()
	edges.clear()
	# Random limits, so buildings come out long, squat, lopsided...
	var area := Rect2i(randi_range(0, 6), randi_range(0, 7), 0, 0)
	area.end = Vector2i(GW - randi_range(0, 6), GH - 2)
	_add_cell(exit_cell, -1)
	var head := exit_cell
	for i in randi_range(4, 7):
		_add_cell(head + Vector2i.UP, -1)
		edges[_edge(head, head + Vector2i.UP)] = false
		head += Vector2i.UP
	var goal := randi_range(55, 75)
	for i in 900:
		if cells.size() >= goal:
			break
		_run_hall(cells.pick_random(), DIRS.pick_random(), randi_range(4, 9), area)
	if cells.size() < 45:
		return false
	for i in 3:
		if not _add_room(Kind.SECURITY, Vector2i(2, 2) if randf() < 0.5 else Vector2i(3, 2)):
			return false
	for i in randi_range(12, 17):
		_add_room([Kind.STORAGE, Kind.SERVERS, Kind.LAB, Kind.PLANT].pick_random(), Vector2i(randi_range(1, 4), randi_range(2, 4)))
	if rooms.size() < 10:
		return false
	# Second doors, so most rooms are not dead ends.
	for i in rooms.size():
		if randf() < (0.5 if rooms[i].kind == Kind.SECURITY else 0.8):
			_extra_door(i)
	return true

func _run_hall(from: Vector2i, d: Vector2i, length: int, area: Rect2i) -> void:
	if from.y > GH - 4:
		return # keep the entrance hall clear
	var run: Array[Vector2i] = []
	var side := Vector2i(d.y, d.x)
	var c := from
	var joined := false
	for i in length:
		var n := c + d
		if not area.has_point(n):
			break
		if room_of.has(n):
			run.append(n)
			joined = true
			break
		if room_of.has(n + side) or room_of.has(n - side):
			break # would run flush against another hall
		run.append(n)
		c = n
	if run.size() < (2 if joined else 3):
		return
	var last := from
	for n in run:
		if not room_of.has(n):
			_add_cell(n, -1)
		edges[_edge(last, n)] = false
		last = n

func _add_room(kind: Kind, room_size: Vector2i) -> bool:
	for attempt in 150:
		var base: Vector2i = cells.pick_random()
		var d: Vector2i = DIRS.pick_random()
		var n := base + d
		if base.y > GH - 4 or room_of.has(n):
			continue
		var host: int = room_of[base]
		if host >= 0 and (kind == Kind.SECURITY or rooms[host].kind == Kind.SECURITY):
			continue # offices open onto hallways only
		var o := n
		if d.x != 0:
			o.y -= randi() % room_size.y
			if d.x < 0:
				o.x -= room_size.x - 1
		else:
			o.x -= randi() % room_size.x
			if d.y < 0:
				o.y -= room_size.y - 1
		var rect := Rect2i(o, room_size)
		if not Rect2i(0, 0, GW, GH - 1).encloses(rect):
			continue
		var fits := true
		for x in room_size.x:
			for y in room_size.y:
				if room_of.has(o + Vector2i(x, y)):
					fits = false
		if fits and kind == Kind.SECURITY:
			for r in rooms: # spread the offices out, giving way if space is short
				if Vector2(r.rect.get_center()).distance_to(rect.get_center()) < 9.0 - attempt * 0.05:
					fits = false
		if not fits:
			continue
		var room := Room.new()
		room.rect = rect
		room.kind = kind
		rooms.append(room)
		for x in room_size.x:
			for y in room_size.y:
				var c := o + Vector2i(x, y)
				_add_cell(c, rooms.size() - 1)
				if x > 0:
					edges[_edge(c, c + Vector2i.LEFT)] = false
				if y > 0:
					edges[_edge(c, c + Vector2i.UP)] = false
		edges[_edge(base, n)] = true
		return true
	return false

func _extra_door(index: int) -> void:
	var options: Array[Array] = []
	for c in cells:
		if room_of[c] != index:
			continue
		for d in DIRS:
			var n := c + d
			if not room_of.has(n) or room_of[n] == index or is_open(c, n) or n.y > GH - 4:
				continue
			var other: int = room_of[n]
			if other >= 0 and Kind.SECURITY in [rooms[index].kind, rooms[other].kind]:
				continue
			options.append([c, n])
	if not options.is_empty():
		var pick: Array = options.pick_random()
		edges[_edge(pick[0], pick[1])] = true

func _build_astar() -> void:
	for c in cells:
		astar.add_point(cid(c), Vector2(c))
	for c in cells:
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			if room_of.has(c + d) and is_open(c, c + d):
				astar.connect_points(cid(c), cid(c + d))

# --- Geometry ---

func _build_geometry() -> void:
	wall_mat = StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.42, 0.42, 0.45)
	wall_mat.roughness = 0.85
	prop_mat = StandardMaterial3D.new()
	prop_mat.albedo_color = Color(0.3, 0.31, 0.33)
	var body := StaticBody3D.new()
	add_child(body)
	var slab := Vector3(GW * CELL, 0.2, GH * CELL + 8)
	add_box(body, Vector3(slab.x / 2, -0.1, slab.z / 2), slab)
	add_box(body, Vector3(slab.x / 2, WALL_H + 0.1, slab.z / 2), slab)
	for c in cells:
		for d in DIRS:
			var n := c + d
			if room_of.has(n) and (d == Vector2i.LEFT or d == Vector2i.UP):
				continue # shared edges are built once
			if c == exit_cell and d == Vector2i.DOWN:
				continue
			if not room_of.has(n) or not is_open(c, n):
				_wall(body, c, d, 0.0, CELL + WALL_T, 0.0, WALL_H)
			elif is_door(c, n):
				var jamb := (CELL + WALL_T - DOOR_W) / 2
				_wall(body, c, d, -(DOOR_W + jamb) / 2, jamb, 0.0, WALL_H)
				_wall(body, c, d, (DOOR_W + jamb) / 2, jamb, 0.0, WALL_H)
				_wall(body, c, d, 0.0, DOOR_W, DOOR_H, WALL_H - DOOR_H)
	# Exit tunnel behind the door.
	var e := cell_pos(exit_cell) + Vector3(0, WALL_H / 2, CELL / 2)
	for side: float in [-1.0, 1.0]:
		add_box(body, e + Vector3(side * CELL / 2, 0, 3), Vector3(WALL_T, WALL_H, 6))
	add_box(body, e + Vector3(0, 0, 6), Vector3(CELL, WALL_H, WALL_T))
	var door_body := AnimatableBody3D.new()
	door_body.sync_to_physics = false
	add_child(door_body)
	door_body.position = e
	add_box(door_body, Vector3.ZERO, Vector3(CELL, WALL_H, 0.25))
	for i in 3: # ribs, so the door reads as a door in a scan
		add_box(door_body, Vector3(0, -0.9 + i * 0.9, -0.2), Vector3(CELL - 0.6, 0.15, 0.2))
	door = door_body

## A stretch of wall on side `d` of a cell, shifted `along` the wall.
func _wall(body: Node3D, c: Vector2i, d: Vector2i, along: float, length: float, bottom: float, height: float) -> void:
	var out := Vector3(d.x, 0, d.y)
	var line := Vector3(absi(d.y), 0, absi(d.x))
	var p := cell_pos(c) + out * CELL / 2 + line * along + Vector3.UP * (bottom + height / 2)
	add_box(body, p, line * length + out.abs() * WALL_T + Vector3.UP * height)

func add_box(body: Node3D, pos: Vector3, box_size: Vector3) -> void:
	Props.box(body, pos, box_size, wall_mat)

# --- Contents ---

func wall_dirs(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in DIRS:
		if c == exit_cell and d == Vector2i.DOWN:
			continue
		if not room_of.has(c + d) or not is_open(c, c + d):
			out.append(d)
	return out

## Pick a free cell with a wall, at least `spacing` cells from those in `avoid`
## (relaxed bit by bit if the building is too cramped).
func _pick_cell(avoid: Array[Vector2i], spacing: float) -> Vector2i:
	while spacing > -1.0:
		for i in 60:
			var c := random_cell()
			if taken.has(c) or c == exit_cell or wall_dirs(c).is_empty() or in_office(cell_pos(c)):
				continue
			var ok := true
			for a in avoid:
				if Vector2(a).distance_to(Vector2(c)) < spacing:
					ok = false
					break
			if ok:
				taken[c] = true
				return c
		spacing -= 0.5
	return cells[1]

## Fix a node to a wall of the cell, facing into the room.
func _mount(node: Node3D, c: Vector2i, height: float, side := 0.0, wall := -1) -> void:
	var walls := wall_dirs(c)
	var d: Vector2i = walls[maxi(wall, 0)] if not walls.is_empty() else Vector2i.UP
	var out := Vector3(d.x, 0, d.y)
	add_child(node)
	node.position = cell_pos(c) + out * (CELL / 2 - WALL_T / 2 - 0.12) + Vector3.UP * height + out.cross(Vector3.UP) * side
	node.rotation.y = atan2(-out.x, -out.z)

func _add_speaker(c: Vector2i, near_panel: bool) -> void:
	var s := Speaker.new()
	s.near_panel = near_panel
	_mount(s, c, 2.4, 0.9)
	speakers.append(s)

func _populate() -> void:
	var avoid: Array[Vector2i] = [exit_cell]
	for i in randi_range(Tuning.PANELS_MIN, Tuning.PANELS_MAX):
		var c := _pick_cell(avoid, 6.0)
		avoid.append(c)
		var panel := Panel3D.new()
		panel.index = i
		_mount(panel, c, 1.3, -0.5)
		panels.append(panel)
		# Every panel has a speaker beside it, so luring is always possible.
		_add_speaker(c, true)
	for i in 3:
		_add_speaker(_pick_cell(avoid, 3.0), false)
	speakers.shuffle()
	for i in speakers.size():
		speakers[i].index = i
		speakers[i].label = "SPK-%02d" % (i + 1)
	for i in 3:
		_security_office(rooms[i], i)
	var spots: Array[Vector2i] = [exit_cell]
	for i in Tuning.MACHINES:
		var c := _pick_cell(spots, 5.0)
		spots.append(c)
		_mount(Machine.new(), c, 0.0)
	spots = [exit_cell]
	for i in Tuning.BATTERIES:
		var c := _pick_cell(spots, 3.0)
		spots.append(c)
		var b := Battery.new()
		b.index = i
		_mount(b, c, 0.12)
		batteries.append(b)

## A lit room with a control desk, lockers, and the speaker board on the wall.
func _security_office(room: Room, index: int) -> void:
	var spots: Array[Vector2i] = []
	for x in room.rect.size.x:
		for y in room.rect.size.y:
			var c := room.rect.position + Vector2i(x, y)
			taken[c] = true
			if not wall_dirs(c).is_empty():
				spots.append(c)
	spots.shuffle()
	var board := SecurityBoard.new()
	_mount(board, spots[0], 1.4)
	for s in speakers.size():
		if s % 3 == index:
			board.speakers.append(speakers[s])
	boards.append(board)
	for i in range(1, spots.size()):
		_prop(spots[i], [[Vector3(-0.5, 0.95, 0.15), Vector3(0.5, 1.9, 0.5)], [Vector3(0.05, 0.95, 0.15), Vector3(0.5, 1.9, 0.5)]])
	var center := _corner_pos(room.rect.position + Vector2i.ONE)
	_desk(center)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(0.75, 0.85, 1.0)
	lamp.light_energy = 0.7
	lamp.omni_range = 6.5
	lamp.shadow_enabled = true
	add_child(lamp)
	lamp.position = center + Vector3.UP * 2.6

## The point where four cells meet. Nothing walks through it, so furniture and
## pillars there never block a route.
func _corner_pos(c: Vector2i) -> Vector3:
	return Vector3(c.x * CELL, 0, c.y * CELL)

func _desk(p: Vector3) -> void:
	var b := StaticBody3D.new()
	add_child(b)
	b.position = p
	Props.box(b, Vector3(0, 0.72, 0), Vector3(1.7, 0.08, 0.8), prop_mat)
	for x: float in [-0.75, 0.75]:
		Props.box(b, Vector3(x, 0.34, 0), Vector3(0.08, 0.68, 0.7), prop_mat)
	Props.box(b, Vector3(0.2, 1.0, 0), Vector3(0.6, 0.4, 0.08), prop_mat)

## Boxes ([position, size] pairs) standing against a wall of the cell.
func _prop(c: Vector2i, boxes: Array) -> void:
	var b := StaticBody3D.new()
	_mount(b, c, 0.0, 0.0, randi() % wall_dirs(c).size())
	for box: Array in boxes:
		Props.box(b, box[0], box[1], prop_mat)

func _furnish() -> void:
	for room in rooms:
		if room.kind == Kind.SECURITY:
			continue
		for x in room.rect.size.x:
			for y in room.rect.size.y:
				var c := room.rect.position + Vector2i(x, y)
				if x > 0 and y > 0 and randf() < 0.55:
					if room.kind == Kind.LAB:
						_desk(_corner_pos(c))
					else:
						var pillar := StaticBody3D.new()
						add_child(pillar)
						pillar.position = _corner_pos(c)
						Props.box(pillar, Vector3(0, WALL_H / 2, 0), Vector3(0.6, WALL_H, 0.6), wall_mat)
				if taken.has(c) or wall_dirs(c).is_empty() or randf() < 0.3:
					continue
				match room.kind:
					Kind.STORAGE: # stacked crates
						_prop(c, [[Vector3(-0.4, 0.4, 0.3), Vector3(0.8, 0.8, 0.8)], [Vector3(0.5, 0.3, 0.2), Vector3(0.6, 0.6, 0.6)], [Vector3(-0.35, 1.05, 0.25), Vector3(0.5, 0.5, 0.5)]])
					Kind.SERVERS: # racks
						_prop(c, [[Vector3(-0.75, 1.05, 0.25), Vector3(0.65, 2.1, 0.7)], [Vector3(0, 1.05, 0.25), Vector3(0.65, 2.1, 0.7)], [Vector3(0.75, 1.05, 0.25), Vector3(0.65, 2.1, 0.7)]])
					Kind.LAB: # bench with a shelf over it
						_prop(c, [[Vector3(0, 0.45, 0.2), Vector3(2.4, 0.9, 0.6)], [Vector3(0, 1.8, 0.05), Vector3(2.4, 0.06, 0.35)]])
					Kind.PLANT: # tank and pipes
						_prop(c, [[Vector3(-0.3, 0.8, 0.35), Vector3(0.9, 1.6, 0.9)], [Vector3(0.6, 1.5, 0.05), Vector3(0.14, 3.0, 0.14)], [Vector3(0.9, 1.5, 0.05), Vector3(0.14, 3.0, 0.14)]])

# --- Lights and lockdown ---

func _place_red_lights() -> void:
	for c in cells:
		if (c.x % 2 == 0 and c.y % 2 == 0) or c == exit_cell:
			_red_light(cell_pos(c) + Vector3.UP * 2.5)
	_red_light(cell_pos(exit_cell) + Vector3(0, 2.5, CELL))

func _red_light(p: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.08, 0.04)
	l.omni_range = 9.0
	l.light_energy = 1.2
	l.visible = false
	add_child(l)
	l.position = p
	red_lights.append(l)

func set_red_lights(on: bool) -> void:
	lights_on = on
	for l in red_lights:
		l.visible = on

## A split second of emergency light, then darkness again.
func flicker() -> void:
	if alarm:
		return
	Sfx.play("flicker", -10.0)
	var t := create_tween()
	for step: Array in [[true, 0.1], [false, 0.07], [true, 0.22]]:
		t.tween_callback(set_red_lights.bind(step[0]))
		t.tween_interval(step[1])
	t.tween_callback(func() -> void: set_red_lights(alarm))

func open_exit() -> void:
	alarm = true
	set_red_lights(true)
	create_tween().tween_property(door, "position:y", door.position.y + WALL_H - 0.1, 3.0)

func _process(_dt: float) -> void:
	if alarm:
		var e := 0.9 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
		for l in red_lights:
			l.light_energy = e

# --- Broken secondary systems ---

## A few patches of building, each everything within two cells of a random spot.
func _sections() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for i in Tuning.BREAK_SECTIONS:
		var from := cell_pos(random_cell())
		for c in cells:
			if c != exit_cell and not out.has(c) and path_distance(from, cell_pos(c)) <= CELL * 2:
				out.append(c)
	return out

func burst_sprinklers() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.12, 0.15)
	mat.roughness = 0.05
	mat.metallic = 0.6
	for c in _sections():
		if randf() < 0.3:
			continue
		var r := randf_range(0.7, 1.3)
		var p := cell_pos(c) + Vector3(randf_range(-0.5, 0.5), 0, randf_range(-0.5, 0.5))
		puddles.append(Vector3(p.x, p.z, r))
		var m := MeshInstance3D.new()
		var disc := CylinderMesh.new()
		disc.top_radius = r
		disc.bottom_radius = r
		disc.height = 0.01
		m.mesh = disc
		m.material_override = mat
		add_child(m)
		m.position = p + Vector3.UP * 0.005
		if randf() < 0.4:
			var a := Sfx.loop_at("spray", self, -16.0, 11.0)
			a.position = p + Vector3.UP * 2.8
			a.play(randf())

func vent_smoke() -> void:
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_color = Color(0.6, 0.6, 0.6, 0.16)
	var blob := GradientTexture2D.new()
	blob.fill = GradientTexture2D.FILL_RADIAL
	blob.fill_from = Vector2(0.5, 0.5)
	blob.fill_to = Vector2(0.5, 0.0)
	blob.gradient = Gradient.new()
	blob.gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0)])
	mat.albedo_texture = blob
	var quad := QuadMesh.new()
	quad.size = Vector2(2.2, 2.2)
	quad.material = mat
	for c in _sections():
		if randf() < 0.25:
			continue
		var cloud := StaticBody3D.new() # layer 8: only lidar beams notice it
		cloud.collision_layer = 8
		cloud.collision_mask = 0
		var shape := CollisionShape3D.new()
		var ball := SphereShape3D.new()
		ball.radius = 1.8
		shape.shape = ball
		cloud.add_child(shape)
		add_child(cloud)
		cloud.position = cell_pos(c) + Vector3.UP * 1.4
		var puffs := CPUParticles3D.new()
		puffs.mesh = quad
		puffs.amount = 10
		puffs.lifetime = 5.0
		puffs.preprocess = 5.0
		puffs.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		puffs.emission_sphere_radius = 1.2
		puffs.gravity = Vector3.ZERO
		puffs.initial_velocity_max = 0.15
		cloud.add_child(puffs)
		if randf() < 0.4:
			Sfx.loop_at("hiss", cloud, -16.0, 11.0).play(randf())
