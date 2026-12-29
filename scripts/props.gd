class_name Props
## Helpers for building placeholder models out of primitives.

static func mesh(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	m.mesh = b
	m.material_override = mat
	m.position = pos
	parent.add_child(m)
	return m

static func box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> void:
	mesh(parent, pos, size, mat)
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	c.position = pos
	parent.add_child(c)
