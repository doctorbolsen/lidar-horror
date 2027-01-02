extends RefCounted
## What the players look like to each other: eight different people, whose feet stay on
## the ground, who hold what they carry, whom the lidar draws as people, and who are
## left lying where they fell.

static func run(t) -> void:
	await t.fresh()
	var g: Game = t.g
	g._begin(9, PackedInt32Array([1, 2, 3, 4]), false)
	g.tips.close()
	g.monster.set_physics_process(false)
	g.set_physics_process(false) # nobody is really there to send anything to
	var mates: Array[Player] = [g.players[2], g.players[3], g.players[4]]
	for p in mates:
		p.set_physics_process(false)
	_models(t)
	t.check(g.player.thief == null and mates.all(func(p: Player) -> bool: return p.thief != null and p.thief.is_visible_in_tree()), "you see the others, not yourself")
	var numbers := {}
	for p in mates:
		numbers[p.thief.number] = true
	t.check(numbers.size() == 3, "each of them somebody else")
	_words(t, mates[0])
	await _moves(t, mates[0])
	await _scan(t, mates[0])
	await _spectate(t, mates)
	await _ends(t, mates)

static func _models(t) -> void:
	var ok := true
	var sizes := {}
	for s in Thief._models:
		var n: Node3D = s.instantiate()
		var m: MeshInstance3D = n.find_children("*", "MeshInstance3D", true, false)[0]
		var tris: int = m.mesh.surface_get_array_index_len(0) / 3
		var box := m.mesh.get_aabb()
		sizes[tris] = true
		ok = ok and m.mesh.get_surface_count() == 1 and tris > 5000 and tris < 14500 and box.size.y > 1.7 and box.size.y < 1.95 and absf(box.position.y) < 0.03
		n.free()
	t.check(ok and sizes.size() == 8, "eight models of a person's size, light enough (%s triangles)" % [sizes.keys()])

static func _words(t, p: Player) -> void:
	var ok := true
	for tool: int in Player.Tool.values():
		for how in 16:
			p.set_hands(tool * Thief.TOOL + how)
			ok = ok and p.hands() == tool * Thief.TOOL + how and p.tool == tool
	p.set_hands(0)
	t.check(ok, "stance and tool survive the trip over the network")

## Where a bone is in the world.
static func at(p: Player, id: String) -> Vector3:
	return p.thief.skel.global_transform * p.thief.skel.get_bone_global_pose(p.thief.bone[id]).origin

static func _walk(t, p: Player, speed: float, crouch: bool) -> Dictionary:
	p.crouching = crouch
	var out := {"slide": 0.0, "low": 9.0, "high": 0.0, "head": 0.0}
	var was := {}
	var steps := 0
	for i in 150:
		p.global_position.z -= speed / 60.0
		await t.frames(1)
		if i < 60: # getting going
			continue
		out.head = at(p, "head").y
		for id: String in ["footR", "footL"]:
			var now := at(p, id)
			out.low = minf(out.low, now.y)
			out.high = maxf(out.high, now.y)
			if was.has(id) and now.y < 0.095 and was[id].y < 0.095: # flat on the ground
				out.slide += (now - was[id]).length()
				steps += 1
			was[id] = now
	out.slide /= maxf(1.0, steps) / 60.0
	return out

static func _moves(t, p: Player) -> void:
	var f: Facility = t.g.facility
	var home := f.cell_pos(f.exit_cell)
	p.global_position = home
	p.rotation = Vector3.ZERO
	var walk := await _walk(t, p, Tuning.WALK_SPEED, false)
	t.check(walk.low > 0.05 and walk.high < 0.30 and walk.slide < 0.45, "walking feet stay down and do not skate (%.2f m/s)" % walk.slide)
	t.check(walk.head > 1.40 and walk.head < 1.62, "head where the eyes are (%.2f)" % walk.head)
	p.global_position = home
	var run := await _walk(t, p, Tuning.SPRINT_SPEED, false)
	t.check(p.thief.run > 0.9 and run.high > walk.high and run.low > 0.03, "running looks like running (feet up to %.2f)" % run.high)
	p.global_position = home
	var creep := await _walk(t, p, Tuning.CROUCH_SPEED, true)
	t.check(creep.head < 1.02 and creep.head > 0.70, "crouching is really low (%.2f)" % creep.head)
	p.crouching = false
	p.global_position = home
	await t.frames(90)
	t.check(p.thief.moving < 0.05 and p.thief.crouch < 0.05, "and then they stand")
	var ok := true
	for tool: int in Player.Tool.values():
		p.tool = tool as Player.Tool
		await t.frames(60)
		var th := p.thief
		var grip := th.skel.global_transform * th._item.transform * Thief._grip(tool)
		ok = ok and th.tool_shown == tool and grip.origin.distance_to(at(p, "fingersR")) < 0.05
	t.check(ok, "whatever they carry is in their hand")
	p.busy = true
	await t.frames(60)
	t.check(p.thief._item == null, "and put away to work on a panel")
	p.busy = false
	p.tool = Player.Tool.LIDAR
	await t.frames(60)

## Beams all over somebody standing three metres away.
static func _scan(t, p: Player) -> void:
	var g: Game = t.g
	var f := g.facility
	var me := g.player
	me.set_physics_process(false)
	me.global_position = f.cell_pos(f.exit_cell)
	me.rotation = Vector3.ZERO
	p.global_position = me.global_position + Vector3(0, 0, -2.4)
	p.rotation.y = PI
	await t.frames(20)
	me.cam.rotation.x = -0.25
	me.lidar.spread = 0.5
	for i in 6000:
		me.lidar._fire()
	var rows := {"head": 0.0, "chest": 0.0, "legs": 0.0}
	var hits := 0
	var between := 0
	var middle := (at(p, "footR").x + at(p, "footL").x) / 2.0
	for i in me.lidar.count:
		var d := me.lidar.pos[i] - p.global_position
		if absf(d.z) > 0.6 or absf(d.x) > 0.7 or d.y < 0.02:
			continue
		hits += 1
		var row := "head" if d.y > 1.55 else ("chest" if d.y > 1.0 and d.y < 1.45 else ("legs" if d.y < 0.35 else ""))
		if row != "":
			rows[row] = maxf(rows[row], absf(d.x))
		if d.y < 0.35 and absf(me.lidar.pos[i].x - middle) < 0.03:
			between += 1
	t.check(hits > 400 and rows.head < 0.18 and rows.chest > 0.22 and between < 6, "the lidar draws a person: head %.2f, arms %.2f, %d dots, %d between the feet" % [rows.head, rows.chest, hits, between])
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = SphereShape3D.new()
	q.shape.radius = 0.3
	q.collision_mask = me.collision_mask
	q.transform.origin = p.global_position + Vector3.UP
	t.check(me.get_world_3d().direct_space_state.intersect_shape(q).is_empty(), "and you can still walk through them")
	me.cam.rotation.x = 0.0
	me.set_physics_process(true)

static func _spectate(t, mates: Array[Player]) -> void:
	var g: Game = t.g
	g.watch(mates[0])
	t.check(not mates[0].body_mesh.visible and mates[1].body_mesh.visible, "through their eyes you do not see their own head")
	g.watch(mates[1])
	t.check(mates[0].body_mesh.visible and not mates[1].body_mesh.visible, "nor the next one's")
	mates[1].body_mesh.visible = true
	g.watched = null

static func _ends(t, mates: Array[Player]) -> void:
	var g: Game = t.g
	var f := g.facility
	var p := mates[1]
	p.global_position = f.cell_pos(f.exit_cell + Vector2i(0, -3))
	var m := g.monster
	m.global_position = p.global_position + Vector3(0, 0, -1.2)
	m.rotation.y = PI
	await t.frames(5)
	m.set_physics_process(true)
	m.state = Monster.S.KILL
	m.timer = Tuning.KILL_TIME
	g.catch_player(p)
	await t.frames(2)
	t.check(p.thief.hold == Thief.Hold.CAUGHT and p.body_mesh.visible, "caught: seized for a moment")
	await t.frames(40)
	t.check(p.thief.hold == Thief.Hold.LYING and m.state == Monster.S.KILL and m.body.face().distance_to(at(p, "head")) < 1.5, "thrown down, with it over them (%.2f)" % m.body.face().distance_to(at(p, "head")))
	var down: bool = await t.until(func() -> bool: return p.thief.hold == Thief.Hold.LYING, 6.0)
	m.set_physics_process(false)
	m.global_position = f.cell_pos(f.lair)
	var head := at(p, "head")
	t.check(down and head.y < 0.45 and at(p, "hips").y < 0.4 and head.distance_to(p.global_position) < 1.3, "and left lying where it was (head %.2f)" % head.y)
	var from := head + Vector3(0, 1.5, 0)
	await t.frames(3)
	var hit := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, at(p, "chest") - Vector3.UP * 0.3, 2))
	t.check(hit and hit.collider == p, "where the lidar can still find them")
	var out := mates[2]
	out.escaped = true
	out.remove_from_play()
	await t.frames(5)
	t.check(out.thief.hold == Thief.Hold.OUTSIDE and out.thief.global_position.z > f.outside.global_position.z + Outside.TUNNEL and out.body_mesh.visible, "whoever gets out waits in the snow")
	g.to_menu()
