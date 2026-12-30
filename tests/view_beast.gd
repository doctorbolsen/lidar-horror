extends RefCounted
## The entity's habits: chewing on a vat, lying chilled, berserk in a room, and the
## smaller ones. In white light.
static func run(t: Node) -> void:
	seed(5)
	await t.begin()
	var g: Game = t.g
	var f: Facility = g.facility
	var m := g.monster
	g.god = true
	g.unseen = true
	g._cheat_key(KEY_F2)
	g.player.set_physics_process(false)
	m.set_physics_process(true)
	m.threat_set = 0.5
	m.leap_wait = 99.0
	# Chewing
	m.vat = m._vats()[0]
	m.global_position = m.vat + Vector3(0.2, 0, 1.9)
	await t.stand(m.vat + Vector3(2.4, 0, 2.2), m.vat + Vector3(0, 1.0, 1.0))
	m.state = Monster.S.CHEW
	m.timer = 60.0
	await t.wait(4.0)
	for i in 3:
		await t.snap("beast_chew%d" % i)
		await t.wait(0.37)
	await t.stand(m.vat + Vector3(-0.6, 0, 3.6), m.vat + Vector3(0, 0.9, 0.7))
	await t.snap("beast_chew_behind")
	await t.wait(8.0)
	m.state = Monster.S.HANG
	m.timer = 60.0
	m.global_position = f.cell_pos(f.lair)
	await t.stand(m.vat + Vector3(0.3, 0, 2.0), m.vat + Vector3(0, 0.9, 0))
	await t.snap("beast_marks")
	# Chilled
	m.global_position = f.cell_pos(f.cell_of(m.vat + Vector3(2, 0, 2)))
	m.chill(60.0)
	await t.stand(m.global_position + Vector3(0.6, 0, 1.8), m.global_position)
	g.player.cam.rotation.x = -0.6
	await t.wait(3.0)
	await t.snap("beast_docile")
	await t.stand(m.global_position + Vector3(-0.9, 0, 1.6), m.global_position)
	await t.snap("beast_docile_side")
	g.player.cam.rotation.x = 0.0
	m.docile = 1.6
	await t.wait(1.2)
	await t.snap("beast_docile_wakes")
	m.docile = 0.0
	# In a corridor with a wall and a ceiling
	var halls := false
	for c in f.cells:
		for d: Vector2i in Facility.DIRS:
			var side := Vector2i(-d.y, d.x)
			if not halls and f.room_of[c] < 0 and range(4).all(func(i: int) -> bool: return f.has_ceiling(c + d * i) and f.climbable(c + d * i, side) > 0.0 and f.is_open(c + d * i, c + d * (i + 1))):
				halls = true
				await _hall(t, c, d)
	# Berserk
	m.surface = 0
	m.arena = null
	for room in f.rooms:
		if m._fit_to_wreck(room) and f.has_ceiling(room.rect.position) and room.kind == Facility.Kind.LAB:
			m.arena = room
			break
	if m.arena == null:
		return
	var r := m.arena.rect
	var from := f.cell_pos(r.position) + Vector3(-1.2, 0, -1.2)
	await t.stand(from, f.cell_pos(r.end - Vector2i.ONE) + Vector3(0, 1.2, 0))
	m.global_position = f.cell_pos(r.position + r.size / 2)
	m.state = Monster.S.FRENZY
	m.timer = 60.0
	m.leap = -1.0
	await t.wait(0.5)
	for i in 10:
		await t.snap("beast_frenzy%d" % i)
		await t.wait(0.1)

static func _hall(t: Node, c: Vector2i, d: Vector2i) -> void:
	var m: Monster = t.g.monster
	var f: Facility = t.g.facility
	var way := Vector3(d.x, 0, d.y)
	var right := way.cross(Vector3.UP)
	m.surface = 0
	m.global_position = f.cell_pos(c)
	m.rotation.y = atan2(-way.x, -way.z)
	m.target = f.cell_pos(c + d * 3)
	m.trail.clear()
	m.state = Monster.S.DRAG
	m.timer = 60.0
	await t.stand(f.cell_pos(c) + way * 5.0 - right * 1.0, f.cell_pos(c) + way * 2.0 + right * 0.8)
	await t.wait(2.0)
	await t.snap("beast_drag")
	await t.stand(m.global_position - right * 1.2 - way * 0.4, m.global_position + right * 0.8)
	await t.snap("beast_drag_side")
	m.state = Monster.S.SNIFF
	m.timer = 60.0
	await t.wait(1.2)
	await t.stand(m.global_position + way * 2.4 - right * 1.2, m.global_position + way)
	t.g.player.cam.rotation.x = -0.45
	await t.snap("beast_sniff")
	m.state = Monster.S.HANG
	m.surface = 1
	m.timer = 60.0
	await t.wait(2.0)
	await t.stand(m.global_position + way * 2.8 - right * 0.8, m.global_position)
	t.g.player.cam.rotation.x = 0.3
	await t.snap("beast_hang")
	t.g.player.cam.rotation.x = 0.0
