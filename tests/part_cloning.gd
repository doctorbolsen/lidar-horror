extends RefCounted
## The cloning chamber: near the entity's own on every map, with room to walk round the
## machine, and the machine from the first drop to the last.

## Whatever the rules are, here there is something to offer.
class Willing extends Game:
	var asked := 0

	func clone_prompt() -> String:
		return "GROW"

	func request_clone() -> void:
		asked += 1

static func run(t: Node) -> void:
	await _rooms(t)
	await _machine(t)
	_same(t)
	t.g.start_tutorial()
	t.check(t.g.facility.clone_lab == null, "none on the tutorial map")

static func _rooms(t: Node) -> void:
	var ok := true
	var furthest := 0
	var doors := [0, 0, 0]
	var banks := 99
	var turns := {}
	var willing := Willing.new()
	for go in 42:
		if t.g:
			t.g.level = go % Levels.ALL.size()
		await t.fresh()
		var g: Game = t.g
		var f := g.facility
		g.monster.set_physics_process(false)
		g.player.set_physics_process(false)
		var lab := f.clone_lab
		var cells := f.cells.filter(func(c: Vector2i) -> bool: return f.kind_at(c) == Facility.Kind.CLONING)
		if lab == null or cells.size() != 6 or not cells.has(f.cell_of(lab.out_spot)):
			ok = false
			print("  no room, or two")
			continue
		turns[roundi(rad_to_deg(lab.rotation.y))] = true
		# From the way out to the machine, and from the entity's chamber, never through the vault
		var around := f._reach(f.exit_cell, func(c: Vector2i) -> bool: return f.kind_at(c) != Facility.Kind.CONTAINMENT)
		if not cells.all(func(c: Vector2i) -> bool: return around.has(c)):
			ok = false
			print("  only through the chamber")
		var walk := 999
		for c in f.cells:
			if f.kind_at(c) in [Facility.Kind.CONTAINMENT, Facility.Kind.OBSERVATION]:
				for to: Vector2i in cells:
					walk = mini(walk, f.path_cells(f.cell_pos(c), f.cell_pos(to)).size() - 1)
		furthest = maxi(furthest, walk)
		var ways := 0
		for c: Vector2i in cells:
			ways += f.ways(c).filter(func(n: Vector2i) -> bool: return not cells.has(n)).size()
		doors[mini(ways, 3) - 1] += 1
		# Everybody and everything can get about, and stand where the new one steps out
		var space := g.get_world_3d().direct_space_state
		var me := CapsuleShape3D.new()
		me.radius = 0.35
		me.height = 1.7
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = me
		q.collision_mask = 1
		var lines := []
		for c: Vector2i in cells:
			for n in f.ways(c):
				lines.append([f.cell_pos(c), f.cell_pos(n)])
		var side := lab.basis.x * 2.0
		lines.append([lab.out_spot, lab.out_spot])
		lines.append([lab.out_spot, lab.out_spot + side])
		lines.append([lab.out_spot, lab.out_spot - side])
		for line: Array in lines:
			for step in 17:
				q.transform = Transform3D(Basis(), (line[0] as Vector3).lerp(line[1], step / 16.0) + Vector3.UP * 0.87)
				var hits := space.intersect_shape(q, 4).filter(func(h: Dictionary) -> bool: return not h.collider is BlastDoor)
				if not hits.is_empty():
					ok = false
					print("  blocked at ", lab.to_local(q.transform.origin), " by ", hits[0].collider)
					break
		if (Basis(Vector3.UP, lab.out_yaw) * Vector3.FORWARD).dot(lab.basis.z) < 0.99:
			ok = false
			print("  they come out facing the tank")
		# The control, from the spots people will use, including the middle of its cell
		lab.game = willing
		for from: Vector3 in [lab.out_spot, f.cell_pos(f.cell_of(lab.intake.global_position)), lab.to_global(Vector3(1.9, 0, 0.9)) * Vector3(1, 0, 1)]:
			g.player.global_position = from
			g.player.look_at(lab.intake.global_position)
			await t.frames(1)
			if g.player.find_interactable() != lab.intake:
				ok = false
				print("  cannot use it from ", lab.to_local(from))
		lab.game = g
		if f.panels.any(func(p: Panel3D) -> bool: return cells.has(f.cell_of(p.global_position))) or f.batteries.any(func(b: Battery) -> bool: return cells.has(f.cell_of(b.global_position))):
			ok = false
			print("  something else hangs in there")
		var here := f.get_children().filter(func(n: Node) -> bool: return n is StaticBody3D and n.get_child_count() > 0 and n.get_child(0) is MeshInstance3D and _bank_meshes().has(n.get_child(0).mesh))
		banks = mini(banks, here.size())
	willing.free()
	t.g.level = Levels.MEDIUM
	t.check(ok, "42 maps, easy to hard: one cloning chamber each, reachable round the vault, with nothing in the way")
	t.check(furthest <= Facility.CLONING_WALK + 1, "always near the entity's chamber (%d cells on foot at most)" % furthest)
	t.check(doors[2] == 0 and doors[1] > 10, "one door or two (%d and %d times)" % [doors[0], doors[1]])
	t.check(banks >= 2, "at least two rows of failures (%d at the fewest)" % banks)
	t.check(turns.size() == 4, "and it faces every way")

static func _bank_meshes() -> Array:
	return range(3).filter(func(v: int) -> bool: return Furniture._made.has("cln_bank %d" % v)).map(func(v: int) -> Mesh: return Furniture._made["cln_bank %d" % v][0])

static func _machine(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var lab := g.facility.clone_lab
	g.monster.set_physics_process(false)
	g.player.global_position = lab.out_spot + lab.basis.z * 0.6
	await t.frames(3)
	t.check(lab.left == 0.0 and lab.number == 0 and not lab._light.visible and not lab._loop.playing and not lab._body.visible, "idle: dark, quiet and empty")
	lab.begin(2, 12.0)
	await t.frames(60)
	t.check(lab.number == 2 and absf(lab.left - 11.0) < 0.1 and lab._loop.playing and lab.is_in_group("radar_contact"), "it starts, counts down, and the radar notices (%.2f s left)" % lab.left)
	var sizes := []
	var shook := {}
	while lab.left > 2.5:
		await t.frames(20)
		sizes.append(lab.grow)
		shook[snappedf(lab._rams[0].position.y, 0.01)] = true
	var up := range(1, sizes.size()).all(func(i: int) -> bool: return sizes[i] >= sizes[i - 1])
	t.check(sizes[0] < 0.2 and up and sizes.back() > 0.9 and lab.level == 1.0, "somebody grows in it, from nothing (%.2f) to whole (%.2f)" % [sizes[0], sizes.back()])
	t.check(shook.size() > 5, "while the pump goes up and down")
	t.check(lab._loop.volume_db > -12.0 and lab._loop.volume_db <= -3.0 and lab._loop.is_playing() and lab._loop.bus == "facility@", "humming, from where it stands")
	await t.frames(160)
	t.check(lab.left == 0.0 and lab.number == 2 and lab.level < 0.05 and lab.door == 0.0, "it drains at the end, and waits, shut, to be told")
	lab.done()
	await t.frames(1)
	t.check(lab.number == 0 and not lab._body.visible and lab._form.collision_layer == 0 and not lab.is_in_group("radar_contact"), "done: nobody in the tank")
	await t.frames(660)
	t.check(lab.door == 1.0 and not lab._loop.playing and not lab._light.visible and lab._still, "it stands open, dark and quiet again")
	lab.begin(3, 45.0)
	await t.frames(400)
	t.check(lab.door == 0.0 and lab.level == 1.0, "the next one shuts it first")
	lab.cancel()
	t.check(lab.number == 0 and lab.left == 0.0, "stopped half way")
	await t.frames(660)
	t.check(lab.level == 0.0 and lab.grow == 0.0 and lab.door == 0.0 and lab._still, "it runs dry, shut, and there is nothing left in it")

static func _same(t: Node) -> void:
	var a := []
	for i in 2:
		t.g._begin(4242, PackedInt32Array([1]), false)
		var f: Facility = t.g.facility
		a.append([f.clone_lab.transform, f.clone_lab.out_spot, f.get_child_count(), f.cells, f.batteries.map(func(b: Battery) -> Vector3: return b.position)])
	t.check(a[0] == a[1], "the same seed gives the same room")
