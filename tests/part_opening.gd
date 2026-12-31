## The opening scene: the device room it starts in, every step of it in order,
## never a wall or a bench in your face.
## Leaving it early is in part_opening_skip.gd.
static func run(t) -> void:
	await _rooms(t)
	await _scene(t)
	await _together(t)
	_flashes(t)

static func _rooms(t) -> void:
	var ok := true
	var sides := {}
	for i in 25:
		await t.fresh()
		var f: Facility = t.g.facility
		var rooms := f.rooms.filter(func(r: Facility.Room) -> bool: return r.kind == Facility.Kind.DEVICES)
		var near := f.exit_cell + Vector2i(f.devices, -4)
		var ways := f.ways(near)
		sides[f.devices] = true
		var good: bool = rooms.size() == 1 and rooms[0].rect.has_area() and rooms[0].rect.size == Vector2i(2, 1) and rooms[0].rect.has_point(near)
		good = good and f.exit_cell + Vector2i(0, -4) in ways and near + Vector2i(f.devices, 0) in ways and ways.size() == 2
		good = good and f.ways(near + Vector2i(f.devices, 0)).size() == 1 # no back door
		for c in 5: # and a straight run from there to the hatch
			good = good and (c == 0 or f.is_open(f.exit_cell + Vector2i(0, -c), f.exit_cell + Vector2i(0, 1 - c)))
		for n: Node3D in f.panels + f.speakers + f.boards:
			good = good and f.kind_at(f.cell_of(n.global_position)) != Facility.Kind.DEVICES
		if not good:
			ok = false
			print("  bad device room on map ", i)
	t.check(ok, "25 maps: one device room by the exit, one door, nothing of the run's in it")
	t.check(sides.size() == 2, "on either side of the hall")
	# Walk in on your own feet
	var g: Game = t.g
	var fac := g.facility
	var inside := fac.cell_pos(fac.exit_cell + Vector2i(fac.devices * 2, -4))
	g.monster.set_physics_process(false)
	g.player.global_position = fac.cell_pos(fac.exit_cell + Vector2i(0, -4))
	g.player.rotation.y = -fac.devices * PI / 2
	Input.action_press("forward")
	var there: bool = await t.until(func() -> bool: return absf(g.player.global_position.x - inside.x) < 0.8, 6.0)
	Input.action_release("forward")
	t.check(there, "you can walk into it during a run")

static func start(t, map: int) -> Game:
	var g: Game = t.g
	g.to_menu()
	await t.frames(2)
	g.skip_intro = false
	seed(map)
	g.start()
	return g

static func _scene(t) -> void:
	for map: int in [3, 4, 5]:
		var g: Game = await start(t, map)
		var f := g.facility
		var intro := g.intro
		var space := g.world.get_world_3d().direct_space_state
		var ball := PhysicsShapeQueryParameters3D.new()
		ball.shape = SphereShape3D.new()
		ball.shape.radius = 0.12
		ball.collision_mask = 1
		var hit := []
		var jump := 0.0
		var turned := 0.0
		var was := Vector3.INF
		var yaw := 0.0
		var seen := {}
		await t.frames(2)
		while g.intro and intro.clock < Intro.END - 0.05:
			var c := intro.clock
			var cam := g.player.cam
			ball.transform = Transform3D(Basis(), cam.global_position)
			if not space.intersect_shape(ball, 1).is_empty():
				hit.append(snappedf(c, 0.01))
			if was != Vector3.INF and absf(c - Intro.HIT) > 0.1:
				jump = maxf(jump, was.distance_to(g.player.global_position))
				turned = maxf(turned, absf(angle_difference(yaw, g.player.rotation.y)))
			was = g.player.global_position
			yaw = g.player.rotation.y
			var here := f.kind_at(f.cell_of(was)) == Facility.Kind.DEVICES
			if c < Intro.CUT:
				seen["calm"] = seen.get("calm", true) and here and not f.lights_on and not intro.siren.playing and cam.current
			if c > Intro.BLIP + 0.1 and c < Intro.BLIP + 0.5:
				seen["blip"] = intro.radar.visible and intro.radar.get_node("face/blip").visible
			var frame: Node3D = intro.visor.get_node("frame")
			var view: MeshInstance3D = intro.visor.get_node("view")
			var glass: ShaderMaterial = view.material_override
			if c < Intro.TAKE: # on the bench, right of the lidar, and nothing before your eyes
				seen["lying"] = seen.get("lying", true) and frame.visible and not view.visible and frame.global_position.distance_to(f.to_global(f.cradle * (Research.EYEPIECE.origin - Research.CRADLE))) < 0.01
			if c > Intro.TAKE - 0.04 and c < Intro.WEAR: # the hand never lets go of it on the way
				seen["pinched"] = seen.get("pinched", true) and intro.hand.visible and (frame.transform * Intro.PINCH.origin).distance_to(intro.hand.position) < 0.02 and frame.position.z < -0.05
			if c > Intro.WEAR and c < Intro.WEAR + 0.04:
				seen["worn"] = frame.position.length() < 0.06 and view.visible and glass.get_shader_parameter("rim") > 0.95
			if c > Intro.DOTS + 0.5 and c < Intro.REACH - 0.2:
				seen["dots"] = seen.get("dots", true) and not frame.visible and view.visible and glass.get_shader_parameter("dots") == 1.0 and g.player.lidar.count == 0
			if c > Intro.REACH + 0.65:
				seen["clear"] = seen.get("clear", true) and not frame.visible and not view.visible
			if c < Intro.LIFT:
				seen["untouched"] = seen.get("untouched", true) and (intro.contact.get_node("strip") as Node3D).rotation.z == 0.0
			if c > Intro.CUT - 0.2 and c < Intro.CUT:
				seen["sprung"] = absf((intro.contact.get_node("strip") as Node3D).rotation.z - Research.SPRUNG) < 0.01
			if c > Intro.REACH and c < Intro.LIFT - 0.1:
				seen["reach"] = intro.scanner.visible and intro.scanner.global_position.distance_to(f.to_global(f.cradle.origin)) < 0.01 and not intro.radar.visible
			if c > Intro.LIFT + 0.8 and c < Intro.CUT:
				seen["held"] = intro.scanner.visible and intro.scanner.position.length() < 0.6
			if c > Intro.CUT + 0.05 and c < Intro.BACK - 0.05:
				seen["cut"] = seen.get("cut", true) and intro.eye.current and intro.stage.visible
			if c > Intro.BACK + 0.05 and c < Intro.DARK - 0.05:
				seen["alarm"] = seen.get("alarm", true) and cam.current and f.lights_on and intro.siren.playing
			if c > Intro.SHUT and c < Intro.SHUT + 0.1:
				seen["hall"] = not here and f.outside.visible
			await t.frames(1)
		var all := ["calm", "blip", "lying", "pinched", "worn", "dots", "clear", "untouched", "reach", "sprung", "held", "cut", "alarm", "hall"].filter(func(k: String) -> bool: return not seen.get(k, false))
		t.check(all.is_empty(), "map %d: radar, eyepiece, lidar, switch, panel, alarms, hall, in that order %s" % [map, all if all else ""])
		t.check(hit.is_empty(), "map %d: never inside a wall or a bench %s" % [map, hit.slice(0, 8) if hit else ""])
		t.check(jump < 0.13 and turned < 0.12, "map %d: no jumps (%.3f m, %.3f rad a frame at most)" % [map, jump, turned])
		await t.until(func() -> bool: return g.state == Game.State.PLAY, 2.0)
		t.check(as_new(g), "map %d: and the run begins as it should" % map)

## Nothing of the scene is left.
static func as_new(g: Game) -> bool:
	var f := g.facility
	var p := g.player
	return g.state == Game.State.PLAY and g.intro == null and p.cam.current and p.global_position.distance_to(f.cell_pos(f.exit_cell)) < 0.1 and absf(p.rotation.y) < 0.01 \
		and not f.outside.visible and f.door.rotation.y == 0.0 and not f.lights_on and f.hatch_bolts.scale == Vector3.ONE \
		and g.look_env.ambient_light_source == Environment.AMBIENT_SOURCE_DISABLED and not p.lidar.beam.visible and is_equal_approx(p.cam.fov, 75.0)

## Four of you in there: nobody in the furniture, nobody inside anybody else.
static func _together(t) -> void:
	var g: Game = t.g
	g.to_menu()
	await t.frames(2)
	g._begin(9, PackedInt32Array([1, 2, 3, 4]), true)
	var body := PhysicsShapeQueryParameters3D.new()
	body.shape = SphereShape3D.new()
	body.shape.radius = 0.3
	body.collision_mask = 1
	var space := g.world.get_world_3d().direct_space_state
	var stuck := []
	var close := 99.0
	var who := ""
	await t.frames(2)
	while g.intro and g.intro.clock < Intro.END - 0.05:
		for p: Player in g.players.values():
			body.transform = Transform3D(Basis(), p.global_position + Vector3(0, 1.0, 0))
			if not space.intersect_shape(body, 1).is_empty():
				stuck.append([p.number, snappedf(g.intro.clock, 0.01)])
			if p != g.player:
				var gap := p.global_position.distance_to(g.player.global_position)
				if gap < close:
					close = gap
					who = "player %d at %.2f s" % [p.number, g.intro.clock]
		await t.frames(1)
	# The last moment of the scene is already where the run starts, for everybody
	t.check(g.intro != null and g.players.values().all(func(p: Player) -> bool: return p.global_position.distance_to(g.facility.to_global(g.intro.starts[p])) < 0.05), "no jump when it hands over")
	t.check(stuck.is_empty(), "four players: none of them in a wall or a bench %s" % [stuck.slice(0, 6) if stuck else ""])
	t.check(close > 0.6, "and nobody walks through you (%.2f m at the closest, %s)" % [close, who])
	await t.frames(20)
	t.check(g.players.values().all(func(p: Player) -> bool: return absf(p.global_position.z - g.facility.cell_pos(g.facility.exit_cell).z) < 4.1 and absf(p.rotation.y) < 0.01), "all of them where a run starts")
	g.to_menu()
	await t.frames(2)
	g.skip_intro = true

static func _flashes(t) -> void:
	t.check(1.0 / Intro.FLASH < 3.0, "the red swells under three times a second")
	var orders := [Intro.WALK, Intro.FETCH, Intro.TAKE, Intro.WEAR, Intro.BOOT, Intro.DOTS, Intro.REACH, Intro.LIFT, Intro.SPRING, Intro.CUT]
	t.check(range(1, orders.size()).all(func(i: int) -> bool: return orders[i] > orders[i - 1]) and Intro.REACH - Intro.FETCH < 3.5, "the eyepiece takes about three seconds, before the lidar")
	t.check(Intro.END > 25.0 and Intro.END < 32.0, "%.0f seconds in all" % Intro.END)
