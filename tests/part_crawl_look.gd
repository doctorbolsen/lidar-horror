## What the maintenance tunnels look like, as far as that can be checked: lamps that never
## flash and never all go dim, nothing in your way, and only drawn when you are down there.

static func run(t: Node) -> void:
	var dark := 1.0
	var quick := 0.0
	var poking := 0
	var blocked := 0
	var puddled := 0
	var floored := 0
	var known := {} # the same few meshes, over and over
	for go in Levels.ALL.size():
		if t.g:
			t.g.choose_level(go)
		await t.fresh()
		var g: Game = t.g
		var f := g.facility
		var w := f.crawl
		g.monster.set_physics_process(false)
		# The lamps
		w.set_process(false)
		var was := {}
		for i in 21:
			w.clock = i * 0.4
			for c: Vector2i in w.bore:
				var now := w.glow(c)
				quick = maxf(quick, absf(now - was.get(c, now)) / 0.4)
				was[c] = now
				var best := now * CrawlLook.strength(c)
				for d: Vector2i in w.bore[c]:
					var n := c
					for k in 2:
						n += d
						if w.bore.has(n):
							best = maxf(best, w.glow(n) * CrawlLook.strength(n))
				dark = minf(dark, best)
		w.set_process(true)
		# What sticks out
		for c: Vector2i in w.bore:
			var node: Node3D = w.look.cells[c]
			for m: MeshInstance3D in node.get_children().filter(func(n: Node) -> bool: return n is MeshInstance3D and n.mesh is ArrayMesh):
				var turned := (w.bore[c] as Array).map(func(d: Vector2i) -> Vector2i:
					var v := (node.basis * m.basis).inverse() * Vector3(d.x, 0, d.y)
					return Vector2i(roundi(v.x), roundi(v.z)))
				turned.sort()
				var key := [m.mesh, turned, m.position]
				if not known.has(key):
					known[key] = _in_the_way(m, turned)
				poking += known[key]
		# The lids, and what is near them
		var space := f.get_world_3d().direct_space_state
		for h in w.hatches:
			var q := PhysicsShapeQueryParameters3D.new()
			var box := BoxShape3D.new()
			box.size = Vector3(1.3, 1.9, 1.3)
			q.shape = box
			q.transform.origin = h.global_position + Vector3.UP * 1.05
			q.collision_mask = 1 | 16
			for hit in space.intersect_shape(q):
				if not h.is_ancestor_of(hit.collider):
					blocked += 1
					print("  in the way of a hatch: ", hit.collider.get_path())
			for x in 9:
				for z in 9:
					var at := h.global_position + Vector3(x - 4, 0, z - 4) * 0.49
					var ray := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.2, at + Vector3.DOWN * 2.0, 1)
					var hit := space.intersect_ray(ray)
					floored += 0 if hit and absf(hit.position.y) < 0.001 else 1
		if f.rules.sprinklers:
			f.rain(go)
			await t.until(func() -> bool: return f.deluge.laid, 20.0)
			for p in f.deluge.puddles:
				for h in w.hatches:
					puddled += 1 if p.at.distance_to(Vector2(h.position.x, h.position.z)) < p.r + 0.89 else 0
	t.check(dark > 0.3, "there is always a lamp well up close ahead (%.2f at worst)" % dark)
	t.check(Tuning.CRAWL_BREATH >= 5.0 and quick < 1.0, "and they only ever fade slowly (%.2f of full in a second)" % quick)
	t.check(poking == 0, "nothing sticks out to where a head goes (%d)" % poking)
	t.check(blocked == 0 and floored == 0, "nothing stands on a lid, and there is floor all round it (%d, %d)" % [blocked, floored])
	t.check(puddled == 0, "nor does a puddle lie there (%d)" % puddled)
	await _views(t)
	await _lid(t)
	t.g.to_menu()

## Points of this mesh, in a cell with these ways, where somebody crawling could have an eye.
static func _in_the_way(m: MeshInstance3D, open: Array) -> int:
	var sum := 0
	for v in m.mesh.get_faces():
		var p := v + m.basis.inverse() * m.position
		if p.y < 0.11 or p.y > 0.95:
			continue
		if absf(p.x) < 0.4 and absf(p.z) < 0.4 or open.any(func(d: Vector2i) -> bool: return p.x * d.x + p.z * d.y > 0.0 and absf(p.x * d.y) + absf(p.z * d.x) < 0.4):
			sum += 1
	return sum

static func _views(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var f := g.facility
	var w := f.crawl
	var s := f.sight
	g.monster.set_physics_process(false)
	g.player.set_physics_process(false)
	f.set_red_lights(true)
	g.player.global_position = w.hatches[0].global_position + Vector3(0.5, 0, 0)
	await t.frames(3)
	var lit := func() -> int: return f.beacons.find_children("*", "Light3D", true, false).filter(func(l: Light3D) -> bool: return l.is_visible_in_tree()).size()
	var before: int = lit.call()
	t.check(before > 0 and not w.look.visible and s._views.count(0) < s._views.size(), "up in the building nothing of the tunnels is drawn")
	g.player.global_position = w.ladders[0].global_position
	g.player.cam.position.y = 0.55
	await t.frames(3)
	t.check(w.look.visible and lit.call() == 0 and s._views.count(0) == s._views.size() and not s.everything, "and down there nothing of the building, nor its lamps")
	t.check(not f.mirror.wanted and s.shadow_seen(w.ladders[1].global_position) and not s.shadow_seen(w.hatches[1].global_position), "nor shadows, nor the puddles' mirror")
	# Whatever can be seen down a straight line is drawn
	var space := f.get_world_3d().direct_space_state
	var missed := 0
	var dice := RandomNumberGenerator.new()
	dice.seed = 3
	for c: Vector2i in w.bore:
		for i in 12:
			var from := Crawlways.foot(c) + Vector3(dice.randf_range(-0.34, 0.34), 0.55, dice.randf_range(-0.34, 0.34))
			var d: Vector2i = w.bore[c][i % w.bore[c].size()]
			from += Vector3(d.x, 0, d.y) * dice.randf_range(0.0, 1.9)
			var q := PhysicsRayQueryParameters3D.create(from, from + Vector3.FORWARD.rotated(Vector3.UP, dice.randf() * TAU) * 90.0, 1)
			var hit := space.intersect_ray(q)
			if hit:
				var p: Vector3 = hit.position - (q.to - from).normalized() * 0.02
				missed += 0 if w.look.view_from(c).has(Vector2i(floori(p.x / Facility.CELL), floori(p.z / Facility.CELL))) else 1
	t.check(missed == 0, "every bit of bore in plain view is (%d missed)" % missed)
	# The water
	var eye := w.ladders[0].global_position + Vector3.UP * 0.55
	w.set_process(false)
	var ok := not w.look.water.visible and w.under(eye) == 0.0
	w.fill(Tuning.CRAWL_FILL * 0.3)
	await t.frames(3)
	ok = ok and w.look.water.visible and is_equal_approx(w.look.water.position.y, w.surface()) and w.under(eye) == 0.0
	w.fill(Tuning.CRAWL_FILL)
	await t.frames(3)
	t.check(ok and w.under(eye) == 1.0 and w.look.eye_water.visible, "the water rises, and over your eyes it is murky")
	g.player.global_position = w.hatches[0].global_position + Vector3(0.5, 0, 0) # the very same spot: a step to the side shows other lamps
	await t.frames(3)
	t.check(lit.call() == before and w.under(g.player.cam.global_position) == 0.0 and w.hatches[0]._water.visible, "up again all is as before, but for water under the grating")
	f.set_red_lights(false)

static func _lid(t: Node) -> void:
	var w: Crawlways = t.g.facility.crawl
	for hard: bool in [false, true]:
		var h := w.hatches[1]
		w.ladders[1].swing(hard) # from either end
		t.check(await t.until(func() -> bool: return h.lid.rotation.z > CrawlHatch.OPEN * 0.95, 0.6), "the lid %s" % ("flies open" if hard else "is pushed open"))
		t.check(is_equal_approx(h._under.rotation.z, h.lid.rotation.z) and await t.until(func() -> bool: return h.lid.rotation.z == 0.0, 4.0), "and falls shut, above and below")
