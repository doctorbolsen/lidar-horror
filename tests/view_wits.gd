extends RefCounted
## Wet footprints in a hall, and the entity stopping to listen and following them. In white
## light, and as they look in the dark with the lamps of the hall.
static func run(t: Node) -> void:
	seed(5)
	var g: Game = t.g
	g.level = Levels.COMPLEX
	await t.begin()
	var f: Facility = g.facility
	var m := g.monster
	g.god = true
	g.unseen = true
	g.player.set_physics_process(false)
	m.threat_set = 0.5
	var line: Array[Vector2i] = []
	for c in f.cells:
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var n: Array[Vector2i] = [c]
			while n.size() < 6 and f.room_of.get(n[-1] + d, 0) < 0 and f.room_of[c] < 0 and f.is_open(n[-1], n[-1] + d) and f.blast_door_at(n[-1], n[-1] + d) == null and not f.tunnels.has(n[-1] + d):
				n.append(n[-1] + d)
			if n.size() > line.size():
				line = n
	var from := f.cell_pos(line[0])
	var to := f.cell_pos(line[-1])
	f.puddles.append(Vector3(from.x, from.z, 1.0))
	for i in int(from.distance_to(to) / 0.2):
		g.player.global_position = from.move_toward(to, i * 0.2)
		g.tracks.step(g.player, 0.08)
	var eye := from.move_toward(to, 3.0)
	for look: String in ["dark", "white"]:
		if look == "white":
			g._cheat_key(KEY_F2)
		await t.stand(eye, to)
		g.player.cam.rotation.x = -0.45
		await t.wait(0.5)
		await t.snap("wits_prints_" + look)
	g.player.cam.rotation.x = -0.1
	m.global_position = from.move_toward(to, 7.0)
	m.rotation.y = atan2((to - from).x, (to - from).z) + 0.9
	m.set_physics_process(true)
	m.leap_wait = 99.0
	m.target = m.global_position
	for s: int in [Monster.S.WANDER, Monster.S.LISTEN, Monster.S.SNIFF]:
		m.wits.listen_wait = 99.0
		m.state = s as Monster.S
		m.timer = 30.0
		if s == Monster.S.WANDER:
			m.passive = true
		await t.wait(1.8)
		await t.snap("wits_" + Monster.S.keys()[s].to_lower())
		m.passive = false
