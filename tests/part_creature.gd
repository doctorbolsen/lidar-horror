extends RefCounted
## The entity's size, its head, and its voice.

## How far the model reaches, in the body's own space.
static func extent(b: EntityBody, only := "") -> AABB:
	var box := AABB()
	for h: Array in b.hulls:
		if only != "" and not only in b.skel.get_bone_name(h[0]):
			continue
		for p: Vector3 in (h[1].shape as ConvexPolygonShape3D).points:
			var at: Vector3 = h[1].transform * p
			box = AABB(at, Vector3.ZERO) if box.size == Vector3.ZERO and box.position == Vector3.ZERO else box.expand(at)
	return box

static func run(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var f := g.facility
	var m := g.monster
	var b := m.body
	m.set_physics_process(false)
	g.player.set_physics_process(false)
	# How big it is, on all fours and on its feet
	m.global_position = f.cell_pos(f.exit_cell)
	b.climb = 0.0
	var wide := 0.0
	var narrow := 0.0
	var tall := 0.0
	for i in 240:
		b.walk(0.05, 1.0 / 60.0, false, false)
		b.fit_hulls()
		var e := extent(b)
		wide = maxf(wide, maxf(-e.position.x, e.end.x))
		tall = maxf(tall, e.end.y)
	b.squeeze = 1.0
	for i in 240:
		b.walk(0.05, 1.0 / 60.0, i > 120, false)
		b.fit_hulls()
		var e := extent(b)
		narrow = maxf(narrow, maxf(-e.position.x, e.end.x))
		tall = maxf(tall, e.end.y)
	b.squeeze = 0.0
	t.check(wide < 1.12, "sprawls in the open (%.2f m either side)" % wide)
	t.check(narrow < Facility.TUNNEL_W / 2 + 0.1 and tall < Facility.TUNNEL_H, "but draws its elbows in for a tunnel (%.2f m either side of %.2f, %.2f m high)" % [narrow, Facility.TUNNEL_W / 2, tall])
	# On the move: every doorway and tunnel it meets
	while f.tunnels.is_empty():
		await t.fresh()
		f = g.facility
	m = g.monster
	b = m.body
	g.unseen = true
	m.set_physics_process(true)
	g.player.set_physics_process(false)
	var worst := 0.0
	var seen := 0
	for c: Vector2i in f.tunnels:
		var d: Vector2i = f.tunnels[c]
		m.global_position = f.cell_pos(c - d * 2 if f.is_open(c - d, c - d * 2) else c - d)
		m._was = m.global_position
		m.surface = 0
		m.leap = -1.0
		m.leap_wait = 1e9
		m.surface_time = 1e9
		m.stalk_rest = 1e9
		m.state = Monster.S.INVESTIGATE
		m.target = f.cell_pos(c + d)
		for i in 60 * 6:
			await t.get_tree().physics_frame
			if f.cell_of(m.global_position) == c and absf(angle_difference(m.rotation.y, atan2(-d.x, -d.y))) < 0.05:
				seen += 1
				b.fit_hulls()
				var e := extent(b)
				worst = maxf(worst, maxf(-e.position.x, e.end.x))
			if m.state != Monster.S.INVESTIGATE:
				break
	g.unseen = false
	m.set_physics_process(false)
	t.check(seen > 30 and worst < Facility.TUNNEL_W / 2 + 0.1, "and really does so inside one (%.2f m, %d frames)" % [worst, seen])
	b.climb = 0.0
	b.squeeze = 0.0
	b.wants_up = true
	var top := 0.0
	for i in 240:
		b.walk(0.0, 1.0 / 60.0, i > 100, false)
		b.fit_hulls()
		top = maxf(top, extent(b).end.y)
	t.check(b.up == 1.0 and top > 2.45 and top < 2.9, "stands taller than you, under the ceiling (%.2f m)" % top)
	var skull := extent(b, "face")
	t.check(b.skel.global_basis.get_scale().is_equal_approx(Vector3.ONE * EntityBody.SIZE) and skull.size.y < 0.6, "one size all through")
	b.wants_up = false
	# Shut, whatever else it does
	var shut := true
	for i in 200:
		b.stunned = i > 100
		b.walk(0.05, 1.0 / 60.0, i < 100, false)
		shut = shut and b.bloom == 0.0 and b.skel.get_bone_pose_rotation(b.bone.faceR).is_equal_approx(Quaternion.IDENTITY)
	b.stunned = false
	t.check(shut, "its head stays shut until it has you")
	# The kill
	m.global_position = g.player.global_position + Vector3(0, 0, -1.2)
	m.set_physics_process(true)
	var closed := 0.0
	var opened := -1.0
	var gape := 0.0
	var spread := 0.0
	g.catch_player(g.player)
	while g.kill_clock >= 0.0 and g.kill_clock < Tuning.KILL_BITE + 0.1:
		await t.get_tree().process_frame
		if b.kill < Tuning.KILL_SCREAM - 0.08:
			closed = maxf(closed, b.bloom)
		elif b.bloom > 0.8 and opened < 0.0:
			opened = b.kill
		if b.bloom > gape:
			gape = b.bloom
			b.fit_hulls()
			spread = extent(b, "face").size.x
	t.check(closed < 0.2, "the seam only gapes while it looks at you")
	t.check(opened > 0.0 and absf(opened - Tuning.KILL_SCREAM) < 0.12, "its head splits open with the scream (%.2f s)" % opened)
	t.check(spread > 0.35, "wide (%.2f m)" % spread)
	t.check(b.bloom < 0.35, "and is shut round yours by the bite")
	t.check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE or g.state == Game.State.DEAD, "and that is the end of you")
	# No sound of its is cut off flat: that is what makes a voice sound like a machine
	var clean := true
	for id: String in ["jumpscare", "grab", "screech", "bite", "clicks", "click"]:
		var data := FileAccess.get_file_as_bytes("res://audio/%s.wav" % id).slice(44)
		var peak := 0
		var flat := 0
		for i in range(0, data.size(), 2):
			peak = maxi(peak, absi(data.decode_s16(i)))
		for i in range(0, data.size(), 2):
			flat += 1 if absi(data.decode_s16(i)) > peak * 0.985 else 0
		if peak > 32000 or flat > 40:
			clean = false
			print("  %s: peak %d, %d samples at the top" % [id, peak, flat])
	t.check(clean, "nothing in its voice is clipped")
