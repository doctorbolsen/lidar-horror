class_name CrawlSound
extends Node
## How the maintenance tunnels sound, and how sound gets through them: along the bore,
## and hardly at all through the concrete to the hallways over it, except by the lids.
## It goes by where your ears are, which is the camera, also when you watch somebody else.
##
## Whoever makes a sound down there plays it with Sfx.play_at or Sfx.loop_at where it really
## is. Those hand it over to take(), and from then on it is heard as far away as the bore
## is long, and from the side it will come from. What belongs to the entity in there
## (ENDLESS) is heard from one end to the other. Nothing else needs to know about this.
##
## World's filter and the whole of the "Bore" bus are set here and nowhere else. World's
## volume stays Game's (the echo test chamber, the kill), and the Bore's follows it.

## Heard all the way through. The lids also on both sides of the floor.
const ENDLESS := ["duct_bang1", "duct_bang2", "duct_bang3", "duct_rush", "hatch_lift", "hatch_drop"]
const LIDS := ["hatch_lift", "hatch_drop"]
const LOSS := 3.5 ## decibels lost in the first 8 m of bore, then in the next 16, and so on
const CARRY := 1.6 ## everything else: so many times as far as in the open
## Through the floor, and out of the nearest lid: what either takes off.
const CONCRETE := -15.0
const LID := -9.0
## The building, heard from below, and the tunnels, heard from above: decibels and hertz,
## far from any lid and right by one.
const SHUT := Vector2(-26.0, 300.0)
const SHUT_LID := Vector2(-13.0, 900.0)
const DULL := 480.0
const DULL_LID := 1500.0
const UNDER := Vector2(-6.0, 380.0) ## with your head under water
const LID_NEAR := Vector2(1.5, 9.0) ## metres from a lid: by it, and out of reach of it
const TURN := 3.0 ## how quickly one fades into the other, in shares a second
## The air down there, and the water: a trickle, and a tunnel all but full.
const HUM := -11.0
const WATER := Vector2(-30.0, -17.0)
const WATER_PITCH := Vector2(0.88, 1.14) ## less and less air above it
const LEAK := -2.0 ## both of them, out of a lid
const LEAK_FAR := 9.0
## They make room as soon as the entity is in there with you, and more as it comes close.
const ROOM := Vector2(-9.0, -12.0)

var game: Game
var ways: Crawlways
var below := 0.0 ## 1 while your ears are in the tunnels
var under := 0.0 ## 1 once there is no air left around them
var by_lid := 0.0 ## 1 right at a lid, on either side of it
var _ear := Vector3.INF
var _taken: Array[Array] = [] ## player, where it hangs on its parent, its range, its name, loudness and direction by now
var _hum: AudioStreamPlayer
var _water: AudioStreamPlayer
var _leaks: Array[AudioStreamPlayer3D] = [] ## the same two, up through a lid
var room := 0.0 ## what the air, the water and the drips give up for the entity just now

func _init(g: Game) -> void:
	game = g

func _ready() -> void:
	ways = game.facility.crawl
	if ways == null:
		set_process(false)
		return
	Sfx.tube = self
	_hum = Sfx.loop("duct_hum", self, -80.0)
	_water = Sfx.loop("duct_water", self, -80.0)
	for p: AudioStreamPlayer in [_hum, _water]:
		p.bus = "facility~"
	for id: String in ["duct_hum", "duct_water"]:
		var p := Sfx.loop_at(id, self, -80.0, LEAK_FAR)
		p.unit_size = 2.0
		p.attenuation_filter_cutoff_hz = 900.0
		_leaks.append(p)

func _exit_tree() -> void:
	if Sfx.tube != self:
		return
	Sfx.tube = null
	Sfx.muffle(&"World", 0.0, Sfx.CLEAR)
	Sfx.muffle(Sfx.BORE, 0.0, Sfx.CLEAR)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(Sfx.BORE), 0.0)
	if is_instance_valid(game.room_tone):
		game.room_tone.bus = Sfx.bus("ambience")

func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_ear = cam.global_position
	var down := Crawlways.inside(_ear)
	below = move_toward(below, 1.0 if down else 0.0, dt * TURN)
	under = move_toward(under, 1.0 if down and ways.flooded() else 0.0, dt * TURN)
	var lid := _nearest_lid()
	by_lid = 1.0 - smoothstep(LID_NEAR.x, LID_NEAR.y, _flat(_ear - lid.global_position)) if lid else 0.0
	_walls()
	_beds(dt, lid)
	for p: AudioStreamPlayer3D in get_tree().get_nodes_in_group("moving_loops"):
		if not p.has_meta("taken") and p.is_inside_tree() and Crawlways.inside(p.global_position):
			_add(p, p.max_distance, p.get_meta("sound"))
	for i in range(_taken.size() - 1, -1, -1):
		if not is_instance_valid(_taken[i][0]) or _taken[i][0].is_queued_for_deletion():
			_taken.remove_at(i)
		elif not _carry(_taken[i], dt):
			_taken[i][0].remove_meta("taken")
			_taken.remove_at(i)

## What is between you and the other side of the floor, and around your head.
func _walls() -> void:
	var shut := SHUT.lerp(SHUT_LID, by_lid) * Vector2(below, 1.0) + Vector2(UNDER.x * 2.0 * under, 0.0)
	Sfx.muffle(&"World", shut.x, Sfx.CLEAR * pow(shut.y / Sfx.CLEAR, below))
	var hz := lerpf(DULL, DULL_LID, by_lid)
	hz = Sfx.CLEAR * pow(hz / Sfx.CLEAR, 1.0 - below)
	Sfx.muffle(Sfx.BORE, UNDER.x * under, minf(hz, Sfx.CLEAR * pow(UNDER.y / Sfx.CLEAR, under)))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index(Sfx.BORE), AudioServer.get_bus_volume_db(AudioServer.get_bus_index(&"World")))
	# The hum of the building has no place in it, but for as long as you are below it has
	var bus := Sfx.bus("ambience") + ("@" if below > 0.0 else "")
	if game.room_tone.bus != bus:
		game.room_tone.bus = bus

## The air and the water.
func _beds(dt: float, lid: CrawlHatch) -> void:
	var less := 0.0
	if Crawlways.inside(game.monster.global_position):
		less = lerpf(ROOM.x, ROOM.y, clampf(1.0 + gain_from(game.monster.global_position) / (LOSS * 4.0), 0.0, 1.0))
	room = move_toward(room, less * below, dt * 9.0)
	var full := ways.level
	var water := lerpf(WATER.x, WATER.y, sqrt(full)) + linear_to_db(smoothstep(0.0, 0.03, full))
	_water.pitch_scale = lerpf(WATER_PITCH.x, WATER_PITCH.y, full)
	_set_bed(_hum, HUM + room + linear_to_db(below))
	_set_bed(_water, water + room + linear_to_db(below))
	# And out of a lid, a little of it
	for i in 2:
		var p := _leaks[i]
		if lid:
			p.global_position = ways.hatches[lid.index].global_position
		p.pitch_scale = _water.pitch_scale if i else 1.0
		_set_bed(p, (water if i else HUM) + LEAK + linear_to_db((1.0 - below) * by_lid))

func _set_bed(p: Node, db: float) -> void:
	p.volume_db = maxf(db, -80.0)
	if p.playing != (db > -70.0):
		if p.playing:
			p.stop()
		else:
			p.play(randf() * 13.0)

# --- Through the bore ---

## From Sfx: a sound that has just been given its place and is about to start.
func take(p: AudioStreamPlayer3D, reach: float, id: String) -> void:
	if not Crawlways.inside(p.global_position) and not id in LIDS:
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		_ear = cam.global_position
	_add(p, reach, id)
	_carry(_taken[-1], 1.0)

func _add(p: AudioStreamPlayer3D, reach: float, id: String) -> void:
	p.set_meta("taken", true)
	_taken.append([p, p.position, reach, id, INF, Vector3.ZERO])

## How loud a sound at `src` in the tunnels arrives at your ears, in decibels against its
## own loudness. Never silent: for ENDLESS ones.
func gain_from(src: Vector3) -> float:
	return _arrives(src, 0.0)[0]

## That, and the point it seems to come from. With a reach it stops there.
func _arrives(src: Vector3, reach: float) -> Array:
	if Crawlways.inside(_ear):
		var w := _way(_ear, src)
		return [_loss(w[0], reach), w[1]]
	# From the hallways: through the floor, or round by the nearest lid, whichever is louder
	var far := _ear.distance_to(src)
	var through := CONCRETE - 26.0 * log(maxf(far, 10.0) / 10.0) / log(10.0) + _fade(far, reach)
	var lid := _nearest_lid()
	if lid:
		var mouth := ways.hatches[lid.index].global_position
		var near := _ear.distance_to(mouth)
		var w := _way(ways.ladders[lid.index].global_position, src)
		var round_by := LID + _loss(w[0], reach) - 20.0 * log(maxf(near, 2.0) / 2.0) / log(10.0)
		if round_by > through:
			return [round_by, mouth]
	return [through, src]

func _loss(d: float, reach: float) -> float:
	return -LOSS * log(1.0 + d / 8.0) / log(2.0) + _fade(d, reach)

func _fade(d: float, reach: float) -> float:
	return linear_to_db(maxf(1.0 - d / (reach * CARRY), 0.0001)) if reach > 0.0 else 0.0

## Metres along the bore, and what you would look at to see it come: itself if nothing
## is in between, or else the first corner it has to come round.
func _way(from: Vector3, to: Vector3) -> Array:
	var cells := ways.path(from, to)
	if cells.size() < 3:
		return [from.distance_to(to), to]
	# Not by the middles of the two cells it begins and ends in
	var first := Vector3(cells[1] - cells[0]).normalized()
	var at := Vector3(from.x, 0, from.z)
	var long := 0.0
	var corner := Vector3.INF
	for i in range(1, cells.size() - 1):
		if corner == Vector3.INF and (cells[i] - cells[i - 1]).normalized().dot(first) < 0.9:
			corner = Vector3(cells[i - 1].x, from.y, cells[i - 1].z)
		var next := cells[i] if i < cells.size() - 2 else to
		next.y = 0.0
		long += at.distance_to(next)
		at = next
	return [long, to if corner == Vector3.INF else corner]

## Sets one of them for this frame. False once it is no longer ours.
func _carry(s: Array, dt: float) -> bool:
	var p: AudioStreamPlayer3D = s[0]
	var on := p.get_parent() as Node3D
	var src: Vector3 = on.global_transform * s[1] if on else s[1]
	var id: String = s[3]
	var down := Crawlways.inside(src)
	if id in LIDS: # a lid is open to both sides: on whichever you are
		down = Crawlways.inside(_ear)
		src.y = Crawlways.FLOOR + 0.9 if down else 0.1
	var bus := String(p.bus).rstrip("@~") + ("~" if down else "@")
	if p.bus != bus:
		p.bus = bus
	if not down: # out in the building, like any other sound
		p.top_level = false
		p.position = s[1]
		if on:
			p.global_position = src
		p.unit_size = 5.0
		p.max_distance = s[2]
		s[4] = INF
		return id in LIDS
	var heard := _arrives(src, 0.0 if id in ENDLESS else s[2])
	var to: Vector3 = heard[1] - _ear
	var far := maxf(to.length(), 0.5)
	if s[4] == INF:
		s[4] = heard[0]
		s[5] = to / far
	var k := 1.0 - exp(-14.0 * dt)
	s[4] = lerpf(s[4], heard[0], k)
	s[5] = (s[5] as Vector3).lerp(to / far, k)
	p.top_level = true
	p.global_position = _ear + s[5] * far
	# Its loudness is left to whoever plays it: ours is in the distance it says it carries
	p.max_distance = 0.0
	p.unit_size = maxf(0.5, p.global_position.distance_to(_ear)) * db_to_linear(s[4])
	return true

func _nearest_lid() -> CrawlHatch:
	var best: CrawlHatch = null
	for h in ways.hatches:
		if best == null or _flat(h.global_position - _ear) < _flat(best.global_position - _ear):
			best = h
	return best

func _flat(v: Vector3) -> float:
	return Vector2(v.x, v.z).length()
