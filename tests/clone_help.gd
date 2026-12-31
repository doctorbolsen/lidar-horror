extends RefCounted
## For the tests about growing a teammate again.

## The cloning machine, or a bare one in a hallway if the building has none.
static func machine(g: Game) -> CloneLab:
	var f := g.facility
	if f.clone_lab == null:
		var c := f.cells.filter(func(o: Vector2i) -> bool: return f.room_of[o] < 0 and o != f.exit_cell and absi(o.y - f.exit_cell.y) > 5)[0] as Vector2i
		var lab := CloneLab.new()
		lab.game = g
		lab.out_spot = f.cell_pos(c)
		lab.out_yaw = 1.0
		lab.add_to_group("interactable")
		f.add_child(lab)
		lab.position = f.cell_pos(c) + Vector3(0.9, 1.2, 0)
		f.clone_lab = lab
	return f.clone_lab

## What you press E on there.
static func control(g: Game) -> Node3D:
	for n: Node3D in g.get_tree().get_nodes_in_group("interactable"):
		if n == g.facility.clone_lab or g.facility.clone_lab.is_ancestor_of(n):
			return n
	return null

static func at_control(g: Game) -> Vector3:
	return control(g).global_position * Vector3(1, 0, 1)
