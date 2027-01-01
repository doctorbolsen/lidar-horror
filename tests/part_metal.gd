extends RefCounted
## The hatch: solid when shut, clear when open, and it stays inside its tunnel.

static func run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var f := g.facility
	g.monster.set_physics_process(false)
	g.player.set_physics_process(false)
	var e := f.cell_pos(f.exit_cell)
	var body := CapsuleShape3D.new()
	body.radius = 0.35
	body.height = 1.7
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = body
	q.collision_mask = 1
	var hits := func(x: float) -> int:
		var n := 0
		for i in 60:
			q.transform = Transform3D(Basis(), e + Vector3(x, 0.9, i * 0.1))
			n += 0 if g.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty() else 1
		return n
	t.check(hits.call(0.0) > 5 and hits.call(0.7) > 5, "a shut hatch stops you")
	f.set_hatch(true)
	await t.frames(3)
	t.check(hits.call(0.0) == 0 and hits.call(0.8) == 0 and hits.call(-0.5) == 0, "an open one lets you by")
	var out := 0.0
	for m: MeshInstance3D in f.door.find_children("*", "MeshInstance3D", true, false):
		var box := m.global_transform * m.get_aabb()
		out = maxf(out, e.x - box.position.x)
	t.check(out < 1.86, "and hangs clear of the tunnel wall (%.2f of 1.85 m)" % out)
	f.set_hatch(false)
	g._panel_down(0, false)
	for p in f.panels:
		g._panel_down(p.index, false)
	t.check(await t.until(func() -> bool: return f._swung, 9.0), "the hatch moves")
	await t.frames(60)
	t.check(f.door.rotation.y == 0.0 or f.hatch_bolts.scale.x < 0.9, "the rams are drawn before it moves")
	await t.frames(150)
	t.check(is_equal_approx(f.door.rotation.y, Facility.HATCH_OPEN) and hits.call(0.0) == 0, "and the lockdown lifting opens it")
	# Every box tells the shader where its edges are
	var k := Kit.new()
	k.box(Vector3.ZERO, Vector3(1.0, 0.5, 0.2), Furniture._steel())
	k.text(Vector3.ZERO, "SITE 9", 0.1, Furniture._steel())
	var a := k.mesh().surface_get_arrays(0)
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var half: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
	var ok := uv.size() == half.size()
	for i in uv.size():
		if half[i].x > 0.0 and (absf(uv[i].x) > half[i].x + 0.001 or absf(uv[i].y) > half[i].y + 0.001):
			ok = false
	t.check(ok, "edges known to the worn-metal shader")
