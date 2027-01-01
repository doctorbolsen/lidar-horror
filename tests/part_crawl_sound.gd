extends RefCounted
## How the maintenance tunnels sound: what is shut out, what gets through, and that the
## entity is heard from one end to the other, in both directions of the floor.

const SOUNDS := ["hatch_lift", "hatch_drop", "crawl1", "crawl2", "crawl3", "crawl4", "crawl_wet1", "crawl_wet2", "crawl_wet3", "crawl_wet4",
	"duct_bang1", "duct_bang2", "duct_bang3", "duct_rush", "duct_hum", "duct_water", "submerge", "drown", "cough"]
const WORLD := &"World"

static func run(t: Node) -> void:
	_files(t)
	await _levels(t)
	t.g.to_menu()
	t.check(Sfx.tube == null and Sfx.muffled(WORLD) == Vector2(0, Sfx.CLEAR) and Sfx.muffled(Sfx.BORE) == Vector2(0, Sfx.CLEAR) and t.g.room_tone.bus == &"ambience", "nothing of it is left in the menu")

## Nothing clipped, nothing that clicks as it ends or goes round.
static func _files(t: Node) -> void:
	var clean := true
	for id: String in SOUNDS:
		var data := FileAccess.get_file_as_bytes("res://audio/%s.wav" % id)
		var sides := data.decode_u16(22)
		data = data.slice(44)
		var n := data.size() / 2
		var peak := 0
		var flat := 0
		var jump := 0.0
		for i in n:
			var v := absi(data.decode_s16(i * 2))
			peak = maxi(peak, v)
			if i >= sides:
				jump += absf(data.decode_s16(i * 2) - data.decode_s16((i - sides) * 2))
		for i in n:
			flat += 1 if absi(data.decode_s16(i * 2)) > peak * 0.985 else 0
		var seam := 0
		for side in sides: # a loop goes on from its end at its beginning, and the others end in silence
			var last := data.decode_s16((n - sides + side) * 2)
			seam = maxi(seam, absi(last - (data.decode_s16(side * 2) if id in ["duct_rush", "duct_hum", "duct_water"] else 0)))
		if peak > 32000 or flat > 40 or seam > maxf(jump / n * 6.0, 40.0) or data.size() == 0:
			clean = false
			print("  %s: peak %d, %d samples at the top, %d at the seam of %.0f" % [id, peak, flat, seam, jump / n])
	t.check(clean, "nothing is clipped, cut off, or jumps where it goes round")

static func _levels(t: Node) -> void:
	await t.fresh()
	var g: Game = t.g
	var m := g.monster
	var p := g.player
	var w := g.facility.crawl
	m.set_physics_process(false)
	p.set_physics_process(false)
	p.cam.position.y = 0.55
	var s := Sfx.tube
	t.check(s != null and s.game == g, "the game has put it there")
	var hall: Vector3 = g.facility.cell_pos(g.facility.cells.filter(func(c: Vector2i) -> bool: return w.hatches.all(func(h: CrawlHatch) -> bool: return h.global_position.distance_to(g.facility.cell_pos(c)) > 14.0) and not g.facility.dead_air(g.facility.cell_pos(c)))[0])
	m.global_position = hall
	p.global_position = hall
	await t.frames(40)
	t.check(Sfx.muffled(WORLD) == Vector2(0, Sfx.CLEAR) and not s._hum.playing and not s._leaks[0].playing, "up in the building, away from the lids, nothing has changed")
	# By a lid
	p.global_position = w.hatches[0].global_position + Vector3(1, 0, 0)
	await t.frames(40)
	t.check(s._leaks[0].playing and not s._leaks[1].playing and not s._hum.playing and Sfx.muffled(WORLD).x == 0.0, "by a lid you hear the air under it")
	# Below, far from any lid
	var spot := _far_from_lids(w)
	p.global_position = Crawlways.foot(spot)
	await t.frames(60)
	var shut := Sfx.muffled(WORLD)
	t.check(shut.x <= -15.0 and shut.y < 800.0 and s._hum.playing and not s._water.playing, "below, the building is shut out (%.0f dB, over %.0f Hz) and the air hums" % [shut.x, shut.y])
	t.check(Sfx.muffled(Sfx.BORE) == Vector2(0, Sfx.CLEAR), "but nothing stands between you and the bore")
	t.check(g.room_tone.bus == &"ambience@" and AudioServer.get_bus_volume_db(AudioServer.get_bus_index(WORLD)) == 0.0, "without touching the volumes")
	# The water
	g.raining = true
	var was := -100.0
	var rising := true
	for full: float in [0.1, 0.35, 0.7, 0.97]:
		g.rain_age = Tuning.CRAWL_FILL * full
		await t.frames(30)
		rising = rising and s._water.playing and s._water.volume_db > was
		was = s._water.volume_db
	t.check(rising, "the water is louder the more there is")
	t.check(Sfx.muffled(Sfx.RAIN).y < 500.0 and Sfx.masked() > -0.1, "the sprinklers drum on the floor overhead, and lie over nothing down here")
	var drip: RainSound = g.world.get_children().filter(func(n: Node) -> bool: return n is RainSound)[0]
	t.check(await t.until(func() -> bool: return drip._drips.any(func(d: AudioStreamPlayer3D) -> bool: return d.playing and Crawlways.inside(d.global_position)), 5.0), "the seams drip")
	g.rain_age = Tuning.CRAWL_FILL + 1.0
	await t.frames(60)
	t.check(Sfx.muffled(Sfx.BORE).y < 500.0 and Sfx.muffled(Sfx.BORE).x < 0.0, "with your head under it all goes dull")
	g.raining = false
	g.rain_age = 0.0
	w.fill(0.0)
	await t.frames(60)
	# It, from the far end to right on top of you, by every lid
	var worst := 0.0
	var long := 0.0
	var nearer := true
	for l in w.ladders:
		var way := w.path(l.global_position, p.global_position)
		var last := -INF
		for at in way:
			var now := s.gain_from(at)
			nearer = nearer and now >= last - 0.6
			last = now
		worst = minf(worst, s.gain_from(l.global_position))
		long = maxf(long, w.distance(l.global_position, p.global_position))
		nearer = nearer and last > -1.5
	t.check(nearer and worst > -20.0, "it is louder the nearer it comes, and from the far end, %.0f m off, still %.0f dB" % [long, worst])
	# As the entity plays them, hanging on it
	m.global_position = w.ladders[0].global_position
	var rush := Sfx.loop_at("duct_rush", m, 0.0, 30.0)
	rush.position = Vector3(0, 0.4, 0)
	rush.play()
	Sfx.play_at("duct_bang1", m, m.global_position + Vector3.UP * 0.4, 0.0, 30.0)
	var bang: AudioStreamPlayer3D = m.get_child(-1)
	await t.frames(30)
	t.check(rush.bus == &"entity~" and bang.bus == &"entity~", "it is heard through the bore, whatever range it was given")
	t.check(absf(_heard(rush, s) - s.gain_from(m.global_position)) < 1.0 and absf(_heard(bang, s) - _heard(rush, s)) < 1.0, "as loud as the way is long (%.1f dB)" % _heard(rush, s))
	await t.frames(60)
	t.check(s.room <= CrawlSound.ROOM.x + 0.1 and s._hum.volume_db < CrawlSound.HUM - 8.0, "the air and the water make room for it (%.0f dB)" % s.room)
	t.check(rush.volume_db == 0.0, "and its own loudness is left alone")
	var first := w.path(p.global_position, m.global_position)[1] - p.cam.global_position
	t.check((rush.global_position - p.cam.global_position).normalized().dot((first * Vector3(1, 0, 1)).normalized()) > 0.8, "from the side it will come from")
	# And for somebody in the hallway over it
	m.global_position = Crawlways.foot(spot)
	p.global_position = m.global_position + Vector3.UP * -Crawlways.FLOOR
	await t.frames(60)
	var over := _heard(rush, s)
	t.check(over < -12.0 and over > -24.0 and Sfx.muffled(Sfx.BORE).y < 900.0, "overhead it is faint and dull (%.1f dB, over %.0f Hz)" % [over, Sfx.muffled(Sfx.BORE).y])
	# Out through a lid: an ordinary sound again
	m.global_position = w.hatches[0].global_position
	await t.frames(5)
	t.check(rush.bus == &"entity@" and not rush.top_level and rush.position.is_equal_approx(Vector3(0, 0.4, 0)) and rush.unit_size == 5.0 and rush.max_distance == 30.0, "once it is out it sounds like anything else")
	m.global_position = w.ladders[0].global_position
	await t.frames(5)
	t.check(rush.bus == &"entity~", "and in again")
	rush.queue_free()
	# A lid is heard on both sides
	for under: bool in [true, false]:
		p.global_position = Crawlways.foot(spot) if under else w.hatches[1].global_position + Vector3(3, 0, 0)
		await t.frames(50)
		Sfx.play_at("hatch_drop", g.world, w.hatches[1].global_position if under else w.ladders[1].global_position, 0.0, 30.0)
		var lid: AudioStreamPlayer3D = g.world.get_child(-1)
		await t.frames(3)
		t.check(lid.bus == (&"facility~" if under else &"facility@") and _heard(lid, s) > -20.0, "a lid far away is heard %s (%.1f dB)" % ["in the bore" if under else "in the hallway", _heard(lid, s)])
	# Somebody else, crawling: not for ever
	p.global_position = Crawlways.foot(spot)
	await t.frames(50)
	Sfx.play_at("crawl1", g.world, p.global_position + Vector3(0.6, 0.3, 0), 0.0, 18.0)
	var hand: AudioStreamPlayer3D = g.world.get_child(-1)
	t.check(hand.bus == &"tools~" and _heard(hand, s) > -3.0, "a hand on the steel next to you is close")
	Sfx.play("crawl1")
	t.check((Sfx.get_child(-1) as AudioStreamPlayer).bus == &"tools~", "and your own rings in the same pipe")
	var far := 0.0
	for l in w.ladders:
		far = maxf(far, w.distance(l.global_position, p.global_position))
	t.check(s._loss(far, 18.0) < -30.0 or far < 25.0, "but the others cannot be heard from end to end")
	# The kill: everything else stops
	g.held_breath = 1.0
	g.kill_clock = 0.0
	g.set_process(false)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(WORLD), -70.0)
	await t.frames(3)
	t.check(AudioServer.get_bus_volume_db(AudioServer.get_bus_index(Sfx.BORE)) == -70.0, "when it has you there is nothing else, here as well")
	g.held_breath = 0.0
	g.kill_clock = -1.0
	g.set_process(true)
	# What the building says comes from the building
	for n in g.world.get_children():
		if n is Ambience:
			n.sound(["creak1", 0.0, 6.0, 12.0, 1])
	t.check((g.world.get_child(-1) as AudioStreamPlayer3D).bus == &"ambience@", "the building still talks overhead")
	# A new run
	await t.fresh()
	await t.frames(3)
	t.check(Sfx.tube != null and Sfx.tube != s and not s._hum.playing if is_instance_valid(s) else Sfx.tube != null, "a new run has a new one")

## What is left of a sound at your ears, apart from its own loudness.
static func _heard(p: AudioStreamPlayer3D, s: CrawlSound) -> float:
	return linear_to_db(p.unit_size / maxf(0.01, p.global_position.distance_to(s._ear)))

static func _far_from_lids(w: Crawlways) -> Vector2i:
	var best: Vector2i = w.bore.keys()[0]
	var most := 0.0
	for c: Vector2i in w.bore:
		var d := INF
		for l in w.ladders:
			d = minf(d, l.global_position.distance_to(Crawlways.foot(c)))
		if d > most:
			most = d
			best = c
	return best
