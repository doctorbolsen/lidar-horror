class_name Facility
extends Node3D
## Generates the maze, answers path questions, and places everything in it.

const W := 15
const H := 15
const CELL := 4.0
const WALL_H := 3.0
const WALL_T := 0.3
const DIRS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]

var open_edges := {}
var astar := AStar2D.new()
var exit_cell := Vector2i(W / 2, H - 1)
var offices: Array[Vector2i] = []
var office_cells := {}
var taken := {}
var panels: Array[Panel3D] = []
var speakers: Array[Speaker] = []
var boards: Array[SecurityBoard] = []
var door: Node3D
var wall_mat: StandardMaterial3D
var red_lights: Array[OmniLight3D] = []

func build() -> void:
	_carve()
	_build_astar()
	_build_geometry()
	_populate()

# --- Queries ---

func cell_pos(c: Vector2i) -> Vector3:
	return Vector3((c.x + 0.5) * CELL, 0, (c.y + 0.5) * CELL)

func cell_of(p: Vector3) -> Vector2i:
	return Vector2i(clampi(floori(p.x / CELL), 0, W - 1), clampi(floori(p.z / CELL), 0, H - 1))

func cid(c: Vector2i) -> int:
	return c.y * W + c.x

func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < W and c.y < H

func is_open(a: Vector2i, b: Vector2i) -> bool:
	return open_edges.has(_edge(a, b))

func path_cells(from: Vector3, to: Vector3) -> PackedVector2Array:
	return astar.get_point_path(cid(cell_of(from)), cid(cell_of(to)))

func path_distance(from: Vector3, to: Vector3) -> float:
	return maxf(0.0, path_cells(from, to).size() - 1) * CELL

func random_cell() -> Vector2i:
	return Vector2i(randi() % W, randi() % H)

func random_cell_near(c: Vector2i, r: int) -> Vector2i:
	return Vector2i(clampi(c.x + randi_range(-r, r), 0, W - 1), clampi(c.y + randi_range(-r, r), 0, H - 1))

func in_office(p: Vector3) -> bool:
	return office_cells.has(cell_of(p))

# --- Layout ---

func _edge(a: Vector2i, b: Vector2i) -> int:
	return mini(cid(a), cid(b)) * 1000 + maxi(cid(a), cid(b))

func _carve() -> void:
	# Depth-first maze: guarantees every cell can be reached.
	var stack: Array[Vector2i] = [exit_cell]
	var seen := {exit_cell: true}
	while not stack.is_empty():
		var c: Vector2i = stack.back()
		var options: Array[Vector2i] = []
		for d in DIRS:
			var n := c + d
			if in_bounds(n) and not seen.has(n):
				options.append(n)
		if options.is_empty():
			stack.pop_back()
			continue
		var pick: Vector2i = options.pick_random()
		open_edges[_edge(c, pick)] = true
		seen[pick] = true
		stack.append(pick)
	# Security offices: 2x2 rooms, spread out.
	while offices.size() < 3:
		var o := Vector2i(randi_range(1, W - 3), randi_range(1, H - 5))
		var ok := true
		for other in offices:
			if Vector2(o).distance_to(Vector2(other)) < 5.0:
				ok = false
		if ok:
			offices.append(o)
			_open_room(o, 2, 2)
			for x in 2:
				for y in 2:
					office_cells[o + Vector2i(x, y)] = true
	# A few open halls, and extra openings so there are loops to escape through.
	for i in 3:
		_open_room(Vector2i(randi_range(0, W - 3), randi_range(0, H - 3)), 3, 2)
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				if in_bounds(c + d) and not office_cells.has(c) and not office_cells.has(c + d) and randf() < 0.16:
					open_edges[_edge(c, c + d)] = true

func _open_room(o: Vector2i, w: int, h: int) -> void:
	for x in w:
		for y in h:
			var c := o + Vector2i(x, y)
			if x < w - 1:
				open_edges[_edge(c, c + Vector2i.RIGHT)] = true
			if y < h - 1:
				open_edges[_edge(c, c + Vector2i.DOWN)] = true

func _build_astar() -> void:
	for y in H:
		for x in W:
			astar.add_point(cid(Vector2i(x, y)), Vector2(x, y))
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				if in_bounds(c + d) and is_open(c, c + d):
					astar.connect_points(cid(c), cid(c + d))

# --- Geometry ---

func _build_geometry() -> void:
	wall_mat = StandardMaterial3D.new()
	wall_mat.albedo_color = Color(0.42, 0.42, 0.45)
	wall_mat.roughness = 0.85
	var body := StaticBody3D.new()
	add_child(body)
	var size := Vector3(W * CELL, 0.2, H * CELL)
	var mid := Vector3(size.x / 2, 0, size.z / 2)
	add_box(body, Vector3(mid.x, -0.1, mid.z + 4), size + Vector3(0, 0, 8))
	add_box(body, Vector3(mid.x, WALL_H + 0.1, mid.z + 4), size + Vector3(0, 0, 8))
	for y in H:
		for x in W:
			var c := Vector2i(x, y)
			for d in DIRS:
				var n := c + d
				# Draw each shared wall once.
				if in_bounds(n) and (d == Vector2i.LEFT or d == Vector2i.UP or is_open(c, n)):
					continue
				if c == exit_cell and d == Vector2i.DOWN:
					continue
				var p := cell_pos(c) + Vector3(d.x, 0, d.y) * CELL / 2 + Vector3.UP * WALL_H / 2
				var s := Vector3(CELL + WALL_T, WALL_H, WALL_T) if d.x == 0 else Vector3(WALL_T, WALL_H, CELL + WALL_T)
				add_box(body, p, s)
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

func add_box(body: Node3D, pos: Vector3, size: Vector3, mat: Material = null) -> void:
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = pos
	body.add_child(shape)
	var mesh := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mesh.mesh = bm
	mesh.material_override = mat if mat else wall_mat
	mesh.position = pos
	body.add_child(mesh)

# --- Contents ---

func wall_dirs(c: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for d in DIRS:
		if c == exit_cell and d == Vector2i.DOWN:
			continue
		if not in_bounds(c + d) or not is_open(c, c + d):
			out.append(d)
	return out

## Pick a free cell with a wall, as far as possible from the cells in `avoid`.
func _pick_cell(avoid: Array[Vector2i], spacing: float) -> Vector2i:
	while true:
		for i in 60:
			var c := random_cell()
			if taken.has(c) or office_cells.has(c) or c == exit_cell or wall_dirs(c).is_empty():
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
	return Vector2i.ZERO

## Fix a node to a wall of the cell, facing into the corridor.
func _mount(node: Node3D, c: Vector2i, height: float, side := 0.0) -> void:
	var walls := wall_dirs(c)
	var d: Vector2i = walls[0] if not walls.is_empty() else Vector2i.UP
	var out := Vector3(d.x, 0, d.y)
	add_child(node)
	node.position = cell_pos(c) + out * (CELL / 2 - WALL_T / 2 - 0.12) + Vector3.UP * height + out.cross(Vector3.UP) * side
	node.rotation.y = atan2(-out.x, -out.z)

func _populate() -> void:
	var avoid: Array[Vector2i] = [exit_cell]
	for i in randi_range(Tuning.PANELS_MIN, Tuning.PANELS_MAX):
		var c := _pick_cell(avoid, 6.0)
		avoid.append(c)
		var panel := Panel3D.new()
		_mount(panel, c, 1.3, -0.5)
		panels.append(panel)
		# Every panel has a speaker beside it, so luring is always possible.
		_add_speaker(c, true)
	for i in 3:
		_add_speaker(_pick_cell(avoid, 3.0), false)
	speakers.shuffle()
	for i in speakers.size():
		speakers[i].label = "SPK-%02d" % (i + 1)
	for i in offices.size():
		var c: Vector2i = offices[i]
		for cell: Vector2i in [c, c + Vector2i.RIGHT, c + Vector2i.DOWN, c + Vector2i.ONE]:
			if not wall_dirs(cell).is_empty():
				c = cell
				break
		var board := SecurityBoard.new()
		_mount(board, c, 1.4)
		for s in speakers.size():
			if s % offices.size() == i:
				board.speakers.append(speakers[s])
		boards.append(board)
		var lamp := OmniLight3D.new()
		lamp.light_color = Color(0.75, 0.85, 1.0)
		lamp.light_energy = 0.7
		lamp.omni_range = 5.5
		lamp.shadow_enabled = true
		add_child(lamp)
		lamp.position = cell_pos(offices[i]) + Vector3(CELL / 2, 2.6, CELL / 2)
	var spots: Array[Vector2i] = [exit_cell]
	for i in Tuning.MACHINES:
		var c := _pick_cell(spots, 3.5)
		spots.append(c)
		_mount(Machine.new(), c, 0.0)
	spots = [exit_cell]
	for i in Tuning.BATTERIES:
		var c := _pick_cell(spots, 3.0)
		spots.append(c)
		_mount(Battery.new(), c, 0.12)

# --- Lockdown over ---

func open_exit() -> void:
	create_tween().tween_property(door, "position:y", door.position.y + WALL_H - 0.1, 3.0)
	for y in range(0, H, 2):
		for x in range(0, W, 2):
			_red_light(cell_pos(Vector2i(x, y)) + Vector3.UP * 2.5)
	_red_light(cell_pos(exit_cell) + Vector3(0, 2.5, CELL))

func _red_light(p: Vector3) -> void:
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.08, 0.04)
	l.omni_range = 9.0
	l.light_energy = 1.2
	add_child(l)
	l.position = p
	red_lights.append(l)

func _process(_dt: float) -> void:
	if not red_lights.is_empty():
		var e := 0.9 + 0.5 * sin(Time.get_ticks_msec() * 0.004)
		for l in red_lights:
			l.light_energy = e

func _add_speaker(c: Vector2i, near_panel: bool) -> void:
	var s := Speaker.new()
	s.near_panel = near_panel
	_mount(s, c, 2.4, 0.9)
	speakers.append(s)
